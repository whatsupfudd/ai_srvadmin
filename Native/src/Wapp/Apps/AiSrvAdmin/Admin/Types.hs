{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Admin.Types where

import Control.Monad (unless, when)
import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Aeson.Key (Key)
import Data.Int (Int32)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Read as TR
import qualified Data.Text.Encoding as TE
import GHC.Generics (Generic)

-- IDs are serial/int4 in the existing AI Server schema. JSON uses strings.
positiveId :: Text -> Parser Int32
positiveId t = case TR.decimal t :: Either String (Integer, Text) of
  Right (n, rest) | T.null rest && n > 0 && n <= 2147483647 -> pure (fromInteger n)
  _ -> fail "Invalid resource identity"

identifier :: Object -> Key -> Parser Int32
identifier o k = o .: k >>= positiveId

boundedText :: Int -> Text -> Parser Text
boundedText limit raw = do
  let x = T.strip raw
  unless (not (T.null x) && T.length x <= limit && not (T.any (=='\0') x)) (fail "Missing or invalid text field")
  pure x

checkedStatus :: Int32 -> Parser Int32
checkedStatus s | s `elem` [1,2,3] = pure s
                | otherwise = fail "Invalid catalogue status"

data EditorTarget = EditorTarget Text Int32 deriving (Eq, Show)
instance FromJSON EditorTarget where
  parseJSON = withObject "EditorTarget" $ \o -> do
    k <- o .: "kind"
    unless (k `elem` ["newAccount","account","newFunction","function"]) (fail "Unknown editor kind")
    EditorTarget k <$> identifier o "id"

data CredentialMeta = CredentialMeta
  { credentialLabel :: Text, credentialStatus :: Int32, credentialCreated :: Text
  , credentialNonEmpty :: Bool
  } deriving (Eq, Show, Generic)
instance FromJSON CredentialMeta
instance ToJSON CredentialMeta

data Editor = Editor
  { editorKind :: Text, entityId :: Text, providerId :: Text, providerName :: Text, providerStatus :: Int32
  , entityName :: Text, entityStatus :: Int32, authMethod :: Int32
  , endpoint :: Text, pricingRule :: Text, privilegeRule :: Text, categories :: Text
  , credentials :: [CredentialMeta]
  } deriving (Eq, Show, Generic)
instance FromJSON Editor
instance ToJSON Editor

-- No Show instance: this type contains a write-only secret.
data Command
  = SaveAccount Int32 Int32 Text Int32 -- provider, account (0=create), name, status
  | SaveFunction Int32 Int32 Text Int32 Text Text Text Text -- provider, function, label, status, endpoint, pricing, privilege, category JSON
  | ChangeCredential Int32 Int32 Text Text Text -- provider, account, operation, label, secret

instance FromJSON Command where
  parseJSON = withObject "AdminCommand" $ \o -> do
    op <- o .: "operation" :: Parser Text
    p <- identifier o "providerId"
    case op of
      "saveAccount" -> SaveAccount p <$> optionalId o <*> (o .: "name" >>= boundedText 255) <*> (o .: "status" >>= checkedStatus)
      "saveFunction" -> do
        i <- optionalId o
        n <- o .: "name" >>= boundedText 120
        s <- o .: "status" >>= checkedStatus
        ep <- o .: "endpoint" >>= boundedText 4000
        pr <- o .: "pricingRule" >>= boundedText 4000
        vr <- o .: "privilegeRule" >>= boundedText 4000
        raw <- o .: "categories"
        cs <- validateCategories raw
        pure (SaveFunction p i n s ep pr vr cs)
      "installCredential" -> credential o p op
      "rotateCredential" -> credential o p op
      "disableCredentials" -> ChangeCredential p <$> identifier o "entityId" <*> pure op <*> pure "" <*> pure ""
      _ -> fail "Unknown administration operation"
    where
      optionalId o = do
        t <- o .: "entityId"
        if T.null t then pure 0 else positiveId t
      credential o p op = do
        i <- identifier o "entityId"
        l <- o .: "credentialLabel" >>= boundedText 255
        s <- o .: "secret"
        when (T.null (T.strip s) || T.length s > 16384 || T.any (=='\0') s) (fail "Invalid credential value")
        -- Preserve exact bytes/characters: trimming would change a credential.
        pure (ChangeCredential p i op l s)

validateCategories :: Text -> Parser Text
validateCategories t = do
  when (T.length t > 4096) (fail "Categories too long")
  case eitherDecodeStrict' (TE.encodeUtf8 t) :: Either String [Text] of
    Right xs | length xs <= 64 && all (\x -> not (T.null (T.strip x)) && T.length x <= 32 && not (T.any (=='\0') x)) xs -> pure t
    _ -> fail "Categories must be a JSON array of strings (up to 64 entries, each 1–32 characters)"

data Commit = Commit { committedKind :: Text, committedId :: Text, committedMessage :: Text } deriving (Eq, Show, Generic)
instance ToJSON Commit
instance FromJSON Commit
