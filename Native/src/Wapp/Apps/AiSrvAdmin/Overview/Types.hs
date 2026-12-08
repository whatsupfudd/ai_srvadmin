{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Overview.Types where

import Data.Aeson
import Data.Int (Int32)
import Data.Text (Text)
import GHC.Generics (Generic)

data Period = LastHour | LastDay | LastWeek | LastMonth deriving (Eq, Show, Enum, Bounded)
periodKey :: Period -> Text
periodKey LastHour = "1h"
periodKey LastDay = "24h"
periodKey LastWeek = "7d"
periodKey LastMonth = "30d"
periodHours :: Period -> Int32
periodHours LastHour = 1
periodHours LastDay = 24
periodHours LastWeek = 168
periodHours LastMonth = 720
parsePeriod :: Text -> Maybe Period
parsePeriod k = lookup k [(periodKey p,p) | p <- [minBound..maxBound]]
newtype OverviewRequest = OverviewRequest Period deriving (Eq, Show)
instance FromJSON OverviewRequest where
  parseJSON = withObject "OverviewRequest" $ \o -> do
    k <- o .: "period"
    maybe (fail "Unsupported overview period") (pure . OverviewRequest) (parsePeriod k)

-- Counts are decimal strings; timestamps are explicit UTC ISO 8601 strings.
-- Distinct ledgers, no implicit deduplication. Nothing = no denominator.
data InvocationSummary = InvocationSummary
  { invTotal :: Text, invResponses :: Text, invErrors :: Text, invTimeouts :: Text
  , invUnresolved :: Text, invSuccessPct :: Maybe Text
  } deriving (Eq, Show, Generic)
instance FromJSON InvocationSummary
instance ToJSON InvocationSummary

data StructuredSummary = StructuredSummary
  { scTotal :: Text, scCompleted :: Text, scFailed :: Text, scRunning :: Text
  , scUnknown :: Text, scOverdue :: Text, scSuccessPct :: Maybe Text
  } deriving (Eq, Show, Generic)
instance FromJSON StructuredSummary
instance ToJSON StructuredSummary

data Inventory = Inventory
  { providersEnabled :: Text, modelsEnabled :: Text, deploymentsEnabled :: Text
  , consumersEnabled :: Text, grantsEnabled :: Text, grantsEligible :: Text
  , grantsIneligible :: Text, accountsCredentialIssues :: Text
  } deriving (Eq, Show, Generic)
instance FromJSON Inventory
instance ToJSON Inventory

data Outstanding = Outstanding
  { invOutstanding :: Text, scRecordedRunning :: Text, scDeadlinePassed :: Text
  } deriving (Eq, Show, Generic)
instance FromJSON Outstanding
instance ToJSON Outstanding

data Bucket = Bucket
  { bucketStart :: Text, bucketEnd :: Text, bucketInvocations :: Text, bucketStructured :: Text }
  deriving (Eq, Show, Generic)
instance FromJSON Bucket
instance ToJSON Bucket

data ProviderActivity = ProviderActivity
  { provider :: Text, basis :: Text, providerInvocations :: Text, providerStructured :: Text }
  deriving (Eq, Show, Generic)
instance FromJSON ProviderActivity
instance ToJSON ProviderActivity

data Overview = Overview
  { period :: Text, windowStart :: Text, asOf :: Text, legacyTimeZone :: Text
  , invocations :: InvocationSummary, structured :: StructuredSummary
  , inventory :: Inventory, outstanding :: Outstanding
  , buckets :: [Bucket], providers :: [ProviderActivity]
  } deriving (Eq, Show, Generic)
instance FromJSON Overview
instance ToJSON Overview
