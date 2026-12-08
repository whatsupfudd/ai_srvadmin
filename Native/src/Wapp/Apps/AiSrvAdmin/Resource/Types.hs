{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Resource.Types where
import Control.Monad (unless, when)
import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Int (Int32, Int64)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Read as TR
import qualified Data.Text.Encoding as TE
import GHC.Generics (Generic)
import Wapp.Apps.AiSrvAdmin.Admin.Types (boundedText,checkedStatus)

-- The catalogue's model, deployment and capability IDs are bigint, not int4.
parseId :: Text -> Parser Int64
parseId t = case TR.decimal t :: Either String (Integer,Text) of
  Right (n,rest) | T.null rest && n>0 && n<=toInteger (maxBound::Int64) && T.pack (show n)==t -> pure (fromInteger n)
  _ -> fail "Invalid resource identifier"

data Target = Target Text Int64 deriving (Eq,Show)
instance FromJSON Target where
  parseJSON = withObject "ResourceTarget" $ \o -> do
    k <- o .: "kind"
    i <- o .: "id"
    case k of
      "newModel" | i == "0" -> pure (Target k 0)
      _ | k `elem` ["model","newDeployment","deployment","newCapability","capability"] -> Target k <$> parseId i
      _ -> fail "Unknown editor target"

data Choice = Choice { choiceId :: Text, choiceLabel :: Text, choiceStatus :: Int32 } deriving (Eq,Show,Generic)
instance FromJSON Choice
instance ToJSON Choice

data Editor = Editor
  { editorKind :: Text, entityId :: Text, parentId :: Text, contextLabel :: Text
  , entityStatus :: Int32, developer :: Text, modelName :: Text, revision :: Text
  , wireModel :: Text, protocol :: Text, region :: Text, capability :: Text
  , constraints :: Text, selectedLabel :: Text, choices :: [Choice]
  , relatedDeployments :: Text, relatedCapabilities :: Text, relatedGrants :: Text, eligibleGrants :: Text
  } deriving (Eq,Show,Generic)
instance FromJSON Editor
instance ToJSON Editor

data Command = CreateModel Text Text Text Int32 | SetModelStatus Int64 Int32
  | CreateDeployment Int64 Int64 Text Text Text Int32 | SetDeploymentStatus Int64 Int64 Int32
  | CreateCapability Int64 Int64 Text Text Int32 | UpdateCapability Int64 Int64 Text Int32
  deriving (Eq,Show)

validateConstraints :: Text -> Parser Text
validateConstraints t = do
  when (T.length t>32768) (fail "Constraints exceed 32768 characters")
  case eitherDecodeStrict' (TE.encodeUtf8 t) :: Either String Value of
    Right (Object _) -> pure t
    _ -> fail "Constraints must be a JSON object"

instance FromJSON Command where
  parseJSON = withObject "ResourceCommand" $ \o -> do
    op <- o .: "operation" :: Parser Text
    s <- o .: "status" >>= checkedStatus
    let ident key = o .: key >>= parseId
        txt key limit = o .: key >>= boundedText limit
        json = o .: "constraints" >>= validateConstraints
    case op of
      "createModel" -> CreateModel <$> txt "developer" 255 <*> txt "modelName" 255 <*> txt "revision" 255 <*> pure s
      "setModelStatus" -> SetModelStatus <$> ident "entityId" <*> pure s
      "createDeployment" -> do
        p <- ident "parentId"
        m <- ident "choiceId"
        w <- txt "wireModel" 512
        pr <- txt "protocol" 255
        rg <- T.strip <$> o .: "region"
        unless (T.length rg<=255 && not (T.any (=='\0') rg)) (fail "Invalid region")
        pure (CreateDeployment p m w pr rg s)
      "setDeploymentStatus" -> SetDeploymentStatus <$> ident "parentId" <*> ident "entityId" <*> pure s
      "createCapability" -> CreateCapability <$> ident "parentId" <*> ident "choiceId" <*> txt "capability" 255 <*> json <*> pure s
      "updateCapability" -> UpdateCapability <$> ident "parentId" <*> ident "entityId" <*> json <*> pure s
      _ -> fail "Unknown resource operation"
