{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Usage.Write (savePricing) where
import qualified Data.Text as T
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Usage.Types
import Wapp.Apps.AiSrvAdmin.Usage.Statements
import Wapp.Apps.AiSrvAdmin.Admin.Types (Commit(..))
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

savePricing :: P.Pool -> PriceCommand -> IO (Either Failure Commit)
savePricing pool (PriceCommand i d m c a b z n) = do
  r <- P.use pool (S.statement (i,d,m,c,a,b,z,n) appendRateStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Rate write failed or commit could not be confirmed. Reopen pricing before retrying.")
    Right Nothing -> Left (Failure "conflict" "Capability missing or a rate already exists for this UTC day. No rate overwritten.")
    Right (Just k) -> Right (Commit "pricing" (T.pack (show k)) "Rate version registered.")
