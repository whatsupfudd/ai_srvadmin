{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Asset.Storage (getAccess) where
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Data.String (fromString)
import Data.Int (Int64)
import qualified Network.Minio as Mn
import qualified Hasql.Pool as P
import System.Environment (lookupEnv)
import System.Timeout (timeout)
import UnliftIO.Exception (tryAny)
import Text.Read (readMaybe)
import Wapp.Apps.AiSrvAdmin.Asset.Types
import Wapp.Apps.AiSrvAdmin.Asset.Read (getDetail)
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

-- Separate private server process configuration; never read from browser data.
-- The configured endpoint must be reachable by both the host and the browser.
-- Use the same bucket and local MinIO SDK source as AI Server.
data Config = Config Mn.ConnectInfo T.Text

config :: IO (Maybe Config)
config = do
  vals <- mapM lookupEnv ["AISADM_S3_ENDPOINT","AISADM_S3_REGION","AISADM_S3_BUCKET","AISADM_S3_ACCESS_KEY","AISADM_S3_SECRET_KEY"]
  pure $ case vals of
    [Just host,Just region,Just bucket,Just key,Just secret]
      | all (not . null) [host,region,bucket,key,secret]
      , any (\prefix -> prefix `T.isPrefixOf` T.pack host) ["https://","http://"] ->
          Just (Config (Mn.setRegion (T.pack region) (Mn.setCreds (Mn.CredentialValue (Mn.AccessKey (T.pack key)) (fromString secret) Nothing) (fromString host))) (T.pack bucket))
    _ -> Nothing

getAccess :: P.Pool -> AccessTarget -> IO (Either Failure Access)
getAccess pool (AccessTarget i mode) = do
  result <- getDetail pool (DetailTarget i 0)
  case result of
    Left f -> pure (Left f)
    Right detail -> do
      let a = asset detail
          reply state message n = Access (assetUid a) state message n Nothing Nothing Nothing Nothing
          expected = readMaybe (T.unpack (sizeBytes a)) :: Maybe Int64
      if eidRows a /= "1" then pure (Right (reply "ambiguous_key" "Several database records share this UUID. Object version identity is not established; storage access withheld." Nothing))
      else if mode=="open" && assetStatus a/=1 then pure (Right (reply "inactive" "Enable the asset record before requesting a new content link." Nothing))
      else do
        -- Timeout and tryAny cover SDK/configuration exceptions without echoing secrets.
        checked <- tryAny $ timeout (30*1000000) $ do
          cfg <- config
          case cfg of
            Nothing -> pure (reply "not_configured" "S3 access is not configured in the Native host process." Nothing)
            Just (Config conn bucket) -> do
              let key = assetId a
              stat <- Mn.runMinio conn (Mn.statObject bucket key Mn.defaultGetObjectOptions)
              case stat of
                Left _ -> pure (reply "storage_unavailable" "Object metadata could not be read (missing, inaccessible or storage failure)." Nothing)
                Right info -> do
                  let n = Mn.oiSize info
                      actual = Just (T.pack (show n))
                  if expected/=Just n || n<0 then pure (reply "size_mismatch" "Object size differs from the database metadata; content link withheld." actual)
                  else if mode=="check" then pure (reply "size_match" "Object metadata is accessible and size matches. Bytes and version have not been verified." actual)
                  else do
                    let expiry = 900
                        allowed = previewType (mediaType a)
                    urls <- Mn.runMinio conn $ do
                      dl <- Mn.presignedGetObjectUrl bucket key expiry [("response-content-disposition",Just "attachment"),("response-content-type",Just "application/octet-stream")] []
                      pv <- case allowed of
                        Nothing -> pure Nothing
                        Just (_,mime) -> Just <$> Mn.presignedGetObjectUrl bucket key expiry [("response-content-disposition",Just "inline"),("response-content-type",Just (TE.encodeUtf8 mime))] []
                      pure (dl,pv)
                    case urls of
                      Left _ -> pure (reply "signing_failed" "Object size matches but read link generation failed." actual)
                      Right (dl,pv) -> pure (Access (assetUid a) "link_issued" "Read links are short-lived. Storage response and browser codec support determine preview/download behaviour." actual (fst <$> allowed) (TE.decodeUtf8 <$> pv) (Just (TE.decodeUtf8 dl)) (Just 900))
        pure $ Right $ case checked of
          Right (Just access) -> access
          _ -> reply "storage_unavailable" "Storage check or link generation failed or timed out." Nothing
