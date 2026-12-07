{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Types where
import Data.Aeson
import Data.Text (Text)
import qualified Data.Text as T
import Data.Int (Int32)
import Data.UUID (UUID)
import qualified Data.UUID as U

data Catalogue = Providers | Accounts | Functions | Models | Deployments | Capabilities | Consumers | Grants deriving (Eq, Show, Enum, Bounded)
key :: Catalogue -> Text
key x = case x of
  Providers -> "providers"; Accounts -> "accounts"; Functions -> "functions"; Models -> "models"
  Deployments -> "deployments"; Capabilities -> "capabilities"; Consumers -> "consumers"; Grants -> "grants"
parseCatalogue :: Text -> Maybe Catalogue
parseCatalogue t = lookup t [(key c,c) | c <- [minBound..maxBound]]

data ListRequest = ListRequest Catalogue deriving Show
instance FromJSON ListRequest where
  parseJSON = withObject "ListRequest" $ \o -> do
    k <- o .: "catalogue"
    maybe (fail "Unknown catalogue") (pure . ListRequest) (parseCatalogue k)

data ProviderInput = ProviderInput { providerId :: Maybe UUID, name :: Text, description :: Text, status :: Int32 } deriving Show
instance FromJSON ProviderInput where
  parseJSON = withObject "ProviderInput" $ \o -> do
    ident <- o .: "id"
    i <- if T.null ident then pure Nothing else maybe (fail "Invalid provider UUID") (pure . Just) (U.fromText ident)
    ProviderInput i <$> o .: "name" <*> o .: "description" <*> o .: "status"

validateProvider :: ProviderInput -> Either Text ProviderInput
validateProvider p
  | T.null (T.strip (name p)) || T.length (name p) > 120 = Left "Enter a provider name (1–120 characters)."
  | T.length (description p) > 4000 = Left "Description exceeds 4,000 characters."
  | status p `notElem` [1,2,3] = Left "Invalid provider status."
  | otherwise = Right p { name = T.strip (name p) }

data Row = Row { rowId :: Text, rowName :: Text, rowDetail :: Text, rowStatus :: Int32, rowNote :: Text } deriving (Eq, Show)
instance ToJSON Row where
  toJSON (Row i n d s a) = object ["id" .= i, "name" .= n, "detail" .= d, "status" .= s, "note" .= a]

data Failure = Failure Text Text deriving Show
failure :: Failure -> Value
failure (Failure c m) = object ["ok" .= False, "code" .= c, "message" .= m]
success :: Catalogue -> [Row] -> Maybe Text -> Value
success c rows notice = object ["ok" .= True, "data" .= object ["catalogue" .= key c,"rows" .= rows,"notice" .= notice]]
