{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Finance.Read (getFinance,getBasis) where
import qualified Data.Aeson as A
import Data.Text (Text)
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))
import qualified Wapp.Apps.AiSrvAdmin.Usage.Types as U
import Wapp.Apps.AiSrvAdmin.Finance.Types
import Wapp.Apps.AiSrvAdmin.Finance.Statements

decode :: A.FromJSON a => Text -> Either Failure a
decode = either (const (Left (Failure "invalid_projection" "Unexpected financial projection."))) Right . A.eitherDecodeStrict' . TE.encodeUtf8

getFinance :: P.Pool -> Request -> IO (Either Failure Finance)
getFinance pool (Request q@(U.Request p) dim m) = do
  r <- P.use pool (S.statement (U.periodHours q,dim,m) financeStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Finance query failed. Check ADM-08 migration and database schema.")
    Right t -> do
      x <- decode t
      if period x==p && dimension x==dim && (m=="" || budgetMonth x==m) then Right x
        else Left (Failure "invalid_projection" "Finance selection mismatch.")

getBasis :: P.Pool -> BasisTarget -> IO (Either Failure Basis)
getBasis pool (BasisTarget key) = do
  r <- P.use pool (S.statement key basisStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Cost basis query failed.")
    Right Nothing -> Left (Failure "not_found" "Invocation not found or public UUID is ambiguous. Use a qualified i:identifier.")
    Right (Just t) -> decode t
