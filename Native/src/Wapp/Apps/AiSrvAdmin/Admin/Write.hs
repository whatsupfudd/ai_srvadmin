{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Admin.Write (execute) where
import qualified Data.Text as T
import qualified Hasql.Pool as P
import qualified Hasql.Transaction as Tx
import qualified Hasql.Transaction.Sessions as TS
import Wapp.Apps.AiSrvAdmin.Admin.Statements
import Wapp.Apps.AiSrvAdmin.Admin.Types
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

-- Separate LOCK and DML statements in READ COMMITTED: the DML receives a fresh
-- snapshot after waiting for a competing writer. The transaction library owns
-- commit/rollback and retries. Never render Hasql errors containing parameters.
execute :: P.Pool -> Command -> IO (Either Failure Commit)
execute pool cmd = do
  result <- P.use pool (TS.transaction TS.ReadCommitted TS.Write (runCommand cmd))
  pure $ case result of
    Left _ -> Left (Failure "database_error" "Database operation failed or its commit could not be confirmed. Reload before retrying.")
    Right Nothing -> Left (Failure "conflict" "No change committed: resource missing, duplicate identity, unsupported credential mode, or active credential set changed. Reopen the editor.")
    Right (Just x) -> Right x

runCommand :: Command -> Tx.Transaction (Maybe Commit)
runCommand cmd = case cmd of
  SaveAccount p i n s -> do
    Tx.sql "lock table servaccount in share row exclusive mode"
    r <- if i==0 then Tx.statement (p,n,s) createAccountStmt else Tx.statement (p,i,n,s) updateAccountStmt
    pure (fmap (ack "account" "Provider account saved.") r)
  SaveFunction p i n s ep pr vr cs -> do
    Tx.sql "lock table servfunction in share row exclusive mode"
    r <- if i==0 then Tx.statement (p,n,s,ep,pr,vr,cs) createFunctionStmt else Tx.statement (p,i,n,s,ep,pr,vr,cs) updateFunctionStmt
    pure (fmap (ack "function" "Service function saved.") r)
  ChangeCredential p i op l secret -> do
    -- Match the AI Server provisioning scripts' lock order.
    Tx.sql "lock table servaccount in share row exclusive mode"
    Tx.sql "lock table servauth in share row exclusive mode"
    r <- Tx.statement (p,i,op,l,secret) credentialStmt
    case r of
      Nothing -> Tx.condemn
      Just _ -> pure ()
    pure (fmap (ack "account" (case op of
      "installCredential" -> "Credential installed."
      "rotateCredential" -> "Active credentials replaced."
      _ -> "All active credentials disabled.")) r)
  where ack kind msg i = Commit kind (T.pack (show i)) msg
