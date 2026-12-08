{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Usage.Types where
import Control.Monad (unless)
import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Int (Int32,Int64)
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (Day,parseTimeM,defaultTimeLocale,formatTime)
import GHC.Generics (Generic)
import Wapp.Apps.AiSrvAdmin.Resource.Types (parseId)
import Wapp.Apps.AiSrvAdmin.Admin.Types (boundedText)

data Request = Request Text deriving (Eq,Show)
instance FromJSON Request where
  parseJSON = withObject "ConsumptionRequest" $ \o -> do
    p <- o .: "period"
    unless (p `elem` ["1h","24h","7d","30d"]) (fail "Unknown period")
    pure (Request p)
periodHours :: Request -> Int32
periodHours (Request p) = case p of
  "1h" -> 1
  "24h" -> 24
  "7d" -> 168
  _ -> 720
newtype PricingTarget = PricingTarget Int64 deriving (Eq,Show)
instance FromJSON PricingTarget where
  parseJSON = withObject "PricingTarget" $ \o -> PricingTarget <$> (o .: "id" >>= parseId)

data PriceCommand = PriceCommand Int64 Text Text Text Text Text Text Text deriving (Eq,Show)
-- Fixed decimal syntax; never parse rates through Double or JS number.
rate :: Text -> Parser Text
rate t = case T.splitOn "." t of
  [a] | whole a -> pure t
  [a,b] | whole a && digits b && T.length b<=9 -> pure t
  _ -> fail "Invalid rate"
  where
    digits x = not (T.null x) && T.all (\c -> c>='0' && c<='9') x
    whole x = digits x && T.length x<=12
utcDay :: Text -> Parser Text
utcDay t = case parseTimeM True defaultTimeLocale "%Y-%m-%d" (T.unpack t) :: Maybe Day of
  Just d | T.length t==10 && T.pack (formatTime defaultTimeLocale "%Y-%m-%d" d)==t && T.take 4 t>="0001" -> pure t
  _ -> fail "Use YYYY-MM-DD"
instance FromJSON PriceCommand where
  parseJSON = withObject "PriceCommand" $ \o -> do
    i <- o .: "id" >>= parseId
    d <- o .: "effectiveDay" >>= utcDay
    m <- o .: "mode"
    c <- o .: "currency"
    unless (m `elem` ["token","unpriced"] && T.length c==3 && T.all (\x -> x>='A' && x<='Z') c) (fail "Invalid mode or currency")
    a <- o .: "inputRate" >>= rate
    b <- o .: "cachedRate" >>= rate
    z <- o .: "outputRate" >>= rate
    note <- o .: "sourceNote" >>= boundedText 1000
    pure (PriceCommand i d m c (if m=="unpriced" then "0" else a) (if m=="unpriced" then "0" else b) (if m=="unpriced" then "0" else z) note)

data Metric = Metric { known :: Text, total :: Maybe Text } deriving (Eq,Show,Generic)
instance FromJSON Metric
instance ToJSON Metric

data Cost = Cost { costCurrency :: Text, pricedRequests :: Text, estimatedCost :: Text } deriving (Eq,Show,Generic)
instance FromJSON Cost
instance ToJSON Cost

data Provider = Provider { providerName :: Text, basis :: Text, invRequests :: Text, scRequests :: Text, providerInput :: Metric, providerOutput :: Metric } deriving (Eq,Show,Generic)
instance FromJSON Provider
instance ToJSON Provider

data Consumption = Consumption
  { period :: Text, windowStart :: Text, asOf :: Text, legacyTimeZone :: Text
  , invocationRequests :: Text, structuredRequests :: Text, usageRows :: Text
  , inputTokens :: Metric, cachedTokens :: Metric, outputTokens :: Metric
  , responseMs :: Metric, structuredMs :: Metric
  , assetCount :: Text, assetBytes :: Text, assetLinks :: Text
  , unpricedRequests :: Text, costs :: [Cost], providers :: [Provider]
  } deriving (Eq,Show,Generic)
instance FromJSON Consumption
instance ToJSON Consumption

data PriceVersion = PriceVersion
  { effectiveDay :: Text, mode :: Text, currency :: Text, inputRate :: Text, cachedRate :: Text, outputRate :: Text, sourceNote :: Text } deriving (Eq,Show,Generic)
instance FromJSON PriceVersion
instance ToJSON PriceVersion

data Pricing = Pricing { capabilityId :: Text, contextLabel :: Text, todayUtc :: Text, versions :: [PriceVersion] } deriving (Eq,Show,Generic)
instance FromJSON Pricing
instance ToJSON Pricing
