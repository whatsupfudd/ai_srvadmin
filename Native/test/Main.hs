{-# LANGUAGE OverloadedStrings #-}
module Main where
import qualified Data.Aeson as A
import Wapp.Apps.AiSrvAdmin.Types
import qualified Wapp.Apps.AiSrvAdmin.Overview.Types as O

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
