{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Asset.Storage (getAccess,assetSrvUrl,Observation(..),validateObservation) where

import Control.Monad (guard)
import Control.Exception (bracket)
import qualified Data.Aeson as A
import qualified Data.ByteString as B
import Data.Int (Int64)
import qualified Data.Text as T
import qualified Data.UUID as U
import qualified Hasql.Pool as P
import qualified Network.HTTP.Client as H
import Network.HTTP.Client.TLS (tlsManagerSettings)
import Network.HTTP.Types.Status (statusCode)
import Network.URI (parseURI, URI(..), URIAuth(..))
import System.Environment (lookupEnv)
import System.Timeout (timeout)
import Text.Read (readMaybe)
import UnliftIO.Exception (tryAny)
import Wapp.Apps.AiSrvAdmin.Asset.Types
import Wapp.Apps.AiSrvAdmin.Asset.Read (getDetail)
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

-- Only an HTTP service address, never a storage endpoint or credential.
-- The same address must be reachable by Native and the browser.
assetSrvUrl :: T.Text -> Row -> T.Text -> Maybe T.Text
assetSrvUrl base row mode = do
  uri <- parseURI (T.unpack base)
  authority <- uriAuthority uri
  guard (uriScheme uri `elem` ["http:","https:"] && not (null (uriRegName authority)))
  guard (null (uriUserInfo authority) && null (uriQuery uri) && null (uriFragment uri))
  guard (not (T.any (`elem` ['\r','\n','\t',' ','\\']) base))
  guard (all (`notElem` [".",".."]) (T.splitOn "/" (T.pack (uriPath uri))))
  eid <- U.fromText (assetId row)
  guard (U.toText eid == assetId row)
  uid <- readMaybe (T.unpack (assetUid row)) :: Maybe Int64
  guard (uid>0 && uid<=2147483647 && T.pack (show uid)==assetUid row)
  guard (mode `elem` ["info","preview","download"])
  pure (T.dropWhileEnd (=='/') base <> "/aisadm/asset/" <> U.toText eid <> "/" <> assetUid row <> "/" <> mode)

data Observation = Observation T.Text T.Text T.Text (Maybe T.Text) (Maybe T.Text) deriving (Eq,Show)
instance A.FromJSON Observation where
  parseJSON = A.withObject "AssetSrvObservation" $ \o -> Observation
    <$> o A..: "assetUid" <*> o A..: "assetId" <*> o A..: "state"
    <*> o A..: "mediaType" <*> o A..: "objectBytes"

-- Check the response identity and size against our own current DB projection.
validateObservation :: Row -> Observation -> Either T.Text T.Text
validateObservation a (Observation uid eid state mime bytes)
  | uid /= assetUid a || eid /= assetId a || mime /= mediaType a = Left "metadata_disagreement"
  | state /= "size_match" = Left (if state `elem` ["ambiguous_key","inactive","invalid_size","not_configured","storage_unavailable","size_mismatch","size_limit"] then state else "invalid_response")
  | Just n <- bytes, Just size <- readMaybe (T.unpack n) :: Maybe Int64
  , size>=0, n==sizeBytes a, n==T.pack (show size) = Right n
  | otherwise = Left "metadata_disagreement"

-- Only a small JSON response is fetched by Native. No media bytes or redirects.
fetchInfo :: T.Text -> IO (Maybe Observation)
fetchInfo url = do
  checked <- tryAny $ timeout (15*1000000) $ bracket (H.newManager tlsManagerSettings) H.closeManager $ \manager -> do
    raw <- H.parseRequest (T.unpack url)
    let req = raw { H.redirectCount=0, H.responseTimeout=H.responseTimeoutMicro (10*1000000)
                  , H.requestHeaders=[("Accept","application/json")], H.checkResponse = \_ _ -> pure () }
    H.withResponse req manager $ \resp ->
      if statusCode (H.responseStatus resp)/=200 then pure Nothing
      else do
        body <- bounded 8192 (H.responseBody resp) []
        pure (body >>= A.decodeStrict')
  pure $ case checked of
    Right (Just x) -> x
    _ -> Nothing
  where
    bounded remaining reader chunks = do
      chunk <- H.brRead reader
      if B.null chunk then pure (Just (B.concat (reverse chunks)))
      else if B.length chunk>remaining then pure Nothing
      else bounded (remaining-B.length chunk) reader (chunk:chunks)

getAccess :: P.Pool -> AccessTarget -> IO (Either Failure Access)
getAccess pool (AccessTarget i mode) = do
  result <- getDetail pool (DetailTarget i 0)
  case result of
    Left f -> pure (Left f)
    Right detail -> do
      let a = asset detail
          reply state message n = Access (assetUid a) state message n Nothing Nothing Nothing
      if eidRows a /= "1" then pure (Right (reply "ambiguous_key" "Several records share this asset UUID; content access withheld." Nothing))
      else if mode=="open" && assetStatus a/=1 then pure (Right (reply "inactive" "Enable the asset record before opening content." Nothing))
      else do
        base <- fmap T.pack <$> lookupEnv "AISADM_ASSETSRV_BASE_URL"
        case (base >>= \b -> (,) b <$> assetSrvUrl b a "info") of
          Nothing -> pure (Right (reply "not_configured" "Configure a valid AssetSrv HTTP base URL in the Native host." Nothing))
          Just (b,url) -> do
            observed <- fetchInfo url
            pure $ Right $ case observed of
              Nothing -> reply "service_unavailable" "AssetSrv metadata request failed. Verify service configuration and sandbox route enablement." Nothing
              Just o@(Observation _ _ _ _ bytes) -> case validateObservation a o of
                Left state -> reply state "AssetSrv did not confirm matching accessible metadata; content links withheld." bytes
                Right n | mode=="check" -> reply "size_match" "AssetSrv confirms matching object size; content hash/version not verified." (Just n)
                Right n ->
                  let kind = fst <$> previewType (mediaType a)
                      pv = kind >>= \_ -> assetSrvUrl b a "preview"
                  in Access (assetUid a) "delivery_ready" "AssetSrv will recheck the record and deliver content over HTTP. No object bytes pass through EasyWordy." (Just n) kind pv (assetSrvUrl b a "download")
