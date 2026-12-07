{-# LANGUAGE OverloadedStrings #-}
module Main where
import qualified Data.Aeson as A
import Wapp.Apps.AiSrvAdmin.Types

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
