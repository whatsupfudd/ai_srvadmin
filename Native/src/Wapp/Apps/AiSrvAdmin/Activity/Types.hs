{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Activity.Types where

import Data.Aeson
import Data.Int (Int32)
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (UTCTime)
import Data.UUID (fromText, toText)
import GHC.Generics (Generic)
import Text.Read (readMaybe)

data ActivityQuery = ActivityQuery
  { period :: Text, ledger :: Text, outcome :: Text, search :: Text
  , cursorTime :: Text, cursorKey :: Text
  } deriving (Eq, Show, Generic)
instance ToJSON ActivityQuery
instance FromJSON ActivityQuery where
  parseJSON = withObject "ActivityQuery" $ \o -> do
    p <- o .:? "period" .!= "24h"
    l <- o .:? "ledger" .!= "all"
    s <- o .:? "outcome" .!= "all"
    q <- T.strip <$> (o .:? "search" .!= "")
    t <- o .:? "cursorTime" .!= ""
    k <- o .:? "cursorKey" .!= ""
    if p `notElem` ["1h","24h","7d","30d","all"] then fail "Invalid period"
    else if l `notElem` ["all","invocation","structured"] then fail "Invalid ledger"
    else if s `notElem` ["all","response","error","timeout","unresolved","completed","failed","running","overdue","unknown"] then fail "Invalid outcome"
    else if T.length q > 200 then fail "Search exceeds 200 characters"
    else if T.null t && T.null k then pure (ActivityQuery p l s q "" "")
    else case (fromJSON (String t) :: Result UTCTime, normalKey k) of
      (Success _, Just valid) | T.length t <= 40 && T.isSuffixOf "Z" t -> pure (ActivityQuery p l s q t valid)
      _ -> fail "Invalid pagination cursor"

normalKey :: Text -> Maybe Text
normalKey t = case T.splitAt 2 t of
  ("i:", v) -> case readMaybe (T.unpack v) :: Maybe Int32 of
    Just n | n > 0 && T.pack (show n) == v -> Just t
    _ -> Nothing
  ("s:", v) -> ("s:" <>) . toText <$> fromText v
  _ -> Nothing

newtype DetailRequest = DetailRequest Text deriving (Eq, Show)
instance FromJSON DetailRequest where
  parseJSON = withObject "DetailRequest" $ \o -> do
    k <- o .: "entryKey"
    maybe (fail "Invalid request identity") (pure . DetailRequest) (normalKey k)

data Entry = Entry
  { entryKey :: Text, requestId :: Text, ledgerKind :: Text, submitted :: Text
  , outcomeName :: Text, providerName :: Text, attribution :: Text
  , consumerName :: Text, modelName :: Text, operationName :: Text
  } deriving (Eq, Show, Generic)
instance ToJSON Entry
instance FromJSON Entry

data ActivityPage = ActivityPage
  { query :: ActivityQuery, asOf :: Text, legacyTimeZone :: Text
  , entries :: [Entry], hasMore :: Bool
  } deriving (Eq, Show, Generic)
instance ToJSON ActivityPage
instance FromJSON ActivityPage

data Preview = Preview
  { previewText :: Maybe Text, originalChars :: Maybe Text
  , omitted :: Bool, truncated :: Bool
  } deriving (Eq, Show, Generic)
instance ToJSON Preview
instance FromJSON Preview

data Event = Event
  { eventTime :: Text, eventKind :: Int32, eventNote :: Maybe Text
  , noteTruncated :: Bool
  } deriving (Eq, Show, Generic)
instance ToJSON Event
instance FromJSON Event

data Response = Response
  { responseId :: Text, responseTime :: Text, responseKind :: Int32
  , responsePreview :: Preview
  } deriving (Eq, Show, Generic)
instance ToJSON Response
instance FromJSON Response

data AssetLink = AssetLink
  { assetUid :: Text, assetId :: Text, assetName :: Maybe Text, mediaType :: Maybe Text
  , sizeBytes :: Text, assetStatus :: Int32, linkStatus :: Int32, linkedResponseId :: Text
  } deriving (Eq, Show, Generic)
instance ToJSON AssetLink
instance FromJSON AssetLink

data Usage = Usage
  { inputTokens :: Maybe Text, outputTokens :: Maybe Text, cachedInputTokens :: Maybe Text
  , providerRequestId :: Maybe Text
  } deriving (Eq, Show, Generic)
instance ToJSON Usage
instance FromJSON Usage

data Detail = Detail
  { entry :: Entry, observedAt :: Text, timeZone :: Text, requestPreview :: Preview
  , snapshotPreview :: Preview, grantRef :: Maybe Text
  , elapsedMs :: Maybe Text, deadline :: Maybe Text, settledAt :: Maybe Text
  , failureCode :: Maybe Text, structuredResult :: Preview
  , events :: [Event], eventCount :: Text, responses :: [Response], responseCount :: Text
  , assetLinks :: [AssetLink], assetLinkCount :: Text, usage :: Maybe Usage
  } deriving (Eq, Show, Generic)
instance ToJSON Detail
instance FromJSON Detail
