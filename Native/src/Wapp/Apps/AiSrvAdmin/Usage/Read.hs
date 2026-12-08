{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Usage.Read (getConsumption,getPricing) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Usage.Types
import Wapp.Apps.AiSrvAdmin.Usage.Statements
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

decode :: A.FromJSON a => T.Text -> Either Failure a
decode = either (const (Left (Failure "invalid_projection" "Unexpected consumption or pricing projection."))) Right . A.eitherDecodeStrict' . TE.encodeUtf8

getConsumption :: P.Pool -> Request -> IO (Either Failure Consumption)
getConsumption pool q@(Request p) = do
  r <- P.use pool (S.statement (periodHours q) consumptionStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Consumption query failed. Check that the ADM-07 rate table is installed.")
    Right t -> do
      x <- decode t
      if period x==p then Right x else Left (Failure "invalid_projection" "Period mismatch.")

getPricing :: P.Pool -> PricingTarget -> IO (Either Failure Pricing)
getPricing pool (PricingTarget i) = do
  r <- P.use pool (S.statement i pricingStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Pricing query failed. Check the ADM-07 migration.")
    Right Nothing -> Left (Failure "not_found" "Capability no longer exists.")
    Right (Just t) -> do
      x <- decode t
      if capabilityId x==T.pack (show i) then Right x else Left (Failure "invalid_projection" "Capability mismatch.")
