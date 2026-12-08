-- Run from repository root; no Python, Git, database or external packages.
module Main where
import Control.Monad (forM_,unless)
import Data.Char (isSpace)
import Data.List (isInfixOf,isPrefixOf,nub,sort)
import System.Exit (die)
assert :: String -> Bool -> IO ()
assert label ok = unless ok (die ("FAIL: "++label))
contains :: String -> String -> Bool
contains a b = filter (not . isSpace) a `isInfixOf` filter (not . isSpace) b
main :: IO ()
main = do
  let elm="Wapp/wapp/AiSrvAdmin/"; hs="Native/src/Wapp/Apps/AiSrvAdmin/"
      routes=["aisBrowse","aisSaveProvider","aisPlanned","aisOverview","aisRefreshOverview","aisProvision","aisActivity","aisActivityFilter","aisActivityPage","aisRequestDetail","aisAdminEditor","aisAdminSave","aisResourceEditor","aisResourceSave","aisConsumerEditor","aisConsumerSave","aisConsumption","aisRefreshConsumption","aisPricingEditor","aisPricingSave"]
      exports=["listCatalogue","saveProvider","getOverview","listActivity","getRequestDetail","getProvisionTree","getAdminEditor","saveAdmin","getResourceEditor","saveResource","getConsumerEditor","saveConsumer","getConsumption","getPricingEditor","savePricing"]
  config <- readFile "aisrvadmin.ex"
  actions <- concat <$> mapM (readFile . (elm++) . ("Actions/"++) . (++".elm")) ["Catalogue","Overview","Activity","Provision","Usage"]
  components <- concat <$> mapM (readFile . (elm++) . ("Components/"++) . (++".elm")) ["Ui","Overview","Activity","Provision","Admin","Resource","Consumer","Usage"]
  home <- readFile (elm++"Pages/Home.elm")
  native <- readFile (hs++"ModulesDef.hs")
  ops <- readFile (hs++"Ops.hs")
  dyn <- readFile "Wapp/wapp/DynRoutes.elm"
  let ids=[drop 6 l | l<-lines config,"- id: " `isPrefixOf` l]
  assert "route set" (sort ids==sort ("home":routes) && length ids==length(nub ids))
  forM_ routes $ \r -> do
    assert ("route registration "++r) (contains ("(\""++r++"\",") actions)
    assert ("route invocation "++r) (contains ("\""++r++"\"") (components++home))
    assert ("route definition "++r) (contains ("DynRoutes: "++r) config)
  forM_ exports $ \r -> do
    assert ("Native export "++r) (contains ("(\""++r++"\","++r++")") native)
    assert ("Native invocation "++r) (contains ("action = \""++r++"\"") actions)
    assert ("Native operation "++r) (contains (r++" :: NativeLibFunction") ops)
  assert "usage routing" (contains "++ U.registrations" dyn)
  assert "nested refresh and pricing target" (all (`isInfixOf` components) ["A.id \"ais-consumption-content\"","invokeWithSwap \"#ais-consumption-content\"","invokeWithSwap \"#ais-provision-editor\" \"aisPricingSave\""])
  sql <- readFile (hs++"Usage/Statements.hs")
  types <- readFile (hs++"Usage/Types.hs")
  domain <- readFile (elm++"Domain/Usage.elm")
  forM_ ["period","windowStart","asOf","legacyTimeZone","invocationRequests","structuredRequests","usageRows","inputTokens","cachedTokens","outputTokens","responseMs","structuredMs","assetCount","assetBytes","assetLinks","unpricedRequests","costs","providers","known","total","costCurrency","pricedRequests","estimatedCost","providerName","basis","invRequests","scRequests","providerInput","providerOutput","capabilityId","contextLabel","todayUtc","versions","effectiveDay","mode","currency","inputRate","cachedRate","outputRate","sourceNote"] $ \k -> do
    assert ("SQL field "++k) (("'"++k++"'") `isInfixOf` sql)
    assert ("Native field "++k) (contains (k++" ::") types)
    assert ("Elm field "++k) (("\""++k++"\"") `isInfixOf` domain)
  assert "correct insert/conflict layout" ("insert into ais_admin_token_rate\n    (" `isInfixOf` sql && "on conflict (capability_fk,effective_day) do nothing" `isInfixOf` sql)
  assert "exact token estimate and snapshot matching" (all (`isInfixOf` sql) ["*0.000001","resource_snapshot->>'deploymentId'","resource_snapshot->>'functionId'","resource_snapshot->>'providerId'","select distinct asset_uid,size"])
  putStrLn "PASS: ADM07 static routes, exports, projections and SQL conventions"
