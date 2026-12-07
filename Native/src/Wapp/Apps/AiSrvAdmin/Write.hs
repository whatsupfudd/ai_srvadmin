{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Write where
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import qualified Data.Text as T
import Wapp.Apps.AiSrvAdmin.Types
import Wapp.Apps.AiSrvAdmin.Statements
import Wapp.Apps.AiSrvAdmin.Read (row)

-- A single SQL statement is the atomic write. No separate read/write race.
saveProvider :: P.Pool -> ProviderInput -> IO (Either Failure Row)
saveProvider pool p = do
  r <- P.use pool $ case providerId p of
    Nothing -> S.statement (name p,description p,status p) createProviderStmt
    Just i -> S.statement (i,name p,description p,status p) updateProviderStmt
  pure $ case r of
    Left e -> Left (Failure "database_error" (T.pack (show e)))
    Right Nothing -> Left (Failure "conflict" "Provider name already exists, or the selected provider no longer matches. Reload the catalogue.")
    Right (Just x) -> Right (row x)
