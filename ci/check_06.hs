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
      routes = ["aisBrowse","aisSaveProvider","aisPlanned","aisOverview","aisRefreshOverview","aisProvision","aisActivity","aisActivityFilter","aisActivityPage","aisRequestDetail","aisAdminEditor","aisAdminSave","aisResourceEditor","aisResourceSave","aisConsumerEditor","aisConsumerSave"]
      exports = ["listCatalogue","saveProvider","getOverview","getProvisionTree","listActivity","getRequestDetail","getAdminEditor","saveAdmin","getResourceEditor","saveResource","getConsumerEditor","saveConsumer"]
  config <- readFile "aisrvadmin.ex"
  actions <- concat <$> mapM (readFile . (elm++) . ("Actions/"++) . (++".elm")) ["Catalogue","Overview","Activity","Provision"]
  components <- concat <$> mapM (readFile . (elm++) . ("Components/"++) . (++".elm")) ["Ui","Overview","Activity","Provision","Admin","Resource","Consumer"]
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
  assert "no implicit upsert" (length (filter (isInfixOf "on conflict (") (lines resourceSql))==3)
  assert "single DML session" (contains "P.use pool session" resourceWrite)
  consumerSql <- readFile (hs++"Consumer/Statements.hs")
  consumerTypes <- readFile (hs++"Consumer/Types.hs")
  consumerDomain <- readFile (elm++"Domain/Consumer.elm")
  consumerWrite <- readFile (hs++"Consumer/Write.hs")
  forM_ ["editorKind","entityId","consumerId","consumerName","entityStatus","consumerStatus","resourceLabel","outputLimit","eligible","authRecords","authId","authMethod","authStatus","authCreated","choices","choiceId","choiceLabel","choiceReady","configuredGrants","eligibleGrants","uncancelledSessions","committedKind","committedId","committedMessage","oneTimeToken"] $ \k -> do
    assert ("Consumer SQL field "++k) (("'"++k++"'") `isInfixOf` consumerSql)
    assert ("Consumer Haskell field "++k) (contains (k++" ::") consumerTypes)
    assert ("Consumer Elm field "++k) (("\""++k++"\"") `isInfixOf` consumerDomain)
  forM_ ["createConsumer","setConsumerStatus","issueToken","rotateToken","revokeTokens","cancelSessions","createGrant","updateGrant"] $ \op -> do
    assert ("consumer command parser "++op) (contains ("\""++op++"\"") consumerTypes)
    assert ("consumer form command "++op) (contains ("\""++op++"\"") components && contains ("\""++op++"\"") consumerDomain)
  assert "corrected SQL insert/conflict formatting" (all (`isInfixOf` consumerSql) ["insert into account (name,status)","insert into authentication (account_fk,method,secret,status)","insert into ccancel (connection_fk,reason)","insert into resourcegrant (account_fk,capability_fk,aiservice_fk,provider_account_fk,status,max_output_tokens)","on conflict (name) do nothing","on conflict (account_fk,capability_fk,provider_account_fk) do nothing"])
  assert "verifier compatible with server" (contains "encode(sha256(convert_to(t.value,'UTF8')),'hex')" consumerSql && contains "2,encode(" consumerSql)
  assert "no verifier field in projection" (not ("'secret'," `isInfixOf` consumerSql) && not ("'token'," `isInfixOf` consumerSql))
  assert "consumer transaction and rollback" (all (`isInfixOf` consumerWrite) ["TS.transaction TS.ReadCommitted TS.Write","lock table account","lock table authentication","lock table cconnection","lock table ccancel","Tx.condemn"])
  assert "grant pair provider match and authoritative eligibility" (contains "join servaccount pa on pa.service_fk=p.uid" consumerSql && contains "ais_resource_description" consumerSql)
  putStrLn "PASS: static AIS-ADM-06 routes, exports, projections, SQL spacing and identity contracts"
