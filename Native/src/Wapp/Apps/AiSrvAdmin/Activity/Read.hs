{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Activity.Read (listActivity, getDetail) where
import qualified Data.Aeson as A
import qualified Data.ByteString.Lazy as B
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))
import Wapp.Apps.AiSrvAdmin.Activity.Types
import Wapp.Apps.AiSrvAdmin.Activity.Statements

decodeProjection :: A.FromJSON a => T.Text -> Either Failure a
decodeProjection = either (Left . Failure "invalid_projection" . T.pack) Right . A.eitherDecodeStrict' . TE.encodeUtf8

listActivity :: P.Pool -> ActivityQuery -> IO (Either Failure ActivityPage)
listActivity pool q = do
  r <- P.use pool (S.statement (TE.decodeUtf8 (B.toStrict (A.encode q))) activityStmt)
  pure $ case r of
    Left e -> Left (Failure "database_error" (T.pack (show e)))
    Right t -> do
      page <- decodeProjection t
      if query page == q && length (entries page) <= 20
        then Right page else Left (Failure "invalid_projection" "Activity query or page size mismatch")

getDetail :: P.Pool -> TextKey -> IO (Either Failure Detail)
getDetail pool k = do
  r <- P.use pool (S.statement k detailStmt)
  pure $ case r of
    Left e -> Left (Failure "database_error" (T.pack (show e)))
    Right Nothing -> Left (Failure "not_found" "Request is not present in the selected ledger.")
    Right (Just t) -> do
      d <- decodeProjection t
      if entryKey (entry d) == k then Right d else Left (Failure "invalid_projection" "Request identity mismatch")

type TextKey = T.Text
