{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Ops where
import qualified Data.Aeson as A
import qualified Data.ByteString.Lazy as Lbs
import Data.Text (Text)
import qualified Data.Text as T
import Hasql.Pool (Pool)
import Wapp.Apps.AiSrvAdmin.Types
import qualified Wapp.Apps.AiSrvAdmin.Read as R
import qualified Wapp.Apps.AiSrvAdmin.Write as W
import qualified Wapp.Apps.AiSrvAdmin.Overview.Types as O
import qualified Wapp.Apps.AiSrvAdmin.Overview.Read as OR

import qualified Wapp.Apps.AiSrvAdmin.Activity.Types as AT
import qualified Wapp.Apps.AiSrvAdmin.Activity.Read as AR
import qualified Wapp.Apps.AiSrvAdmin.Provision.Read as PR
import qualified Wapp.Apps.AiSrvAdmin.Admin.Read as ADR
import qualified Wapp.Apps.AiSrvAdmin.Admin.Write as ADW

import qualified Wapp.Apps.AiSrvAdmin.Resource.Read as RR
import qualified Wapp.Apps.AiSrvAdmin.Resource.Write as RW

import qualified Wapp.Apps.AiSrvAdmin.Consumer.Read as CR
import qualified Wapp.Apps.AiSrvAdmin.Consumer.Write as CW

type NativeLibFunction = Pool -> (A.Value, Maybe Text) -> IO (Either String Lbs.ByteString)
-- Development sandbox: no principal or role checks, no API transport.
listCatalogue :: NativeLibFunction
listCatalogue pool (raw,_) = case A.fromJSON raw of
  A.Error e -> respond (failure (Failure "invalid_request" (T.pack e)))
  A.Success (ListRequest c) -> do
    r <- R.list pool c
    respond $ either failure (\rows -> success c rows Nothing) r

saveProvider :: NativeLibFunction
saveProvider pool (raw,_) = case A.fromJSON raw of
  A.Error e -> respond (failure (Failure "invalid_request" (T.pack e)))
  A.Success p -> case validateProvider p of
    Left m -> respond (failure (Failure "invalid_request" m))
    Right valid -> do
      r <- W.saveProvider pool valid
      -- Return committed row directly, not a potentially failing subsequent read.
      respond $ either failure (\x -> success Providers [x] (Just "Provider saved. Reload to see the full catalogue.")) r

respond :: A.Value -> IO (Either String Lbs.ByteString)
respond = pure . Right . A.encode


getOverview :: NativeLibFunction
getOverview pool (raw,_) = case A.fromJSON raw of
  A.Error e -> respond (failure (Failure "invalid_request" (T.pack e)))
  A.Success (O.OverviewRequest p) -> do
    r <- OR.getOverview pool p
    respond $ either failure (\x -> A.object ["ok" A..= True, "data" A..= x]) r


listActivity :: NativeLibFunction
listActivity pool (raw,_) = case A.fromJSON raw of
  A.Error e -> respond (failure (Failure "invalid_request" (T.pack e)))
  A.Success q -> AR.listActivity pool q >>= respond . either failure envelope

getRequestDetail :: NativeLibFunction
getRequestDetail pool (raw,_) = case A.fromJSON raw of
  A.Error e -> respond (failure (Failure "invalid_request" (T.pack e)))
  A.Success (AT.DetailRequest k) -> AR.getDetail pool k >>= respond . either failure envelope

getProvisionTree :: NativeLibFunction
getProvisionTree pool _ = PR.getTree pool >>= respond . either failure envelope

envelope :: A.ToJSON a => a -> A.Value
envelope x = A.object ["ok" A..= True,"data" A..= x]

getAdminEditor :: NativeLibFunction
getAdminEditor pool (raw,_) = case A.fromJSON raw of
  A.Error _ -> respond (failure (Failure "invalid_request" "Invalid editor identity."))
  A.Success target -> ADR.getEditor pool target >>= respond . either failure envelope

saveAdmin :: NativeLibFunction
saveAdmin pool (raw,_) = case A.fromJSON raw of
  A.Error _ -> respond (failure (Failure "invalid_request" "Check the resource fields, status, categories and credential input."))
  A.Success cmd -> ADW.execute pool cmd >>= respond . either failure envelope

getResourceEditor :: NativeLibFunction
getResourceEditor pool (raw,_) = case A.fromJSON raw of
  A.Error _ -> respond (failure (Failure "invalid_request" "Invalid resource identity."))
  A.Success target -> RR.getEditor pool target >>= respond . either failure envelope

saveResource :: NativeLibFunction
saveResource pool (raw,_) = case A.fromJSON raw of
  A.Error _ -> respond (failure (Failure "invalid_request" "Check identity, status, required fields and JSON constraints."))
  A.Success cmd -> RW.execute pool cmd >>= respond . either failure envelope

getConsumerEditor :: NativeLibFunction
getConsumerEditor pool (raw,_) = case A.fromJSON raw of
  A.Error _ -> respond (failure (Failure "invalid_request" "Invalid consumer editor identity."))
  A.Success target -> CR.getEditor pool target >>= respond . either failure envelope

saveConsumer :: NativeLibFunction
saveConsumer pool (raw,_) = case A.fromJSON raw of
  A.Error _ -> respond (failure (Failure "invalid_request" "Check consumer identity, status, resource selection and token ceiling."))
  A.Success cmd -> CW.execute pool cmd >>= respond . either failure envelope
