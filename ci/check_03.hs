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
      routes = ["aisBrowse","aisSaveProvider","aisPlanned","aisOverview","aisRefreshOverview","aisProvision","aisActivity","aisActivityFilter","aisActivityPage","aisRequestDetail"]
      exports = ["listCatalogue","saveProvider","getOverview","getProvisionTree","listActivity","getRequestDetail"]
  config <- readFile "aisrvadmin.ex"
  actions <- concat <$> mapM (readFile . (elm++) . ("Actions/"++) . (++".elm")) ["Catalogue","Overview","Activity","Provision"]
  components <- concat <$> mapM (readFile . (elm++) . ("Components/"++) . (++".elm")) ["Ui","Overview","Activity","Provision"]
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
  forM_ ["ais-workspace","ais-overview-content","ais-activity-content","ais-activity-detail"] $ \r -> do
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
  putStrLn "PASS: static AIS-ADM-03 route, export, projection, navigation and browser-boundary checks"
