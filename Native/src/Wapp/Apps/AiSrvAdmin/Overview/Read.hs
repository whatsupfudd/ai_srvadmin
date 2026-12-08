{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Overview.Read (getOverview) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))
import Wapp.Apps.AiSrvAdmin.Overview.Types
import Wapp.Apps.AiSrvAdmin.Overview.Statements

getOverview :: P.Pool -> Period -> IO (Either Failure Overview)
getOverview pool p = do
  result <- P.use pool (S.statement (periodHours p) overviewStmt)
  pure $ case result of
    Left err -> Left (Failure "database_error" (T.pack (show err)))
    Right payload -> case A.eitherDecodeStrict' (TE.encodeUtf8 payload) of
      Left err -> Left (Failure "invalid_projection" (T.pack err))
      Right overview
        | period overview == periodKey p -> Right overview
        | otherwise -> Left (Failure "invalid_projection" "Overview period mismatch")
