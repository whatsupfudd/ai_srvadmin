{-# LANGUAGE OverloadedStrings #-}
module Main where
import qualified Data.Aeson as A
import Wapp.Apps.AiSrvAdmin.Types
import qualified Wapp.Apps.AiSrvAdmin.Overview.Types as O

import qualified Wapp.Apps.AiSrvAdmin.Activity.Types as AT
import qualified Wapp.Apps.AiSrvAdmin.Provision.Types as PT
import qualified Wapp.Apps.AiSrvAdmin.Admin.Types as AD

import qualified Wapp.Apps.AiSrvAdmin.Resource.Types as RS
import qualified Wapp.Apps.AiSrvAdmin.Consumer.Types as CS

import qualified Wapp.Apps.AiSrvAdmin.Usage.Types as U
import qualified Wapp.Apps.AiSrvAdmin.Finance.Types as F

import qualified Wapp.Apps.AiSrvAdmin.Asset.Types as AS
import qualified Wapp.Apps.AiSrvAdmin.Asset.Storage as ASH

check :: String -> Bool -> IO ()
check label ok = if ok then putStrLn ("PASS: " ++ label) else fail label

main :: IO ()
main = do
  check "catalogue enum" (all (\c -> parseCatalogue (key c) == Just c) [minBound..maxBound])
  check "unknown catalogue" (parseCatalogue "arbitrary-sql" == Nothing)
  let p = ProviderInput Nothing "  lab-provider  " "Description" 2
  check "trim provider name" (case validateProvider p of Right x -> name x == "lab-provider"; _ -> False)
  check "blank provider name" (case validateProvider (p { name = " " }) of Left _ -> True; _ -> False)
  check "invalid status" (case validateProvider (p { status = 9 }) of Left _ -> True; _ -> False)
  check "invalid UUID input" (case A.eitherDecode "{\"id\":\"bad\",\"name\":\"lab\",\"description\":\"\",\"status\":2}" :: Either String ProviderInput of Left _ -> True; _ -> False)

  check "overview period round-trip" (all (\p -> O.parsePeriod (O.periodKey p) == Just p) [minBound..maxBound])
  check "overview duration mapping" (map O.periodHours [O.LastHour,O.LastDay,O.LastWeek,O.LastMonth] == [1,24,168,720])
  check "overview invalid period" (case A.eitherDecode "{\"period\":\"2h\"}" :: Either String O.OverviewRequest of Left _ -> True; _ -> False)
  check "overview valid period" (case A.eitherDecode "{\"period\":\"24h\"}" :: Either String O.OverviewRequest of Right (O.OverviewRequest O.LastDay) -> True; _ -> False)
  let inv = O.InvocationSummary "9007199254740993" "0" "0" "0" "9007199254740993" Nothing
  check "overview count precision and undefined percentage" (A.eitherDecode (A.encode inv) == Right inv)

  let overview = O.Overview "1h" "2026-12-07T12:00:00.000000Z" "2026-12-07T13:00:00.000000Z" "UTC"
        (O.InvocationSummary "2" "1" "0" "0" "1" (Just "100.0"))
        (O.StructuredSummary "1" "0" "0" "0" "1" "0" Nothing)
        (O.Inventory "1" "1" "1" "1" "2" "1" "1" "1")
        (O.Outstanding "2" "0" "1")
        [O.Bucket "2026-12-07T12:00:00.000000Z" "2026-12-07T12:05:00.000000Z" "2" "1"]
        [O.ProviderActivity "Fixture provider" "snapshot" "2" "1"]
  check "overview typed projection round-trip" (A.eitherDecode (A.encode overview) == Right overview)

  let activityDefault = AT.ActivityQuery "24h" "all" "all" "" "" ""
  check "activity default query" (A.eitherDecode "{}" == Right activityDefault)
  check "activity invalid period" (case A.eitherDecode "{\"period\":\"5h\"}" :: Either String AT.ActivityQuery of Left _ -> True; _ -> False)
  check "activity invalid ledger" (case A.eitherDecode "{\"ledger\":\"other\"}" :: Either String AT.ActivityQuery of Left _ -> True; _ -> False)
  check "activity invalid outcome" (case A.eitherDecode "{\"outcome\":\"other\"}" :: Either String AT.ActivityQuery of Left _ -> True; _ -> False)
  check "activity trim search" (A.eitherDecode "{\"search\":\"  provider  \"}" == Right (AT.ActivityQuery "24h" "all" "all" "provider" "" ""))
  check "activity malformed cursor" (case A.eitherDecode "{\"cursorTime\":\"bad\",\"cursorKey\":\"i:1\"}" :: Either String AT.ActivityQuery of Left _ -> True; _ -> False)
  check "activity partial cursor" (case A.eitherDecode "{\"cursorKey\":\"i:1\"}" :: Either String AT.ActivityQuery of Left _ -> True; _ -> False)
  let paged = AT.ActivityQuery "all" "invocation" "response" "lab" "2026-12-07T12:00:00.000000Z" "i:4"
  check "activity cursor round trip" (A.eitherDecode (A.encode paged) == Right paged)
  check "activity scoped identities" (AT.normalKey "i:2147483647" == Just "i:2147483647" && AT.normalKey "i:2147483648" == Nothing && AT.normalKey "i:0" == Nothing && AT.normalKey "s:not-a-uuid" == Nothing)
  check "activity UUID normalisation" (AT.normalKey "s:AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA" == Just "s:aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")
  let e = AT.Entry "i:4" "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" "invocation" "2026-12-07T12:00:00Z" "response" "Lab" "snapshot" "Consumer" "Model" "message"
      page = AT.ActivityPage paged "2026-12-07T13:00:00Z" "UTC" [e] False
      none = AT.Preview Nothing Nothing False False
      binary = AT.Preview Nothing (Just "123456") True False
      usage = AT.Usage (Just "9007199254740993") Nothing (Just "0") Nothing
      detail = AT.Detail e "2026-12-07T13:00:00Z" "UTC" none none Nothing (Just "2000") Nothing Nothing Nothing none [] "0" [AT.Response "r" "2026-12-07T12:00:02Z" 3 binary] "1" [AT.AssetLink "17" "a" Nothing Nothing "9007199254740993" 1 1 "r"] "1" (Just usage)
  check "activity typed page round trip" (A.eitherDecode (A.encode page) == Right page)
  check "activity typed detail precision and nulls" (A.eitherDecode (A.encode detail) == Right detail)
  let tree = PT.Tree [PT.Node "providers" "" "group" "Providers" "" Nothing "",PT.Node "p:1" "providers" "provider" "Lab" "Example" (Just 1) "uuid"]
  check "provision tree round trip" (A.eitherDecode (A.encode tree) == Right tree)

  check "admin editor target" (A.eitherDecode "{\"kind\":\"newAccount\",\"id\":\"1\"}" == Right (AD.EditorTarget "newAccount" 1))
  check "admin invalid resource identity" (case A.eitherDecode "{\"kind\":\"account\",\"id\":\"2147483648\"}" :: Either String AD.EditorTarget of Left _ -> True; _ -> False)
  check "admin account registration" (case A.eitherDecode "{\"operation\":\"saveAccount\",\"providerId\":\"1\",\"entityId\":\"\",\"name\":\"  Lab account  \",\"status\":2}" of Right (AD.SaveAccount 1 0 "Lab account" 2) -> True; _ -> False)
  check "admin invalid status" (case A.eitherDecode "{\"operation\":\"saveAccount\",\"providerId\":\"1\",\"entityId\":\"\",\"name\":\"Lab\",\"status\":7}" :: Either String AD.Command of Left _ -> True; _ -> False)
  check "admin function categories" (case A.eitherDecode "{\"operation\":\"saveFunction\",\"providerId\":\"1\",\"entityId\":\"\",\"name\":\"message\",\"status\":2,\"endpoint\":\"https://example.invalid\",\"pricingRule\":\"provider-metered\",\"privilegeRule\":\"explicit-resource-grant\",\"categories\":\"[\\\"text-generation\\\"]\"}" of Right (AD.SaveFunction 1 0 "message" 2 _ _ _ "[\"text-generation\"]") -> True; _ -> False)
  check "admin invalid category object" (case A.eitherDecode "{\"operation\":\"saveFunction\",\"providerId\":\"1\",\"entityId\":\"\",\"name\":\"message\",\"status\":2,\"endpoint\":\"https://example.invalid\",\"pricingRule\":\"x\",\"privilegeRule\":\"y\",\"categories\":\"{}\"}" :: Either String AD.Command of Left _ -> True; _ -> False)
  check "admin blank secret rejected" (case A.eitherDecode "{\"operation\":\"installCredential\",\"providerId\":\"1\",\"entityId\":\"2\",\"credentialLabel\":\"lab\",\"secret\":\"  \"}" :: Either String AD.Command of Left _ -> True; _ -> False)
  check "admin exact secret preserved" (case A.eitherDecode "{\"operation\":\"rotateCredential\",\"providerId\":\"1\",\"entityId\":\"2\",\"credentialLabel\":\"lab\",\"secret\":\" fixture-only \"}" of Right (AD.ChangeCredential 1 2 "rotateCredential" "lab" " fixture-only ") -> True; _ -> False)
  check "admin disable does not require secret" (case A.eitherDecode "{\"operation\":\"disableCredentials\",\"providerId\":\"1\",\"entityId\":\"2\"}" of Right (AD.ChangeCredential 1 2 "disableCredentials" "" "") -> True; _ -> False)
  let editor = AD.Editor "account" "2" "1" "Lab" 1 "Test" 2 1 "" "" "" "[]" [AD.CredentialMeta "old key" 2 "2026-12-08 10:00:00" True]
  check "admin editor metadata round trip" (A.eitherDecode (A.encode editor) == Right editor)

  check "resource new model target" (A.eitherDecode "{\"kind\":\"newModel\",\"id\":\"0\"}" == Right (RS.Target "newModel" 0))
  check "resource bigint identity" (A.eitherDecode "{\"kind\":\"deployment\",\"id\":\"9007199254740993\"}" == Right (RS.Target "deployment" 9007199254740993))
  check "resource overflow identity" (case A.eitherDecode "{\"kind\":\"capability\",\"id\":\"9223372036854775808\"}" :: Either String RS.Target of Left _ -> True; _ -> False)
  check "resource invalid zero identity" (case A.eitherDecode "{\"kind\":\"model\",\"id\":\"0\"}" :: Either String RS.Target of Left _ -> True; _ -> False)
  check "resource model create" (A.eitherDecode "{\"operation\":\"createModel\",\"developer\":\" Lab \",\"modelName\":\"Model\",\"revision\":\"r1\",\"status\":2}" == Right (RS.CreateModel "Lab" "Model" "r1" 2))
  check "resource empty region" (A.eitherDecode "{\"operation\":\"createDeployment\",\"parentId\":\"1\",\"choiceId\":\"9007199254740993\",\"wireModel\":\"lab-r1\",\"protocol\":\"lab.fixture\",\"region\":\"\",\"status\":2}" == Right (RS.CreateDeployment 1 9007199254740993 "lab-r1" "lab.fixture" "" 2))
  check "resource invalid status" (case A.eitherDecode "{\"operation\":\"setModelStatus\",\"entityId\":\"1\",\"status\":0}" :: Either String RS.Command of Left _ -> True; _ -> False)
  check "resource constraints object" (A.eitherDecode "{\"operation\":\"updateCapability\",\"parentId\":\"2\",\"entityId\":\"3\",\"constraints\":\"{\\\"limit\\\":100}\",\"status\":1}" == Right (RS.UpdateCapability 2 3 "{\"limit\":100}" 1))
  check "resource constraint array rejected" (case A.eitherDecode "{\"operation\":\"updateCapability\",\"parentId\":\"2\",\"entityId\":\"3\",\"constraints\":\"[]\",\"status\":1}" :: Either String RS.Command of Left _ -> True; _ -> False)
  let re = RS.Editor "newDeployment" "" "1" "Lab" 2 "" "" "" "" "" "" "" "{}" "" [RS.Choice "9007199254740993" "Lab / model / r1" 1] "0" "0" "0" "0"
  check "resource typed editor round trip" (A.eitherDecode (A.encode re) == Right re)

  check "consumer new target" (A.eitherDecode "{\"kind\":\"newConsumer\",\"id\":\"0\"}" == Right (CS.Target "newConsumer" 0))
  check "consumer grant bigint target" (A.eitherDecode "{\"kind\":\"grant\",\"id\":\"9007199254740993\"}" == Right (CS.Target "grant" 9007199254740993))
  check "consumer int4 overflow" (case A.eitherDecode "{\"kind\":\"consumer\",\"id\":\"2147483648\"}" :: Either String CS.Target of Left _ -> True; _ -> False)
  check "consumer trimmed registration" (A.eitherDecode "{\"operation\":\"createConsumer\",\"name\":\" Lab \",\"status\":2}" == Right (CS.CreateConsumer "Lab" 2))
  check "consumer token rotation" (A.eitherDecode "{\"operation\":\"rotateToken\",\"consumerId\":\"4\"}" == Right (CS.ChangeToken 4 "rotateToken"))
  check "grant pair bigint and null ceiling" (A.eitherDecode "{\"operation\":\"createGrant\",\"consumerId\":\"4\",\"choiceId\":\"9007199254740993:2\",\"status\":2,\"outputLimit\":\"\"}" == Right (CS.CreateGrant 4 9007199254740993 2 2 Nothing))
  check "grant explicit ceiling" (A.eitherDecode "{\"operation\":\"updateGrant\",\"consumerId\":\"4\",\"entityId\":\"9007199254740993\",\"status\":1,\"outputLimit\":\"2048\"}" == Right (CS.UpdateGrant 4 9007199254740993 1 (Just 2048)))
  check "grant zero ceiling rejected" (case A.eitherDecode "{\"operation\":\"updateGrant\",\"consumerId\":\"4\",\"entityId\":\"1\",\"status\":1,\"outputLimit\":\"0\"}" :: Either String CS.Command of Left _ -> True; _ -> False)
  check "grant bad pair rejected" (case A.eitherDecode "{\"operation\":\"createGrant\",\"consumerId\":\"4\",\"choiceId\":\"1:2:3\",\"status\":1,\"outputLimit\":\"\"}" :: Either String CS.Command of Left _ -> True; _ -> False)
  check "grant overflow ceiling rejected" (case A.eitherDecode "{\"operation\":\"updateGrant\",\"consumerId\":\"4\",\"entityId\":\"1\",\"status\":1,\"outputLimit\":\"2147483648\"}" :: Either String CS.Command of Left _ -> True; _ -> False)
  let ce = CS.Editor "newGrant" "" "4" "Lab" 2 1 "" "" False [] [CS.GrantChoice "9007199254740993:2" "Lab / Model / Account" True] "0" "0" "0"
  check "consumer typed editor round trip" (A.eitherDecode (A.encode ce) == Right ce)
  check "consumer ordinary commit has null token" (case A.eitherDecode (A.encode (CS.Commit "consumer" "4" "Saved" Nothing)) of Right c -> CS.oneTimeToken c == Nothing; Left _ -> False)

  check "usage period parsing" (A.eitherDecode "{\"period\":\"24h\"}" == Right (U.Request "24h"))
  check "usage period invalid" (case A.eitherDecode "{\"period\":\"2h\"}" :: Either String U.Request of Left _ -> True; _ -> False)
  check "pricing target bigint" (A.eitherDecode "{\"id\":\"9007199254740993\"}" == Right (U.PricingTarget 9007199254740993))
  let price d a = A.object ["id" A..= ("9007199254740993"::String),"effectiveDay" A..= (d::String),"mode" A..= ("token"::String),"currency" A..= ("USD"::String),"inputRate" A..= (a::String),"cachedRate" A..= ("0.000000001"::String),"outputRate" A..= ("4"::String),"sourceNote" A..= ("Fixture"::String)]
  check "price exact decimal" (A.fromJSON (price "2026-12-08" "2.000000001") == A.Success (U.PriceCommand 9007199254740993 "2026-12-08" "token" "USD" "2.000000001" "0.000000001" "4" "Fixture"))
  check "price rejects invalid decimals and days" (all (\v -> case A.fromJSON v :: A.Result U.PriceCommand of A.Error _ -> True; _ -> False) [price "2026-02-30" "2",price "2026-12-08" "1e3",price "2026-12-08" "-2",price "2026-12-08" "1.0000000001"])
  check "unknown token sum roundtrip" (A.eitherDecode (A.encode (U.Metric "0" Nothing)) == Right (U.Metric "0" Nothing))
  check "large exact token sum roundtrip" (A.eitherDecode (A.encode (U.Metric "1" (Just "9007199254740993"))) == Right (U.Metric "1" (Just "9007199254740993")))

  check "finance request valid" (A.eitherDecode "{\"period\":\"7d\",\"dimension\":\"model\",\"budgetMonth\":\"2026-12-01\"}" == Right (F.Request (U.Request "7d") "model" "2026-12-01"))
  check "finance invalid month" (case A.eitherDecode "{\"period\":\"24h\",\"dimension\":\"consumer\",\"budgetMonth\":\"2026-12-02\"}" :: Either String F.Request of Left _ -> True; _ -> False)
  check "finance invalid grouping" (case A.eitherDecode "{\"period\":\"24h\",\"dimension\":\"arbitrary\",\"budgetMonth\":\"\"}" :: Either String F.Request of Left _ -> True; _ -> False)
  check "basis key valid" (A.eitherDecode "{\"entryKey\":\"i:42\"}" == Right (F.BasisTarget "i:42"))
  check "basis structured refused" (case A.eitherDecode "{\"entryKey\":\"s:42\"}" :: Either String F.BasisTarget of Left _ -> True; _ -> False)
  check "budget positive exact amount" (A.eitherDecode "{\"month\":\"2026-12-01\",\"scopeId\":\"0\",\"currency\":\"USD\",\"amount\":\"0.000000001\",\"warningPercent\":80,\"status\":1,\"note\":\"fixture\"}" == Right (F.BudgetCommand "2026-12-01" 0 "USD" "0.000000001" 80 1 "fixture"))
  check "budget zero rejected" (case A.eitherDecode "{\"month\":\"2026-12-01\",\"scopeId\":\"1\",\"currency\":\"USD\",\"amount\":\"0\",\"warningPercent\":80,\"status\":1,\"note\":\"fixture\"}" :: Either String F.BudgetCommand of Left _ -> True; _ -> False)
  check "fixed-point exact comparison" (F.simulate (F.Scenario "USD" 1000 200 500 (F.Rates 2000000000 500000000 4000000000) (F.Rates 1000000000 250000000 2000000000)) == F.Simulation "USD" "0.003700000000000" "0.001850000000000" "-0.001850000000000")
  check "fixed-point large token count" (F.simulate (F.Scenario "EUR" 9007199254740993 0 0 (F.Rates 1000000000 1000000000 0) (F.Rates 0 0 0)) == F.Simulation "EUR" "9007199254.740993000000000" "0.000000000000000" "-9007199254.740993000000000")
  check "simulation invalid cached subset" (case A.eitherDecode "{\"currency\":\"USD\",\"input\":\"1\",\"cached\":\"2\",\"output\":\"0\",\"baseInput\":\"1\",\"baseCached\":\"1\",\"baseOutput\":\"1\",\"altInput\":\"1\",\"altCached\":\"1\",\"altOutput\":\"1\"}" :: Either String F.Scenario of Left _ -> True; _ -> False)
  let b08 = F.Budget "1" "0" "All consumers" "USD" "1.000000000" 80 1 "Fixture" Nothing Nothing "no_data" "0" "0" "0" "0" "0"
  check "unknown budget amount roundtrip" (A.eitherDecode (A.encode b08) == Right b08)
  let fin08 = F.Finance "24h" "consumer" "2026-12-01" "2026-12-07T12:00:00Z" "2026-12-08T12:00:00Z" "UTC"
        "1" "1" "0" [F.Cost "USD" "1" "0.0037"]
        [F.Allocation "1" "Fixture" "account_identity" "1" "1" "0" "1" (Just "1000") "1" (Just "500") "1" (Just "2000") [F.Cost "USD" "1" "0.0037"]]
        [F.Trend "2026-12-08T10:00:00Z" "1" "1" "0" [F.Cost "USD" "1" "0.0037"]]
        [b08] [F.Consumer "1" "Fixture" 1] [F.Sample "i:1" "fixture-uuid" "Fixture" "USD" "0.0037"]
        [F.Leader "1" "Fixture" "account_identity" "USD" "1" "0.0037" (Just "100.00")]
  check "finance typed projection roundtrip" (A.eitherDecode (A.encode fin08) == Right fin08)
  let basis08 = F.Basis "i:1" "fixture-uuid" "Fixture" "Fixture provider" "snapshot" "Model" "Deployment" "generate"
        "2026-12-08T10:00:00Z" "2026-12-08T12:00:00Z" (Just "1000") Nothing (Just "500")
        (Just "2026-12-01") (Just "token") (Just "USD") (Just "2") (Just "0.5") (Just "4") (Just "Fixture tariff") Nothing "missing_cache"
  check "basis projection preserves missing measurement and amount" (A.eitherDecode (A.encode basis08) == Right basis08)

  check "asset filters round trip" (A.eitherDecode (A.encode (AS.Query "all" "image" "unlinked" "id:12" 0)) == Right (AS.Query "all" "image" "unlinked" "id:12" 0))
  check "asset int4 overflow rejected" (case A.eitherDecode "{\"assetUid\":\"2147483648\",\"beforeLink\":\"0\"}" :: Either String AS.DetailTarget of Left _ -> True; _ -> False)
  check "asset malformed cursor rejected" (case A.eitherDecode "{\"assetUid\":\"1\",\"beforeLink\":\"01\"}" :: Either String AS.DetailTarget of Left _ -> True; _ -> False)
  check "asset metadata null clearing contract" (A.eitherDecode "{\"operation\":\"saveMetadata\",\"assetUid\":\"1\",\"name\":\"\",\"description\":\"Example\",\"notes\":\"\"}" == Right (AS.SaveMetadata 1 "" "Example" ""))
  check "asset status rejects unknown code" (case A.eitherDecode "{\"operation\":\"setAssetStatus\",\"assetUid\":\"1\",\"status\":0}" :: Either String AS.Command of Left _ -> True; _ -> False)
  check "asset link scoped command" (A.eitherDecode "{\"operation\":\"setLinkStatus\",\"assetUid\":\"1\",\"linkUid\":\"2\",\"status\":3}" == Right (AS.SetLinkStatus 1 2 3))
  check "asset preview MIME allowlist" (AS.previewType (Just "IMAGE/PNG") == Just ("image","image/png") && AS.previewType (Just "image/svg+xml")==Nothing && AS.previewType (Just "text/html")==Nothing && AS.previewType Nothing==Nothing)
  let ar09 = AS.Row "1" "fixture-uuid" "2026-12-08 12:00:00" 1 Nothing (Just "image/png") "9007199254740993" 2 "2" "1" "1"
      ad09 = AS.Detail ar09 Nothing (Just "fixture") True [AS.Link "2" 1 "2026-12-08 12:00:00" "response-uuid" "3" "request-uuid" "fixture consumer" "fixture provider"] Nothing "2026-12-08T12:00:00Z" "UTC"
  check "asset detail typed roundtrip preserves large bytes" (A.eitherDecode (A.encode ad09)==Right ad09)
  let ax09 = AS.Access "1" "size_match" "fixture" (Just "9007199254740993") Nothing Nothing Nothing
  check "asset storage check roundtrip has no URL" (case A.eitherDecode (A.encode ax09) of Right x -> x==ax09; Left _ -> False)

  let httpRow = ar09 { AS.assetId = "2ef0b968-6bc0-48a3-b716-18953931dadc" }
      obs = ASH.Observation "1" "2ef0b968-6bc0-48a3-b716-18953931dadc" "size_match" (Just "image/png") (Just "9007199254740993")
  check "AssetSrv URL uses only service address and exact identity" (ASH.assetSrvUrl "https://assets.example.test/" httpRow "preview" == Just "https://assets.example.test/aisadm/asset/2ef0b968-6bc0-48a3-b716-18953931dadc/1/preview")
  check "AssetSrv rejects invalid base and mode" (all (\b -> ASH.assetSrvUrl b httpRow "info" == Nothing) ["ftp://assets.example.test","https://u:p@assets.example.test","https://assets.example.test?x=y","https://assets.example.test/#x","https://assets.example.test/../x"] && ASH.assetSrvUrl "https://assets.example.test" httpRow "delete" == Nothing)
  check "AssetSrv validates exact observation and large size" (ASH.validateObservation httpRow obs == Right "9007199254740993")
  check "AssetSrv refuses mismatched observation" (ASH.validateObservation httpRow (ASH.Observation "2" (AS.assetId httpRow) "size_match" (Just "image/png") (Just "9007199254740993")) == Left "metadata_disagreement")
  check "AssetSrv refuses mismatched size" (ASH.validateObservation httpRow (ASH.Observation "1" (AS.assetId httpRow) "size_match" (Just "image/png") (Just "1")) == Left "metadata_disagreement")
  check "AssetSrv retains explicit failure state" (ASH.validateObservation httpRow (ASH.Observation "1" (AS.assetId httpRow) "size_limit" (Just "image/png") (Just "9007199254740993")) == Left "size_limit")
