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
      routes=["aisBrowse","aisSaveProvider","aisPlanned","aisOverview","aisRefreshOverview","aisProvision","aisActivity","aisActivityFilter","aisActivityPage","aisRequestDetail","aisAdminEditor","aisAdminSave","aisResourceEditor","aisResourceSave","aisConsumerEditor","aisConsumerSave","aisConsumption","aisRefreshConsumption","aisPricingEditor","aisPricingSave","aisFinance","aisRefreshFinance","aisCostBasis","aisCostLookup","aisBudgetSave","aisSimulateCost","aisAssets","aisAssetFilter","aisAssetPage","aisAssetDetail","aisAssetSave","aisAssetAccess"]
      exports=["listCatalogue","saveProvider","getOverview","listActivity","getRequestDetail","getProvisionTree","getAdminEditor","saveAdmin","getResourceEditor","saveResource","getConsumerEditor","saveConsumer","getConsumption","getPricingEditor","savePricing","getFinance","getCostBasis","saveBudget","simulateCost","listAssets","getAssetDetail","saveAsset","getAssetAccess"]
  config <- readFile "aisrvadmin.ex"
  actions <- concat <$> mapM (readFile . (elm++) . ("Actions/"++) . (++".elm")) ["Catalogue","Overview","Activity","Provision","Usage","Finance","Asset"]
  components <- concat <$> mapM (readFile . (elm++) . ("Components/"++) . (++".elm")) ["Ui","Overview","Activity","Provision","Admin","Resource","Consumer","Usage","Finance","Asset"]
  home <- readFile (elm++"Pages/Home.elm")
  native <- readFile (hs++"ModulesDef.hs")
  ops <- readFile (hs++"Ops.hs")
  dyn <- readFile "Wapp/wapp/DynRoutes.elm"
  let ids=[drop 6 l | l<-lines config,"- id: " `isPrefixOf` l]
  assert "route set" (sort ids==sort ("home":routes) && length ids==length(nub ids))
  forM_ routes $ \r -> do
    assert ("route registration "++r) (contains ("(\""++r++"\",") actions)
    assert ("route invocation "++r) (r=="aisPlanned" || contains ("\""++r++"\"") (components++home))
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
  finance <- readFile (hs++"Finance/Statements.hs")
  ft <- readFile (hs++"Finance/Types.hs")
  fd <- readFile (elm++"Domain/Finance.elm")
  migration <- readFile "Support/008_ais_admin_finance.sql"
  assert "finance routing" (contains "++ U.registrations ++ F.registrations" dyn)
  forM_ ["ais-finance-content","ais-finance-basis","ais-finance-budget-feedback","ais-finance-simulation"] $ \r -> do
    assert ("region "++r) (contains ("A.id \""++r++"\"") components)
    assert ("target "++r) (contains ("invokeWithSwap \"#"++r++"\"") components)
  forM_ ["period","dimension","budgetMonth","windowStart","asOf","legacyTimeZone","invocations","structured","unpriced","costs","allocations","trend","budgets","consumers","samples","leaders","sharePercent","currency","priced","amount","groupId","label","basis","inputKnown","inputTotal","outputKnown","outputTotal","elapsedKnown","elapsedMeanMs","bucketStart","budgetId","scopeId","scopeLabel","ceiling","warningPercent","status","note","used","usedPercent","budgetState","sameCurrency","otherCurrency","id","name","entryKey","requestId","consumer","provider","providerBasis","model","deployment","capability","submitted","input","cached","output","rateDay","rateMode","inputRate","cachedRate","outputRate","source","reason"] $ \k -> do
    assert ("Finance SQL field "++k) (("'"++k++"'") `isInfixOf` finance)
    assert ("Finance Native field "++k) (contains (k++" ::") ft)
    assert ("Finance Elm field "++k) (("\""++k++"\"") `isInfixOf` fd)
  assert "budget insert/conflict spacing" ("insert into ais_admin_monthly_budget\n    (" `isInfixOf` finance && "on conflict (month_start,scope_key,currency) do update" `isInfixOf` finance)
  assert "cost observation formula and historical identities" (all (`isInfixOf` migration) ["*0.000001","resource_snapshot->>'deploymentId'","resource_snapshot->>'functionId'","resource_snapshot->>'providerId'","CREATE VIEW ais_admin_cost_observation"])
  assetSql <- readFile (hs++"Asset/Statements.hs")
  assetTypes <- readFile (hs++"Asset/Types.hs")
  assetDomain <- readFile (elm++"Domain/Asset.elm")
  assetStorage <- readFile (hs++"Asset/Storage.hs")
  activitySql <- readFile (hs++"Activity/Statements.hs")
  activityTypes <- readFile (hs++"Activity/Types.hs")
  activityDomain <- readFile (elm++"Domain/Activity.elm")
  assert "asset routing" (contains "++ F.registrations ++ AS.registrations" dyn)
  forM_ ["ais-assets-content","ais-asset-detail","ais-asset-access"] $ \r -> do
    assert ("asset region "++r) (contains ("A.id \""++r++"\"") components)
    assert ("asset target "++r) (contains ("invokeWithSwap \"#"++r++"\"") components)
  forM_ ["query","observedAt","timeZone","rows","recordCount","distinctKeys","knownSizeRows","metadataBytes","unlinkedRows","nextBefore","assetUid","assetId","createdAt","assetStatus","assetName","mediaType","sizeBytes","assetVersion","linkCount","activeLinks","eidRows","asset","description","notes","editableMetadata","lineage","nextLink","observedDetailAt","detailTimeZone","linkUid","linkStatus","linkedAt","responseId","requestUid","requestId","consumerName","providerLabel"] $ \k -> do
    assert ("asset SQL field "++k) (("'"++k++"'") `isInfixOf` assetSql)
    assert ("asset Native field "++k) (contains (k++" ::") assetTypes)
    assert ("asset Elm field "++k) (("\""++k++"\"") `isInfixOf` assetDomain)
  forM_ ["committedAsset","committedMessage","accessAsset","storageState","accessMessage","objectBytes","previewKind","previewUrl","downloadUrl"] $ \k -> do
    assert ("asset Native response "++k) (contains (k++" ::") assetTypes)
    assert ("asset Elm response "++k) (("\""++k++"\"") `isInfixOf` assetDomain)
  assert "exact Activity linkage" (all (`isInfixOf` activitySql) ["'assetUid',a.uid::text","r.entry_key=b.q->>'search'"] && contains "assetUid :: Text" activityTypes && contains "str \"assetUid\"" activityDomain)
  assert "bounded rows and scoped links" (all (`isInfixOf` assetSql) ["limit 21","limit 20","limit 51","limit 50","where asset_fk=$1::int4 and uid=$2::int4"])
  assert "no physical mutation" (not (any (`isInfixOf` assetSql) ["delete from","truncate ","set version=","set size="]))
  deps <- readFile "Native/package.yaml"
  stack <- readFile "Native/stack.yaml"
  assert "AssetSrv HTTP metadata only" (all (`isInfixOf` assetStorage) ["AISADM_ASSETSRV_BASE_URL","H.withResponse","H.redirectCount=0","bounded 8192","validateObservation","/aisadm/asset/","eidRows a /= \"1\""] && not (any (`isInfixOf` assetStorage) ["Network.Minio","AISADM_S3_","presignedGetObjectUrl","statObject"]))
  assert "no direct storage dependency" (not ("- minio-hs" `isInfixOf` deps) && not ("Minio/minio-hs" `isInfixOf` stack))
  putStrLn "PASS: ADM09 cumulative static routes, exports, fields and lifecycle conventions"
