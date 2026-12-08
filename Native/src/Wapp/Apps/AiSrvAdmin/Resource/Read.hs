{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Resource.Read (getEditor) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Resource.Types
import Wapp.Apps.AiSrvAdmin.Resource.Statements
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))
getEditor :: P.Pool -> Target -> IO (Either Failure Editor)
getEditor pool (Target k i) = do
  r <- P.use pool (S.statement (k,i) editorStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Could not load resource configuration.")
    Right Nothing -> Left (Failure "not_found" "Resource missing or parent retired. Reload provisioning.")
    Right (Just t) -> case A.eitherDecodeStrict' (TE.encodeUtf8 t) of
      Right e | editorKind e==k && (if T.isPrefixOf "new" k then parentId e else entityId e)==T.pack (show i) -> Right e
      _ -> Left (Failure "invalid_projection" "Resource editor identity or projection mismatch.")
