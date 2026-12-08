{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Finance.Write (saveBudget) where
import qualified Data.Text as T
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))
import Wapp.Apps.AiSrvAdmin.Admin.Types (Commit(..))
import Wapp.Apps.AiSrvAdmin.Finance.Types
import Wapp.Apps.AiSrvAdmin.Finance.Statements

saveBudget :: P.Pool -> BudgetCommand -> IO (Either Failure Commit)
saveBudget pool (BudgetCommand m i c a w s n) = do
  r <- P.use pool (S.statement (m,i,c,a,w,s,n) saveBudgetStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Budget write failed or commit could not be confirmed. Refresh before retrying.")
    Right Nothing -> Left (Failure "not_found" "Consumer no longer exists.")
    Right (Just uid) -> Right (Commit "budget" (T.pack (show uid)) "Informational budget saved. Refresh Analysis to see the recalculated observation.")
