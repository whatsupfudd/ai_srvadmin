-- Run at checkout root. Static integration check, not compiler qualification.
module Main where
import Control.Monad (forM_, unless)
import Data.Char (isSpace)
import Data.List (isInfixOf, isPrefixOf, sort, nub)
import System.Exit (die)

assert :: String -> Bool -> IO ()
assert name ok = unless ok (die ("FAIL: " ++ name))
compact :: String -> String
compact = filter (not . isSpace)
contains :: String -> String -> Bool
contains pattern source = compact pattern `isInfixOf` compact source

main :: IO ()
main = do
  let elm = "Wapp/wapp/AiSrvAdmin/"
      hs = "Native/src/Wapp/Apps/AiSrvAdmin/"
      routes = ["aisBrowse","aisSaveProvider","aisPlanned","aisOverview","aisRefreshOverview","aisProvision","aisActivity","aisActivityFilter","aisActivityPage","aisRequestDetail","aisAdminEditor","aisAdminSave","aisResourceEditor","aisResourceSave"]
      exports = ["listCatalogue","saveProvider","getOverview","getProvisionTree","listActivity","getRequestDetail","getAdminEditor","saveAdmin","getResourceEditor","saveResource"]
  config <- readFile "aisrvadmin.ex"
  actions <- concat <$> mapM (readFile . (elm++) . ("Actions/"++) . (++".elm")) ["Catalogue","Overview","Activity","Provision"]
  components <- concat <$> mapM (readFile . (elm++) . ("Components/"++) . (++".elm")) ["Ui","Overview","Activity","Provision","Admin","Resource"]
  home <- readFile (elm++"Pages/Home.elm")
  dyn <- readFile "Wapp/wapp/DynRoutes.elm"
  native <- readFile (hs++"ModulesDef.hs")
  ops <- readFile (hs++"Ops.hs")
  sql <- readFile (hs++"Activity/Statements.hs")
  tree <- readFile (hs++"Provision/Read.hs")
  types <- readFile (hs++"Activity/Types.hs")
  domain <- readFile (elm++"Domain/Activity.elm")
  js <- readFile "Wapp/resources/js/aisrvadmin-ui.js"
  let ids = [drop 6 l | l <- lines config, "- id: " `isPrefixOf` l]
  assert "public config route set" (sort ids==sort ("home":routes) && length ids==length (nub ids))
  forM_ routes $ \r -> do
    assert ("route registration "++r) (contains ("(\""++r++"\",") actions)
    assert ("route invocation "++r) (contains ("\""++r++"\"") (components++home))
    assert ("definition target "++r) (contains ("DynRoutes: "++r) config)
  forM_ exports $ \r -> do
    assert ("Native export "++r) (contains ("(\""++r++"\","++r++")") native)
    assert ("Native invocation "++r) (contains ("action = \""++r++"\"") actions)
    assert ("Native implementation "++r) (contains (r++" :: NativeLibFunction") ops)
  assert "router includes every action module" (contains "C.registrations ++ O.registrations ++ A.registrations ++ P.registrations" dyn)
  forM_ ["ais-workspace","ais-overview-content","ais-activity-content","ais-activity-detail","ais-provision-editor"] $ \r -> do
    assert ("DOM region "++r) (contains ("A.id \""++r++"\"") components)
    assert ("DOM target "++r) (contains ("invokeWithSwap \"#"++r++"\"") components)
  forM_ ["entryKey","requestId","ledgerKind","submitted","outcomeName","providerName","attribution","consumerName","modelName","operationName","observedAt","requestPreview","snapshotPreview","elapsedMs","eventCount","responseCount","assetLinkCount","inputTokens","outputTokens","cachedInputTokens","hasMore","previewText","originalChars","omitted","truncated"] $ \k -> do
    assert ("SQL field "++k) (("'"++k++"'") `isInfixOf` sql)
    assert ("Haskell field "++k) (contains (k++" ::") types)
    assert ("Elm decoder "++k) (("\""++k++"\"") `isInfixOf` domain)
  assert "separate ledger identities" (all (`isInfixOf` sql) ["'i:'||","'s:'||","union all","limit 21","limit 20","terminal.kind=5","terminal.kind=4","exists(select 1 from cresponse"])
  assert "tree follows relational parent links" (all (`isInfixOf` tree) ["'pa:'||a.service_fk","'pd:'||d.aiservice_fk","'d:'||c.deployment_fk","'u:'||g.account_fk","ais_resource_description"])
  assert "no credential secret selected in new read statements" (not (".secret" `isInfixOf` (sql++tree)))
  assert "navigation consolidated" (contains "Ui.provisionButton \"Provisioning\"" home && not ("C.catalogues" `isInfixOf` home))
  assert "no new browser transport" (not ("fetch(" `isInfixOf` js || "new WebSocket" `isInfixOf` js))
  adminSql <- readFile (hs++"Admin/Statements.hs")
  adminTypes <- readFile (hs++"Admin/Types.hs")
  adminDomain <- readFile (elm++"Domain/Admin.elm")
  adminWrite <- readFile (hs++"Admin/Write.hs")
  css <- readFile "Wapp/resources/css/aisrvadmin.css"
  forM_ ["editorKind","entityId","providerId","providerName","providerStatus","entityName","entityStatus","authMethod","endpoint","pricingRule","privilegeRule","categories","credentials","credentialLabel","credentialStatus","credentialCreated","credentialNonEmpty"] $ \k -> do
    assert ("Admin SQL field "++k) (("'"++k++"'") `isInfixOf` adminSql)
    assert ("Admin Haskell field "++k) (contains (k++" ::") adminTypes)
    assert ("Admin Elm field "++k) (("\""++k++"\"") `isInfixOf` adminDomain)
  assert "transaction and rollback support" (all (`isInfixOf` adminWrite) ["TS.transaction TS.ReadCommitted TS.Write","lock table servaccount","lock table servauth","Tx.condemn"])
  assert "write-only credential form" (contains "A.type_ \"password\",A.name \"secret\"" components && not (contains "A.name \"secret\",A.value" components))
  assert "no credential value in editor projection" (not ("'secret'," `isInfixOf` adminSql) && "btrim(k.secret)<>''" `isInfixOf` adminSql)
  assert "tree summary beats shared summary selector" (contains ".ais-app .ais-tree-summary{display:grid" css)
  resourceSql <- readFile (hs++"Resource/Statements.hs")
  resourceTypes <- readFile (hs++"Resource/Types.hs")
  resourceDomain <- readFile (elm++"Domain/Resource.elm")
  resourceWrite <- readFile (hs++"Resource/Write.hs")
  forM_ ["editorKind","entityId","parentId","contextLabel","entityStatus","developer","modelName","revision","wireModel","protocol","region","capability","constraints","selectedLabel","choices","choiceId","choiceLabel","choiceStatus","relatedDeployments","relatedCapabilities","relatedGrants","eligibleGrants"] $ \k -> do
    assert ("Resource SQL field "++k) (("'"++k++"'") `isInfixOf` resourceSql)
    assert ("Resource Haskell field "++k) (contains (k++" ::") resourceTypes)
    assert ("Resource Elm field "++k) (("\""++k++"\"") `isInfixOf` resourceDomain)
  assert "bigint identities" (contains "parseId :: Text -> Parser Int64" resourceTypes)
  assert "same-provider function" (contains "f.aiservice_fk=d.aiservice_fk" resourceSql)
  assert "no implicit upsert" (length (filter (isInfixOf "do nothing returning") (lines resourceSql))==3)
  assert "single DML session" (contains "P.use pool session" resourceWrite)
  putStrLn "PASS: static AIS-ADM-05 routes, exports, projections and identity contracts"
