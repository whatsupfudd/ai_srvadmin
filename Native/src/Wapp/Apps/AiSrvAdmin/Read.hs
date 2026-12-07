module Wapp.Apps.AiSrvAdmin.Read where
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import qualified Data.Vector as V
import qualified Data.Text as T
import Wapp.Apps.AiSrvAdmin.Types
import Wapp.Apps.AiSrvAdmin.Statements

row :: DbRow -> Row
row (i,n,d,s,a) = Row i n d s a

list :: P.Pool -> Catalogue -> IO (Either Failure [Row])
list pool c = do
  result <- P.use pool (S.statement () (listStmt c))
  pure $ either (Left . Failure (T.pack "database_error") . T.pack . show) (Right . map row . V.toList) result
