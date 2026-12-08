{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Consumer.Types where

import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Int (Int32, Int64)
import Data.Text (Text)
import qualified Data.Text as T
import GHC.Generics (Generic)
import Wapp.Apps.AiSrvAdmin.Admin.Types (positiveId, boundedText, checkedStatus)
import Wapp.Apps.AiSrvAdmin.Resource.Types (parseId)

data Target = Target Text Int64 deriving (Eq, Show)
instance FromJSON Target where
  parseJSON = withObject "ConsumerTarget" $ \o -> do
    k <- o .: "kind"
    i <- o .: "id"
    case k of
      "newConsumer" | i == "0" -> pure (Target k 0)
      "consumer" -> Target k . fromIntegral <$> positiveId i
      "newGrant" -> Target k . fromIntegral <$> positiveId i
      "grant" -> Target k <$> parseId i
      _ -> fail "Invalid consumer editor target"

data AuthMeta = AuthMeta { authId :: Text, authMethod :: Int32, authStatus :: Int32, authCreated :: Text }
  deriving (Eq, Show, Generic)
instance FromJSON AuthMeta
instance ToJSON AuthMeta

data GrantChoice = GrantChoice { choiceId :: Text, choiceLabel :: Text, choiceReady :: Bool }
  deriving (Eq, Show, Generic)
instance FromJSON GrantChoice
instance ToJSON GrantChoice

data Editor = Editor
  { editorKind :: Text, entityId :: Text, consumerId :: Text, consumerName :: Text
  , entityStatus :: Int32, consumerStatus :: Int32, resourceLabel :: Text, outputLimit :: Text
  , eligible :: Bool, authRecords :: [AuthMeta], choices :: [GrantChoice]
  , configuredGrants :: Text, eligibleGrants :: Text, uncancelledSessions :: Text
  } deriving (Eq, Show, Generic)
instance FromJSON Editor
instance ToJSON Editor

data Command = CreateConsumer Text Int32 | SetConsumerStatus Int32 Int32
  | ChangeToken Int32 Text | CreateGrant Int32 Int64 Int32 Int32 (Maybe Int32)
  | UpdateGrant Int32 Int64 Int32 (Maybe Int32)
  deriving (Eq, Show)

parseLimit :: Text -> Parser (Maybe Int32)
parseLimit t | T.null (T.strip t) = pure Nothing
             | otherwise = Just <$> positiveId (T.strip t)

parsePair :: Text -> Parser (Int64, Int32)
parsePair t = case T.splitOn ":" t of
  [c,a] -> (,) <$> parseId c <*> positiveId a
  _ -> fail "Invalid capability/account selection"

instance FromJSON Command where
  parseJSON = withObject "ConsumerCommand" $ \o -> do
    op <- o .: "operation" :: Parser Text
    let consumer = o .: "consumerId" >>= positiveId
        status = o .: "status" >>= checkedStatus
        limit = o .: "outputLimit" >>= parseLimit
    case op of
      "createConsumer" -> CreateConsumer <$> (o .: "name" >>= boundedText 255) <*> status
      "setConsumerStatus" -> SetConsumerStatus <$> consumer <*> status
      "issueToken" -> ChangeToken <$> consumer <*> pure op
      "rotateToken" -> ChangeToken <$> consumer <*> pure op
      "revokeTokens" -> ChangeToken <$> consumer <*> pure op
      "cancelSessions" -> ChangeToken <$> consumer <*> pure op
      "createGrant" -> do
        a <- consumer
        (c,p) <- o .: "choiceId" >>= parsePair
        CreateGrant a c p <$> status <*> limit
      "updateGrant" -> UpdateGrant <$> consumer <*> (o .: "entityId" >>= parseId) <*> status <*> limit
      _ -> fail "Unknown consumer operation"

-- Deliberately no Show instance: a freshly issued token exists only in this reply.
data Commit = Commit { committedKind :: Text, committedId :: Text, committedMessage :: Text, oneTimeToken :: Maybe Text }
  deriving (Generic)
instance FromJSON Commit
instance ToJSON Commit
