{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Resource.Write (execute) where
import qualified Data.Text as T
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Resource.Types
import Wapp.Apps.AiSrvAdmin.Resource.Statements
import Wapp.Apps.AiSrvAdmin.Admin.Types (Commit(..))
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

-- Single atomic DML statement per command. Existing unique and composite FK
-- constraints enforce identity and provider coherence; no implicit upsert.
execute :: P.Pool -> Command -> IO (Either Failure Commit)
execute pool cmd = do
  let (kind,session) = case cmd of
        CreateModel d n r s -> ("model", S.statement (d,n,r,s) createModelStmt)
        SetModelStatus i s -> ("model", S.statement (i,s) setModelStatusStmt)
        CreateDeployment p m w pr rg s -> ("deployment", S.statement (p,m,w,pr,rg,s) createDeploymentStmt)
        SetDeploymentStatus p i s -> ("deployment", S.statement (p,i,s) setDeploymentStatusStmt)
        CreateCapability d f c cfg s -> ("capability", S.statement (d,f,c,cfg,s) createCapabilityStmt)
        UpdateCapability d i cfg s -> ("capability", S.statement (d,i,cfg,s) updateCapabilityStmt)
  r <- P.use pool session
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Database operation failed or commit could not be confirmed. Reload before retrying.")
    Right Nothing -> Left (Failure "conflict" "No change committed: duplicate identity, missing resource, retired parent or incompatible provider. Reopen configuration.")
    Right (Just i) -> Right (Commit kind (T.pack (show i)) "Resource configuration saved.")
