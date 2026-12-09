{-# LANGUAGE ForeignFunctionInterface #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.ModulesDef (exports, ew_plugin_init) where
import Data.Text (Text)
import qualified Native.Registry as Rg
import qualified Native.ABI as ABI
import Wapp.Apps.AiSrvAdmin.Ops

exports :: [(Text, [(Text, NativeLibFunction)])]
exports = [("aisrvadmin.app", [("listCatalogue",listCatalogue),("saveProvider",saveProvider),("getOverview",getOverview),("listActivity",listActivity),("getRequestDetail",getRequestDetail),("getProvisionTree",getProvisionTree),("getAdminEditor",getAdminEditor),("saveAdmin",saveAdmin),("getResourceEditor",getResourceEditor),("saveResource",saveResource),("getConsumerEditor",getConsumerEditor),("saveConsumer",saveConsumer),("getConsumption",getConsumption),("getPricingEditor",getPricingEditor),("savePricing",savePricing),("getFinance",getFinance),("getCostBasis",getCostBasis),("saveBudget",saveBudget),("simulateCost",simulateCost),("listAssets",listAssets),("getAssetDetail",getAssetDetail),("saveAsset",saveAsset),("getAssetAccess",getAssetAccess)])]

ew_plugin_init :: IO ()
ew_plugin_init = do
  _ <- Rg.registerExportsWithABI ABI.nativeABI exports
  pure ()
foreign export ccall "ew_plugin_init" ew_plugin_init :: IO ()
