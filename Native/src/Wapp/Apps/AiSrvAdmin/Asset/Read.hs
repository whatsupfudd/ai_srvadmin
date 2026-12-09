{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Asset.Read (listAssets,getDetail) where
import qualified Data.Aeson as A
import qualified Data.ByteString.Lazy as L
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Wapp.Apps.AiSrvAdmin.Asset.Types
import Wapp.Apps.AiSrvAdmin.Asset.Statements
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))
import qualified Data.Text as T

listAssets :: P.Pool -> Query -> IO (Either Failure Page)
listAssets pool q = do
  r <- P.use pool (S.statement (TE.decodeUtf8 (L.toStrict (A.encode q))) listStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Could not load asset inventory.")
    Right t -> case A.eitherDecodeStrict' (TE.encodeUtf8 t) of
      Right p | query p==q -> Right p
      _ -> Left (Failure "invalid_projection" "Invalid asset inventory projection.")

getDetail :: P.Pool -> DetailTarget -> IO (Either Failure Detail)
getDetail pool (DetailTarget i b) = do
  r <- P.use pool (S.statement (i,b) detailStmt)
  pure $ case r of
    Left _ -> Left (Failure "database_error" "Could not load asset details.")
    Right Nothing -> Left (Failure "not_found" "Asset record not found.")
    Right (Just t) -> case A.eitherDecodeStrict' (TE.encodeUtf8 t) of
      Right d | assetUid (asset d)==T.pack (show i) -> Right d
      _ -> Left (Failure "invalid_projection" "Invalid asset detail projection.")
