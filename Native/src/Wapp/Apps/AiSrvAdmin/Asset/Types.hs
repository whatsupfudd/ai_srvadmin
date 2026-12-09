{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Asset.Types where

import Control.Monad (unless)
import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Int (Int32)
import Data.Text (Text)
import qualified Data.Text as T
import GHC.Generics (Generic)
import Wapp.Apps.AiSrvAdmin.Admin.Types (positiveId,checkedStatus)

-- IDs and sizes remain strings across the browser boundary.
canonicalId :: Text -> Parser Int32
canonicalId t = do
  n <- positiveId t
  unless (T.pack (show n)==t) (fail "Invalid asset identity")
  pure n

cursor :: Text -> Parser Int32
cursor t | t=="0" = pure 0
         | otherwise = canonicalId t

textField :: Int -> Text -> Parser Text
textField lim t = do
  unless (T.length t<=lim && not (T.any (=='\0') t)) (fail "Invalid text field")
  pure t

data Query = Query Text Text Text Text Int32 deriving (Eq,Show)
instance FromJSON Query where
  parseJSON = withObject "AssetQuery" $ \o -> do
    s <- o .: "status"
    m <- o .: "media"
    a <- o .: "association"
    q <- o .: "search" >>= textField 200
    b <- o .: "before" >>= cursor
    unless (s `elem` ["all","1","2","3","other"] && m `elem` ["all","image","audio","video","document","other","unknown"] && a `elem` ["all","linked","unlinked","no_active"]) (fail "Invalid asset filter")
    pure (Query s m a (T.strip q) b)
instance ToJSON Query where
  toJSON (Query s m a q b) = object ["status" .= s,"media" .= m,"association" .= a,"search" .= q,"before" .= T.pack (show b)]

data DetailTarget = DetailTarget Int32 Int32 deriving (Eq,Show)
instance FromJSON DetailTarget where
  parseJSON = withObject "AssetDetail" $ \o -> DetailTarget <$> (o .: "assetUid" >>= canonicalId) <*> (o .: "beforeLink" >>= cursor)

data AccessTarget = AccessTarget Int32 Text deriving (Eq,Show)
instance FromJSON AccessTarget where
  parseJSON = withObject "AssetAccess" $ \o -> do
    i <- o .: "assetUid" >>= canonicalId
    m <- o .: "mode"
    unless (m `elem` ["check","open"]) (fail "Unknown storage operation")
    pure (AccessTarget i m)

data Command = SaveMetadata Int32 Text Text Text | SetAssetStatus Int32 Int32 | SetLinkStatus Int32 Int32 Int32 deriving (Eq,Show)
instance FromJSON Command where
  parseJSON = withObject "AssetCommand" $ \o -> do
    op <- o .: "operation" :: Parser Text
    i <- o .: "assetUid" >>= canonicalId
    case op of
      "saveMetadata" -> SaveMetadata i <$> (o .: "name" >>= textField 240) <*> (o .: "description" >>= textField 4000) <*> (o .: "notes" >>= textField 4000)
      "setAssetStatus" -> SetAssetStatus i <$> (o .: "status" >>= checkedStatus)
      "setLinkStatus" -> SetLinkStatus i <$> (o .: "linkUid" >>= canonicalId) <*> (o .: "status" >>= checkedStatus)
      _ -> fail "Unknown asset operation"

data Row = Row
  { assetUid :: Text, assetId :: Text, createdAt :: Text, assetStatus :: Int32
  , assetName :: Maybe Text, mediaType :: Maybe Text, sizeBytes :: Text, assetVersion :: Int32
  , linkCount :: Text, activeLinks :: Text, eidRows :: Text
  } deriving (Eq,Show,Generic)
instance FromJSON Row
instance ToJSON Row

data Page = Page
  { query :: Query, observedAt :: Text, timeZone :: Text, rows :: [Row]
  , recordCount :: Text, distinctKeys :: Text, knownSizeRows :: Text, metadataBytes :: Maybe Text
  , unlinkedRows :: Text, nextBefore :: Maybe Text
  } deriving (Eq,Show,Generic)
instance FromJSON Page
instance ToJSON Page

data Link = Link
  { linkUid :: Text, linkStatus :: Int32, linkedAt :: Text, responseId :: Text
  , requestUid :: Text, requestId :: Text, consumerName :: Text, providerLabel :: Text
  } deriving (Eq,Show,Generic)
instance FromJSON Link
instance ToJSON Link

data Detail = Detail
  { asset :: Row, description :: Maybe Text, notes :: Maybe Text, editableMetadata :: Bool
  , lineage :: [Link], nextLink :: Maybe Text, observedDetailAt :: Text, detailTimeZone :: Text
  } deriving (Eq,Show,Generic)
instance FromJSON Detail
instance ToJSON Detail

data Commit = Commit { committedAsset :: Text, committedMessage :: Text } deriving (Eq,Show,Generic)
instance FromJSON Commit
instance ToJSON Commit

data Access = Access
  { accessAsset :: Text, storageState :: Text, accessMessage :: Text
  , objectBytes :: Maybe Text, previewKind :: Maybe Text, previewUrl :: Maybe Text
  , downloadUrl :: Maybe Text, expiresSeconds :: Maybe Int32
  } deriving (Eq,Generic)
-- No Show instance: signed URLs are bearer-like access material.
instance FromJSON Access
instance ToJSON Access

-- Exact whitelist; no HTML, SVG, PDF or arbitrary text embedded in the Wapp.
previewType :: Maybe Text -> Maybe (Text,Text)
previewType m = case T.toLower . T.strip <$> m of
  Just t | t `elem` ["image/png","image/jpeg","image/gif","image/webp","image/avif"] -> Just ("image",t)
         | t `elem` ["audio/mpeg","audio/mp3","audio/wav","audio/x-wav","audio/ogg","audio/mp4","audio/flac"] -> Just ("audio",t)
         | t `elem` ["video/mp4","video/webm","video/ogg"] -> Just ("video",t)
  _ -> Nothing
