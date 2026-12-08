{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Consumer.Write (execute) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Transaction as Tx
import qualified Hasql.Transaction.Sessions as TS
import Wapp.Apps.AiSrvAdmin.Consumer.Statements
import Wapp.Apps.AiSrvAdmin.Consumer.Types
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

-- Do not return/log Hasql errors or token-containing payloads.
execute :: P.Pool -> Command -> IO (Either Failure Commit)
execute pool cmd = do
  r <- P.use pool (TS.transaction TS.ReadCommitted TS.Write (runCommand cmd))
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Operation failed or commit could not be confirmed. Reload before retrying; if a token was lost, rotate it.")
    Right Nothing -> Left (Failure "conflict" "No change committed: duplicate, missing resource, retired parent, or credential state changed. Reopen the editor.")
    Right (Just x) -> Right x

-- Separate locks give the mutation a fresh READ COMMITTED snapshot. The lock
-- order follows the existing suspension script: account, authentication,
-- connection, cancellation. No provider calls are made.
lockConsumer :: Tx.Transaction ()
lockConsumer = do
  Tx.sql "lock table account in share row exclusive mode"
  Tx.sql "lock table authentication in share row exclusive mode"
  Tx.sql "lock table cconnection in share row exclusive mode"
  Tx.sql "lock table ccancel in share row exclusive mode"

runCommand :: Command -> Tx.Transaction (Maybe Commit)
runCommand cmd = case cmd of
  CreateConsumer n s -> fmap (fmap (ack "consumer" "Consumer registered.")) (Tx.statement (n,s) createConsumerStmt)
  SetConsumerStatus i s -> do
    lockConsumer
    r <- Tx.statement (i,s) setConsumerStatusStmt
    pure (fmap (ack "consumer" (if s==1 then "Consumer enabled; revoked credentials and sessions are not restored." else "Consumer status saved; active credentials revoked and recorded sessions cancelled.")) r)
  ChangeToken i op -> do
    lockConsumer
    r <- Tx.statement (i,op) tokenStmt
    case r >>= decodeCommit of
      Just c | committedId c == T.pack (show i) && committedKind c == "consumer" && tokenMatches op c -> pure (Just c)
      _ -> Tx.condemn >> pure Nothing
  CreateGrant a c p s lim -> fmap (fmap (ack "grant" "Resource grant registered.")) (Tx.statement (a,c,p,s,lim) createGrantStmt)
  UpdateGrant a g s lim -> fmap (fmap (ack "grant" "Resource grant saved.")) (Tx.statement (a,g,s,lim) updateGrantStmt)
  where
    ack kind msg i = Commit kind (T.pack (show i)) msg Nothing
    decodeCommit t = either (const Nothing) Just (A.eitherDecodeStrict' (TE.encodeUtf8 t))
    tokenMatches op c = case oneTimeToken c of
      Just t -> op `elem` ["issueToken","rotateToken"] && T.isPrefixOf "ais_" t && T.length t==68
      Nothing -> op `elem` ["revokeTokens","cancelSessions"]
