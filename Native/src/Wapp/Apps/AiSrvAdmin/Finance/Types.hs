{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE DuplicateRecordFields #-}
module Wapp.Apps.AiSrvAdmin.Finance.Types where
import Control.Monad (unless)
import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Int (Int32)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Read as TR
import qualified Data.UUID as UUID
import GHC.Generics (Generic)
import qualified Wapp.Apps.AiSrvAdmin.Usage.Types as U
import Wapp.Apps.AiSrvAdmin.Admin.Types (positiveId,boundedText)

-- All identifiers, counts and money quantities remain strings on the wire.
data Request = Request U.Request Text Text deriving (Eq,Show)
month :: Text -> Parser Text
month t = do
  d <- U.utcDay t
  unless (T.takeEnd 3 d == "-01") (fail "Budget month must be the first UTC day")
  pure d
instance FromJSON Request where
  parseJSON = withObject "FinanceRequest" $ \o -> do
    q <- parseJSON (Object o)
    dim <- o .: "dimension"
    unless (dim `elem` ["consumer","provider","model","deployment"]) (fail "Invalid allocation dimension")
    m <- o .: "budgetMonth"
    Request q dim <$> (if T.null m then pure "" else month m)

newtype BasisTarget = BasisTarget Text deriving (Eq,Show)
instance FromJSON BasisTarget where
  parseJSON = withObject "BasisTarget" $ \o -> do
    raw <- T.strip <$> o .: "entryKey"
    case T.stripPrefix "i:" raw of
      Just rest -> do
        i <- positiveId rest
        pure (BasisTarget ("i:" <> T.pack (show i)))
      Nothing -> case UUID.fromText raw of
        Just u -> pure (BasisTarget (UUID.toText u))
        Nothing -> fail "Invalid invocation identity"

currencyCode :: Text -> Parser Text
currencyCode t = do
  unless (T.length t==3 && T.all (\c -> c>='A' && c<='Z') t) (fail "Invalid currency code")
  pure t

-- Parse fixed point directly to integer nanounits, never Double. U.rate
-- validates 12 integral/9 fractional digits and the decimal syntax.
rateUnits :: Text -> Integer
rateUnits t = case T.splitOn "." t of
  [a] -> read (T.unpack a) * 1000000000
  [a,b] -> read (T.unpack a) * 1000000000 + read (T.unpack (T.justifyLeft 9 '0' b))
  _ -> error "rateUnits: validated decimal required"

data BudgetCommand = BudgetCommand Text Int32 Text Text Int32 Int32 Text deriving (Eq,Show)
instance FromJSON BudgetCommand where
  parseJSON = withObject "BudgetCommand" $ \o -> do
    m <- o .: "month" >>= month
    s <- o .: "scopeId"
    i <- if s=="0" then pure 0 else positiveId s
    c <- o .: "currency" >>= currencyCode
    a <- o .: "amount" >>= U.rate
    unless (rateUnits a>0) (fail "Budget amount must be positive")
    w <- o .: "warningPercent"
    st <- o .: "status"
    unless (w>=1 && w<=100 && st `elem` [1,2]) (fail "Invalid warning threshold or status")
    n <- o .: "note" >>= boundedText 1000
    pure (BudgetCommand m i c a w st n)

-- Scenario calculation assumes input includes cache, no extra units or FX.
data Rates = Rates Integer Integer Integer deriving (Eq,Show)
data Scenario = Scenario Text Integer Integer Integer Rates Rates deriving (Eq,Show)
countValue :: Text -> Parser Integer
countValue t = case TR.decimal t :: Either String (Integer,Text) of
  Right (n,rest) | T.null rest && T.length t<=19 && n<=9223372036854775807 && T.pack (show n)==t -> pure n
  _ -> fail "Invalid token count"
instance FromJSON Scenario where
  parseJSON = withObject "Scenario" $ \o -> do
    c <- o .: "currency" >>= currencyCode
    i <- o .: "input" >>= countValue
    k <- o .: "cached" >>= countValue
    z <- o .: "output" >>= countValue
    unless (k<=i) (fail "Cached input exceeds input")
    let r key = rateUnits <$> (o .: key >>= U.rate)
    base <- Rates <$> r "baseInput" <*> r "baseCached" <*> r "baseOutput"
    alternative <- Rates <$> r "altInput" <*> r "altCached" <*> r "altOutput"
    pure (Scenario c i k z base alternative)

data Simulation = Simulation { currency :: Text, baseline :: Text, alternative :: Text, difference :: Text } deriving (Eq,Show,Generic)
instance ToJSON Simulation
instance FromJSON Simulation

fixed15 :: Integer -> Text
fixed15 n = (if n<0 then "-" else "") <> T.pack (show whole) <> "." <> T.justifyRight 15 '0' (T.pack (show frac))
  where (whole,frac) = abs n `divMod` 1000000000000000

simulate :: Scenario -> Simulation
simulate (Scenario c i k o a b) = Simulation c (fixed15 x) (fixed15 y) (fixed15 (y-x))
  where cost (Rates ri rk ro) = (i-k)*ri+k*rk+o*ro
        x=cost a
        y=cost b

data Cost = Cost { currency :: Text, priced :: Text, amount :: Text } deriving (Eq,Show,Generic)
instance FromJSON Cost
instance ToJSON Cost

data Allocation = Allocation
  { groupId :: Text, label :: Text, basis :: Text, invocations :: Text, structured :: Text, unpriced :: Text
  , inputKnown :: Text, inputTotal :: Maybe Text, outputKnown :: Text, outputTotal :: Maybe Text
  , elapsedKnown :: Text, elapsedMeanMs :: Maybe Text, costs :: [Cost] } deriving (Eq,Show,Generic)
instance FromJSON Allocation
instance ToJSON Allocation

data Trend = Trend { bucketStart :: Text, invocations :: Text, structured :: Text, unpriced :: Text, costs :: [Cost] } deriving (Eq,Show,Generic)
instance FromJSON Trend
instance ToJSON Trend

data Budget = Budget
  { budgetId :: Text, scopeId :: Text, scopeLabel :: Text, currency :: Text, ceiling :: Text
  , warningPercent :: Int32, status :: Int32, note :: Text, used :: Maybe Text, usedPercent :: Maybe Text
  , budgetState :: Text, invocations :: Text, structured :: Text, unpriced :: Text, sameCurrency :: Text, otherCurrency :: Text
  } deriving (Eq,Show,Generic)
instance FromJSON Budget
instance ToJSON Budget

data Consumer = Consumer { id :: Text, name :: Text, status :: Int32 } deriving (Eq,Show,Generic)
instance FromJSON Consumer
instance ToJSON Consumer

data Sample = Sample { entryKey :: Text, requestId :: Text, label :: Text, currency :: Text, amount :: Text } deriving (Eq,Show,Generic)
instance FromJSON Sample
instance ToJSON Sample

data Leader = Leader { groupId :: Text, label :: Text, basis :: Text, currency :: Text, priced :: Text, amount :: Text, sharePercent :: Maybe Text } deriving (Eq,Show,Generic)
instance FromJSON Leader
instance ToJSON Leader

data Finance = Finance
  { period :: Text, dimension :: Text, budgetMonth :: Text, windowStart :: Text, asOf :: Text, legacyTimeZone :: Text
  , invocations :: Text, structured :: Text, unpriced :: Text, costs :: [Cost], allocations :: [Allocation], trend :: [Trend]
  , budgets :: [Budget], consumers :: [Consumer], samples :: [Sample], leaders :: [Leader] } deriving (Eq,Show,Generic)
instance FromJSON Finance
instance ToJSON Finance

data Basis = Basis
  { entryKey :: Text, requestId :: Text, consumer :: Text, provider :: Text, providerBasis :: Text, model :: Text, deployment :: Text
  , capability :: Text, submitted :: Text, asOf :: Text, input :: Maybe Text, cached :: Maybe Text, output :: Maybe Text
  , rateDay :: Maybe Text, rateMode :: Maybe Text, currency :: Maybe Text, inputRate :: Maybe Text, cachedRate :: Maybe Text
  , outputRate :: Maybe Text, source :: Maybe Text, amount :: Maybe Text, reason :: Text } deriving (Eq,Show,Generic)
instance FromJSON Basis
instance ToJSON Basis
