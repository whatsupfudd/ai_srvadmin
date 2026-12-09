{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Asset.Write (execute) where
import qualified Data.Text as T
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Asset.Types
import Wapp.Apps.AiSrvAdmin.Asset.Statements
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

execute :: P.Pool -> Command -> IO (Either Failure Commit)
execute pool cmd = do
  let (message,session) = case cmd of
        SaveMetadata i n d note -> ("Asset metadata saved.",S.statement (i,n,d,note) saveMetadataStmt)
        SetAssetStatus i s -> ("Asset record status saved; object unchanged.",S.statement (i,s) setStatusStmt)
        SetLinkStatus i l s -> ("Association status saved; asset and object unchanged.",S.statement (i,l,s) setLinkStmt)
  r <- P.use pool session
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Write failed or commit could not be confirmed. Reopen before retrying.")
    Right Nothing -> Left (Failure "conflict" "No change committed: missing record, mismatched association or oversized metadata.")
    Right (Just i) -> Right (Commit (T.pack (show i)) message)
