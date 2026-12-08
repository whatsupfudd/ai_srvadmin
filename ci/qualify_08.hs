-- Run at repository root. Execute actual Hasql-TH statements, not reimplementations.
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
run :: String -> String
run s = "execute "++s++";\n"
capture :: String -> String -> String
capture n s = "create temp table "++n++" (payload) as execute "++s++";\n"
assert :: String -> String -> String
assert label expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM08: "++label++"'; end if; end $$;\n"
temporary :: String -> String
temporary = unlines . map convert . filter (`notElem` ["BEGIN;","COMMIT;"]) . lines
  where convert l | "CREATE TABLE " `isPrefixOf` l = "CREATE TEMP TABLE "++drop 13 l
                  | "CREATE VIEW " `isPrefixOf` l = "CREATE TEMP VIEW "++drop 12 l
                  | otherwise = l

main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    [m,conn] | m `elem` ["--fixture","--live"] -> pure (m,conn)
    _ -> die "Usage: runghc ci/qualify_08.hs --fixture|--live <test-db>"
  source <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Finance/Statements.hs"
  usage <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Usage/Statements.hs"
  fixture07 <- readFile "Support/tests/adm07-fixture.sql"
  fixture08 <- readFile "Support/tests/adm08-fixture.sql"
  ddl07 <- readFile "Support/007_ais_admin_token_rate.sql"
  ddl08 <- readFile "Support/008_ais_admin_finance.sql"
  let specs = [("finance08","int,text,text","financeStmt"),("basis08","text","basisStmt"),("budget08","text,int,text,text,int,int,text","saveBudgetStmt")]
      prepared = concatMap (\(n,a,s) -> prep n a (extract s source)) specs
      prep07 = prep "usage07" "int" (extract "consumptionStmt" usage) ++ prep "append07" "bigint,text,text,text,text,text,text,text" (extract "appendRateStmt" usage)
      old = "(current_date-10)::text"
      stop = "(current_date-1)::text"
      append i day m c a b z = "append07("++i++","++day++",'"++m++"','"++c++"','"++a++"','"++b++"','"++z++"','fixture')"
      month = "(select date_trunc('month',created_at)::date::text from crequest where uid=1)"
      -- PostgreSQL EXECUTE accepts expressions but not scalar subqueries as
      -- parameters. Use a psql variable captured from the fixture.
      monthArg = ":'budget_month'"
      budget s c a w st = "budget08("++monthArg++","++s++",'"++c++"','"++a++"',"++w++","++st++",'fixture budget')"
      report dim = "finance08(168,'"++dim++"',"++monthArg++")"
      fixture = concat
        ["begin;\n",fixture07,fixture08,temporary ddl07,temporary ddl08,prep07,prepared
        ,"select "++month++" as budget_month \\gset\n"
        ,capture "empty08" "finance08(1,'consumer','')"
        ,assert "empty cohort" "(select payload::jsonb->>'invocations'='0' and jsonb_array_length(payload::jsonb->'costs')=0 and jsonb_array_length(payload::jsonb->'allocations')=0 from empty08)"
        ,run (append "9007199254740993" old "token" "USD" "2" "0.5" "4")
        ,run (append "9007199254740993" stop "unpriced" "USD" "0" "0" "0")
        ,run (append "2" old "token" "EUR" "1" "1" "2")
        ,capture "usage_report" "usage07(168)"
        ,capture "finance_report" (report "consumer")
        ,assert "ADM07 parity of request counts" "(select f.payload::jsonb->>'invocations'=u.payload::jsonb->>'invocationRequests' and f.payload::jsonb->>'structured'=u.payload::jsonb->>'structuredRequests' and f.payload::jsonb->>'unpriced'=u.payload::jsonb->>'unpricedRequests' from finance_report f cross join usage_report u)"
        ,assert "ADM07 parity of currency totals" "(select (select jsonb_agg(jsonb_build_array(c->>'currency',(c->>'amount')::numeric,(c->>'priced')::bigint) order by c->>'currency') from jsonb_array_elements(f.payload::jsonb->'costs') c)=(select jsonb_agg(jsonb_build_array(c->>'costCurrency',(c->>'estimatedCost')::numeric,(c->>'pricedRequests')::bigint) order by c->>'costCurrency') from jsonb_array_elements(u.payload::jsonb->'costs') c) from finance_report f cross join usage_report u)"
        ,assert "consumer allocation conserves ledger counts" "(select (select sum((g->>'invocations')::bigint) from jsonb_array_elements(payload::jsonb->'allocations') g)=8 and (select sum((g->>'structured')::bigint) from jsonb_array_elements(payload::jsonb->'allocations') g)=3 and (select sum((g->>'unpriced')::bigint) from jsonb_array_elements(payload::jsonb->'allocations') g)=5 from finance_report)"
        ,assert "exact allocated USD and EUR and consumer identity" "(select exists (select 1 from jsonb_array_elements(payload::jsonb->'allocations') g cross join lateral jsonb_array_elements(g->'costs') c where g->>'groupId'='1' and c->>'currency'='USD' and (c->>'amount')::numeric=0.0037 and c->>'priced'='2') and exists (select 1 from jsonb_array_elements(payload::jsonb->'allocations') g cross join lateral jsonb_array_elements(g->'costs') c where g->>'groupId'='2' and c->>'currency'='EUR' and (c->>'amount')::numeric=9007199254.740993) from finance_report)"
        ,assert "cost leaders ranked within currency" "(select exists (select 1 from jsonb_array_elements(payload::jsonb->'leaders') l where l->>'groupId'='1' and l->>'currency'='USD' and (l->>'sharePercent')::numeric=100) and exists (select 1 from jsonb_array_elements(payload::jsonb->'leaders') l where l->>'groupId'='2' and l->>'currency'='EUR' and (l->>'sharePercent')::numeric=100) from finance_report)"
        ,assert "temporal conservation" "(select (select sum((b->>'invocations')::bigint) from jsonb_array_elements(payload::jsonb->'trend') b)=8 and (select sum((b->>'structured')::bigint) from jsonb_array_elements(payload::jsonb->'trend') b)=3 from finance_report)"
        ,capture "provider_report" (report "provider")
        ,assert "historical versus current provider attribution" "(select exists (select 1 from jsonb_array_elements(payload::jsonb->'allocations') g where g->>'label'='Historical provider' and g->>'basis'='snapshot' and g->>'invocations'='7' and g->>'structured'='3') and exists (select 1 from jsonb_array_elements(payload::jsonb->'allocations') g where g->>'label'='Current provider' and g->>'basis'='current_function' and g->>'unpriced'='1') from provider_report)"
        ,capture "model_report" (report "model"),capture "deployment_report" (report "deployment")
        ,assert "model and deployment snapshot grouping" "(select exists (select 1 from jsonb_array_elements(payload::jsonb->'allocations') g where g->>'groupId'='50000000-0000-0000-0000-000000000001' and g->>'invocations'='7' and g->>'structured'='3') from model_report) and (select exists (select 1 from jsonb_array_elements(payload::jsonb->'allocations') g where g->>'groupId'='30000000-0000-0000-0000-000000000001' and g->>'invocations'='7') from deployment_report)"
        ,capture "cost_basis" "basis08('i:1')",capture "missing_cache" "basis08('i:2')",capture "unpriced_interval" "basis08('i:5')",capture "unknown_rate" "basis08('i:4')",capture "zero_cost" "basis08('i:9')"
        ,assert "cost evidence exact and unknown reasons" "(select payload::jsonb->>'currency'='USD' and (payload::jsonb->>'amount')::numeric=0.0037 and (payload::jsonb->>'cached')::bigint=200 and payload::jsonb->>'source'='fixture' from cost_basis) and (select payload::jsonb->>'reason'='missing_cache' and payload::jsonb->>'amount' is null from missing_cache) and (select payload::jsonb->>'reason'='unpriced_interval' from unpriced_interval) and (select payload::jsonb->>'reason'='no_applicable_rate' from unknown_rate) and (select payload::jsonb->>'reason'='calculated' and (payload::jsonb->>'amount')::numeric=0 from zero_cost)"
        ,capture "public_lookup" "basis08(md5('1')::uuid::text)"
        ,assert "public UUID lookup" "(select payload::jsonb->>'entryKey'='i:1' from public_lookup)"
        ,run (budget "0" "USD" "0.004" "80" "1"),run (budget "1" "USD" "0.0037" "80" "1"),run (budget "3" "USD" "10" "80" "1"),run (budget "999" "USD" "10" "80" "1")
        ,assert "invalid scope and unique global consumer settings" "(select count(*)=3 from ais_admin_monthly_budget)"
        ,capture "budget_report" (report "consumer")
        ,assert "monthly warning and boundary, no-data not zero" "(select exists (select 1 from jsonb_array_elements(payload::jsonb->'budgets') b where b->>'scopeId'='0' and b->>'budgetState'='warning' and (b->>'used')::numeric=0.0037 and (b->>'usedPercent')::numeric=92.5) and exists (select 1 from jsonb_array_elements(payload::jsonb->'budgets') b where b->>'scopeId'='1' and b->>'budgetState'='at_or_over' and (b->>'usedPercent')::numeric=100) and exists (select 1 from jsonb_array_elements(payload::jsonb->'budgets') b where b->>'scopeId'='3' and b->>'budgetState'='no_data' and b->>'used' is null) from budget_report)"
        ,run (budget "0" "USD" "0.01" "80" "2")
        ,capture "updated_budget" (report "consumer")
        ,assert "explicit configuration upsert not duplicate" "(select count(*)=3 from ais_admin_monthly_budget) and (select exists (select 1 from jsonb_array_elements(payload::jsonb->'budgets') b where b->>'scopeId'='0' and b->>'budgetState'='disabled' and (b->>'ceiling')::numeric=0.01) from updated_budget)"
        ,"update crequest set eid=(select eid from crequest where uid=1) where uid=2;\n",capture "ambiguous" "basis08(md5('1')::uuid::text)"
        ,assert "ambiguous public UUID refused" "(select count(*)=0 from ambiguous)"
        ,"rollback;\n"]
      live = "begin read only;\n"++prepared++"explain (analyze,timing off,summary off) execute finance08(24,'consumer','');\nexplain (analyze,timing off,summary off) execute basis08('i:1');\nrollback;\n"
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="--fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM08 embedded SQL "++mode)
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
