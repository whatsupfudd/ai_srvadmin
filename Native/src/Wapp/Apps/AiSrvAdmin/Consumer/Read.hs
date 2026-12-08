{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Consumer.Read (getEditor) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Consumer.Types
import Wapp.Apps.AiSrvAdmin.Consumer.Statements
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

getEditor :: P.Pool -> Target -> IO (Either Failure Editor)
getEditor pool (Target k i) = do
  r <- P.use pool (S.statement (k,i) editorStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Could not load consumer configuration.")
    Right Nothing -> Left (Failure "not_found" "Consumer or grant not found, or consumer retired. Reload provisioning.")
    Right (Just t) -> case A.eitherDecodeStrict' (TE.encodeUtf8 t) of
      Right e | editorKind e == k && (case k of
                  "newConsumer" -> entityId e == "" && consumerId e == "0"
                  "newGrant" -> consumerId e == T.pack (show i) && entityId e == ""
                  _ -> entityId e == T.pack (show i)) -> Right e
      _ -> Left (Failure "invalid_projection" "Invalid consumer editor projection.")
