-- Run from repository root. The production SQL is extracted unchanged.
module Main where
import Data.List (isPrefixOf,tails)
import System.Environment (getArgs)
import System.Exit (ExitCode(..),die)
import System.Process (readProcessWithExitCode)

extract :: String -> String -> String
extract name source = case [drop (length needle) s | s <- tails source,needle `isPrefixOf` s] of
  rest:_ -> unlines (takeWhile (not . ("|]" `isPrefixOf`) . dropWhile (==' ')) (drop 1 (lines rest)))
  [] -> error ("Missing statement: "++name)
  where needle=name++" = [TH."
prep :: String -> String -> String -> String
prep n args sql = "prepare "++n++" ("++args++") as\n"++sql++";\n"
capture :: String -> String -> String
capture n s = "create temp table "++n++" (payload) as execute "++s++";\n"
assert :: String -> String -> String
assert label expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM07: "++label++"'; end if; end $$;\n"

main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    [m,conn] | m `elem` ["--fixture","--live"] -> pure (m,conn)
    _ -> die "Usage: runghc ci/qualify_07.hs --fixture|--live <test-db>"
  source <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Usage/Statements.hs"
  fixtureSchema <- readFile "Support/tests/adm07-fixture.sql"
  migration <- readFile "Support/007_ais_admin_token_rate.sql"
  let tempDDL = unlines (map (\l -> if "CREATE TABLE " `isPrefixOf` l then "CREATE TEMP TABLE "++drop 13 l else l) (filter (\l -> l/="BEGIN;" && l/="COMMIT;") (lines migration)))
      specs = [("usage07","int","consumptionStmt"),("price07","bigint","pricingStmt"),("append07","bigint,text,text,text,text,text,text,text","appendRateStmt")]
      prepared = concatMap (\(n,a,s) -> prep n a (extract s source)) specs
      old = "(current_date-10)::text"
      stop = "(current_date-1)::text"
      append i day m c a b z = "append07("++i++","++day++",'"++m++"','"++c++"','"++a++"','"++b++"','"++z++"','fixture')"
      run s = "execute "++s++";\n"
      fixture = concat
        ["begin;\n",fixtureSchema,tempDDL,prepared
        ,capture "empty_usage" "usage07(1)"
        ,assert "empty cohort" "(select payload::jsonb->>'invocationRequests'='0' and payload::jsonb->'inputTokens'->>'total' is null and jsonb_array_length(payload::jsonb->'costs')=0 from empty_usage)"
        ,run (append "9007199254740993" old "token" "USD" "2" "0.5" "4")
        ,run (append "9007199254740993" stop "unpriced" "USD" "0" "0" "0")
        ,run (append "2" old "token" "EUR" "1" "1" "2")
        ,run (append "9007199254740993" old "token" "USD" "99" "99" "99")
        ,assert "duplicate date rejected" "(select count(*)=3 from ais_admin_token_rate) and (select input_rate=2 from ais_admin_token_rate where capability_fk=9007199254740993 and effective_day=current_date-10)"
        ,capture "history" "price07(9007199254740993)"
        ,assert "history and exact ID" "(select payload::jsonb->>'capabilityId'='9007199254740993' and jsonb_array_length(payload::jsonb->'versions')=2 and payload::jsonb->'versions'->0->>'mode'='unpriced' from history)"
        ,capture "report" "usage07(168)"
        ,assert "separate ledgers and usage rows" "(select payload::jsonb->>'invocationRequests'='8' and payload::jsonb->>'structuredRequests'='3' and payload::jsonb->>'usageRows'='6' from report)"
        ,assert "null coverage, exact input total" "(select payload::jsonb->'inputTokens'->>'known'='5' and (payload::jsonb->'inputTokens'->>'total')::numeric=9007199254743093 and payload::jsonb->'cachedTokens'->>'known'='3' and payload::jsonb->'outputTokens'->>'known'='6' from report)"
        ,assert "first response and completed structured mean" "(select payload::jsonb->'responseMs'->>'known'='2' and (payload::jsonb->'responseMs'->>'total')::numeric=1000 and payload::jsonb->'structuredMs'->>'known'='1' and (payload::jsonb->'structuredMs'->>'total')::numeric=4000 from report)"
        ,assert "deduplicate assets and exclude future response" "(select payload::jsonb->>'assetCount'='2' and payload::jsonb->>'assetBytes'='400' and payload::jsonb->>'assetLinks'='3' from report)"
        ,assert "two currencies and missing costs" "(select payload::jsonb->>'unpricedRequests'='5' and jsonb_array_length(payload::jsonb->'costs')=2 and exists (select 1 from jsonb_array_elements(payload::jsonb->'costs') c where c->>'costCurrency'='USD' and c->>'pricedRequests'='2' and (c->>'estimatedCost')::numeric=0.0037) and exists (select 1 from jsonb_array_elements(payload::jsonb->'costs') c where c->>'costCurrency'='EUR' and c->>'pricedRequests'='1' and (c->>'estimatedCost')::numeric=9007199254.740993) from report)"
        ,assert "historical attribution not overwritten" "(select exists (select 1 from jsonb_array_elements(payload::jsonb->'providers') p where p->>'providerName'='Historical provider' and p->>'basis'='snapshot' and p->>'invRequests'='7') and exists (select 1 from jsonb_array_elements(payload::jsonb->'providers') p where p->>'providerName'='Current provider' and p->>'basis'='current_function' and p->>'invRequests'='1') from report)"
        ,"rollback;\n"]
      live = "begin read only;\n"++prepared++"explain (analyze,timing off,summary off) execute usage07(24);\nexplain (analyze,timing off,summary off) execute price07(1);\nrollback;\n"
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="--fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM07 embedded SQL "++mode)
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
