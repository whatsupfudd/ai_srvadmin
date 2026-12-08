{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Admin.Read (getEditor) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Admin.Types
import Wapp.Apps.AiSrvAdmin.Admin.Statements
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

getEditor :: P.Pool -> EditorTarget -> IO (Either Failure Editor)
getEditor pool (EditorTarget k i) = do
  result <- P.use pool (S.statement (k,i) editorStmt)
  pure $ case result of
    Left _ -> Left (Failure "database_error" "Could not load resource configuration.")
    Right Nothing -> Left (Failure "not_found" "Resource not found or provider is retired. Reload provisioning.")
    Right (Just payload) -> case A.eitherDecodeStrict' (TE.encodeUtf8 payload) of
      Left _ -> Left (Failure "invalid_projection" "Invalid editor projection.")
      Right e | editorKind e == k && (if k `elem` ["newAccount","newFunction"] then providerId e else entityId e) == T.pack (show i) -> Right e
      Right _ -> Left (Failure "invalid_projection" "Editor identity mismatch.")
