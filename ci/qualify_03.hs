-- Execute exact embedded SQL using psql. Fixture mode is session-local and rolls back.
module Main where
import Data.List (isPrefixOf, tails)
import System.Environment (getArgs)
import System.Exit (ExitCode(..), die)
import System.Process (readProcessWithExitCode)

extract :: String -> String -> String
extract name source =
  case [drop (length needle) s | s <- tails source, needle `isPrefixOf` s] of
    (rest:_) -> unlines (takeWhile (not . ("|]" `isPrefixOf`) . dropWhile (==' ')) (drop 1 (lines rest)))
    [] -> error ("Missing statement: " ++ name)
  where needle = name ++ " = [TH."

prepare :: String -> String -> String -> String
prepare name args sql = "prepare " ++ name ++ args ++ " as\n" ++ sql ++ ";\n"

query :: String -> String -> String -> String -> String
query p l o s = "jsonb_build_object('period','"++p++"','ledger','"++l++"','outcome','"++o++"','search','"++s++"','cursorTime','','cursorKey','')::text"

capture :: String -> String -> String
capture name exec = "create temp table "++name++"(payload) as execute "++exec++";\n"

-- PostgreSQL assertions fail the script and transaction (including NULL results).
assert :: String -> String -> String
assert name expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM03: "++name++"'; end if; end $$;\n"

main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    ["--fixture",conn] -> pure ("fixture",conn)
    ["--live",conn] -> pure ("live",conn)
    _ -> die "Usage: runghc ci/qualify_03.hs --fixture|--live <test-db> (checkout root)"
  let hs = "Native/src/Wapp/Apps/AiSrvAdmin/"
  source <- readFile (hs++"Activity/Statements.hs")
  treeSource <- readFile (hs++"Provision/Read.hs")
  schema <- readFile "Support/tests/adm03-fixture-schema.sql"
  dataSql <- readFile "Support/tests/adm03-fixture-data.sql"
  let listSql = extract "activityStmt" source
      detailSql = extract "detailStmt" source
      treeSql = extract "treeStmt" treeSource
      prep = prepare "adm_list" "(text)" listSql ++ prepare "adm_detail" "(text)" detailSql ++ prepare "adm_tree" "" treeSql
      execList p l o s = "adm_list("++query p l o s++")"
      fixture = concat
        [ "begin;\n",schema,prep
        , capture "empty_page" (execList "all" "all" "all" "")
        , assert "empty page" "(select jsonb_array_length(payload::jsonb->'entries')=0 and not (payload::jsonb->>'hasMore')::bool from empty_page)"
        , capture "empty_tree" "adm_tree"
        , assert "empty tree contains three roots" "(select jsonb_array_length(payload::jsonb->'nodes')=3 from empty_tree)"
        , dataSql
        , capture "first_page" (execList "24h" "invocation" "all" "")
        , assert "page size and more flag" "(select jsonb_array_length(payload::jsonb->'entries')=20 and (payload::jsonb->>'hasMore')::bool from first_page)"
        , "select (payload::jsonb->'query'||jsonb_build_object('cursorTime',payload::jsonb->'entries'->19->>'submitted','cursorKey',payload::jsonb->'entries'->19->>'entryKey'))::text as next_q from first_page\n\\gset\n"
        , capture "next_page" "adm_list(:'next_q')"
        , assert "no duplicate keys between pages" "not exists(select 1 from first_page p cross join lateral jsonb_array_elements(p.payload::jsonb->'entries') a cross join next_page n cross join lateral jsonb_array_elements(n.payload::jsonb->'entries') b where a->>'entryKey'=b->>'entryKey')"
        , assert "second page size and final flag" "(select jsonb_array_length(payload::jsonb->'entries')=9 and not (payload::jsonb->>'hasMore')::bool from next_page)"
        , capture "both_ledgers" (execList "all" "all" "all" "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")
        , assert "same external UUID is two ledger records" "(select jsonb_array_length(payload::jsonb->'entries')=2 from both_ledgers)"
        , capture "overdue" (execList "all" "structured" "overdue" "")
        , assert "overdue structured request" "(select jsonb_array_length(payload::jsonb->'entries')=1 and payload::jsonb->'entries'->0->>'outcomeName'='overdue' from overdue)"
        , capture "timeout_page" (execList "all" "invocation" "timeout" "")
        , assert "latest error or timeout" "(select jsonb_array_length(payload::jsonb->'entries')=1 and payload::jsonb->'entries'->0->>'entryKey'='i:2' from timeout_page)"
        , capture "response_detail" "adm_detail('i:1')"
        , assert "recorded response outranks error" "(select payload::jsonb->'entry'->>'outcomeName'='response' and payload::jsonb->'entry'->>'providerName'='Historical provider' and payload::jsonb->'entry'->>'attribution'='snapshot' from response_detail)"
        , assert "bounded previews and omitted binary" "(select (payload::jsonb->'requestPreview'->>'truncated')::bool and length(payload::jsonb->'requestPreview'->>'previewText')=8000 and (payload::jsonb->'responses'->0->'responsePreview'->>'truncated')::bool and (payload::jsonb->'responses'->1->'responsePreview'->>'omitted')::bool and payload::jsonb->'responses'->1->'responsePreview'->>'previewText' is null from response_detail)"
        , assert "response count, elapsed, precision, null usage, link count" "(select payload::jsonb->>'responseCount'='2' and payload::jsonb->>'elapsedMs'='2000' and payload::jsonb->'usage'->>'inputTokens'='9007199254740993' and payload::jsonb->'usage'->>'outputTokens' is null and payload::jsonb->>'assetLinkCount'='2' and payload::jsonb->'assetLinks'->0->>'sizeBytes'='9007199254740993' from response_detail)"
        , capture "unresolved_detail" "adm_detail('i:3')"
        , assert "reply marker and future response do not establish completion" "(select payload::jsonb->'entry'->>'outcomeName'='unresolved' and payload::jsonb->>'responseCount'='0' and payload::jsonb->'entry'->>'attribution'='current_function' and payload::jsonb->>'usage' is null from unresolved_detail)"
        , capture "missing_detail" "adm_detail('i:999999')"
        , assert "missing request yields zero rows" "(select count(*)=0 from missing_detail)"
        , capture "sc_detail" "adm_detail('s:aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')"
        , assert "structured result, no inferred ordinary responses" "(select payload::jsonb->'entry'->>'outcomeName'='completed' and payload::jsonb->>'responseCount'='0' and payload::jsonb->>'elapsedMs'='60000' and payload::jsonb->'structuredResult'->>'previewText' is not null from sc_detail)"
        , capture "tree" "adm_tree"
        , assert "provider tree relationships and absence of credential secret" "(select payload not like '%FIXTURE-SECRET-DO-NOT-PROJECT%' and exists(select 1 from jsonb_array_elements(payload::jsonb->'nodes') x where x->>'nodeKey'='cap:1' and x->>'parentKey'='d:1') and exists(select 1 from jsonb_array_elements(payload::jsonb->'nodes') x where x->>'nodeKey'='g:1' and x->>'parentKey'='u:1') and exists(select 1 from jsonb_array_elements(payload::jsonb->'nodes') x where x->>'nodeKey'='a:1' and x->>'parentKey'='pa:1') from tree)"
        , "rollback;\n" ]
      live = concat ["begin read only;\n",prep,"explain (analyze, timing off, summary off) execute ",execList "24h" "all" "all" "",";\nexplain (analyze, timing off, summary off) execute adm_detail('i:1');\nexplain (analyze, timing off, summary off) execute adm_tree;\nrollback;\n"]
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM03 exact embedded SQL, "++mode++" mode")
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
