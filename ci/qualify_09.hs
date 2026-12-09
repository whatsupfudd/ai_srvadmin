-- Run at repository root. Execute the exact SQL embedded in the Native source.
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
assert label expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM09: "++label++"'; end if; end $$;\n"
-- All values used here are closed fixture literals, not arbitrary user inputs.
listCall :: String -> String -> String -> String -> String -> String
listCall s m a q b = "assets09('{\"status\":\""++s++"\",\"media\":\""++m++"\",\"association\":\""++a++"\",\"search\":\""++q++"\",\"before\":\""++b++"\"}')"

main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    [m,conn] | m `elem` ["--fixture","--live"] -> pure (m,conn)
    _ -> die "Usage: runghc ci/qualify_09.hs --fixture|--live <test-db>"
  source <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Asset/Statements.hs"
  activity <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Activity/Statements.hs"
  schema <- readFile "Support/tests/adm09-fixture.sql"
  oldSchema <- readFile "Support/tests/adm03-fixture-schema.sql"
  oldData <- readFile "Support/tests/adm03-fixture-data.sql"
  let specs = [("assets09","text","listStmt"),("detail09","int,int","detailStmt"),("metadata09","int,text,text,text","saveMetadataStmt"),("status09","int,int","setStatusStmt"),("link09","int,int,int","setLinkStmt")]
      prepared = concatMap (\(n,a,s) -> prep n a (extract s source)) specs
      allRows = listCall "all" "all" "all" "" "0"
      fixture = concat
        [ "begin;\n",schema,prepared
        , capture "all_assets" allRows
        , assert "inventory coverage and distinct object keys" "(select payload::jsonb->>'recordCount'='28' and payload::jsonb->>'distinctKeys'='27' and payload::jsonb->>'knownSizeRows'='27' and payload::jsonb->>'unlinkedRows'='26' and (payload::jsonb->>'metadataBytes')::numeric=9007199254741238 and jsonb_array_length(payload::jsonb->'rows')=20 and payload::jsonb->>'nextBefore'='9' from all_assets)"
        , capture "older_assets" (listCall "all" "all" "all" "" "9")
        , assert "keyset traversal without overlap" "(select jsonb_array_length(payload::jsonb->'rows')=8 and payload::jsonb->>'nextBefore' is null and payload::jsonb->'rows'->0->>'assetUid'='8' from older_assets)"
        , capture "empty_assets" (listCall "all" "all" "all" "nonexistent" "0")
        , assert "empty totals are null not synthetic zero" "(select payload::jsonb->>'recordCount'='0' and payload::jsonb->>'metadataBytes' is null and jsonb_array_length(payload::jsonb->'rows')=0 from empty_assets)"
        , capture "images" (listCall "all" "image" "all" "" "0")
        , assert "image filter and shared key" "(select payload::jsonb->>'recordCount'='2' and payload::jsonb->>'distinctKeys'='1' and payload::jsonb->'rows'->0->>'eidRows'='2' from images)"
        , capture "literal_search" (listCall "all" "all" "all" "%" "0")
        , assert "literal percent search" "(select payload::jsonb->>'recordCount'='1' and payload::jsonb->'rows'->0->>'assetUid'='1' from literal_search)"
        , capture "exact_asset" (listCall "all" "all" "all" "id:1" "0")
        , assert "exact internal identity despite duplicate UUID" "(select payload::jsonb->>'recordCount'='1' and payload::jsonb->'rows'->0->>'sizeBytes'='9007199254740993' from exact_asset)"
        , capture "no_active" (listCall "all" "audio" "no_active" "" "0")
        , assert "disabled links retained and known zero size" "(select payload::jsonb->>'recordCount'='1' and payload::jsonb->>'metadataBytes'='0' and payload::jsonb->'rows'->0->>'linkCount'='1' and payload::jsonb->'rows'->0->>'activeLinks'='0' from no_active)"
        , capture "consumer_search" (listCall "all" "all" "linked" "Other consumer" "0")
        , assert "consumer search through lineage" "(select payload::jsonb->>'recordCount'='2' from consumer_search)"
        , capture "detail_first" "detail09(1,0)"
        , assert "lineage first page and exact historical request" "(select payload::jsonb->'asset'->>'linkCount'='55' and payload::jsonb->'asset'->>'activeLinks'='54' and payload::jsonb->'asset'->>'eidRows'='2' and payload::jsonb->>'nextLink'='6' and jsonb_array_length(payload::jsonb->'lineage')=50 and payload::jsonb->'lineage'->0->>'requestUid'='2' and payload::jsonb->'lineage'->1->>'providerLabel'='Original provider' from detail_first)"
        , capture "detail_older" "detail09(1,6)"
        , assert "lineage second page" "(select jsonb_array_length(payload::jsonb->'lineage')=5 and payload::jsonb->>'nextLink' is null from detail_older)"
        , capture "oversized" "detail09(5,0)"
        , assert "oversized metadata preview read only" "(select payload::jsonb->>'editableMetadata'='false' and length(payload::jsonb->>'description')=4000 from oversized)"
        , run "metadata09(5,'bad','short','')"
        , assert "oversized field not silently truncated" "(select length(description)=4001 from asset where uid=5)"
        , run "metadata09(1,'','New description','')"
        , assert "metadata clearing preserves immutable facts" "(select name is null and notes is null and description='New description' and version=1 and size=9007199254740993 and eid='cccccccc-cccc-cccc-cccc-ccccccccccc1'::uuid from asset where uid=1)"
        , run "status09(1,3)",run "status09(1,0)"
        , assert "retirement is non-cascading and invalid status refused" "(select status=3 from asset where uid=1) and (select count(*)=56 from assetresponselink) and (select count(*)=54 from assetresponselink where asset_fk=1 and status=1)"
        , run "link09(3,1,3)"
        , assert "cross-asset link mutation refused" "(select status=1 from assetresponselink where uid=1)"
        , run "link09(1,1,2)",run "status09(1,1)"
        , assert "re-enable does not revive disabled association" "(select status=1 from asset where uid=1) and (select status=2 from assetresponselink where uid=1) and (select count(*)=28 from asset) and (select count(*)=2 from crequest)"
        , capture "missing" "detail09(9999,0)"
        , assert "missing detail" "(select count(*)=0 from missing)"
        , "rollback;\n"
        -- Reuse the prior Activity fixture unchanged: verify its new asset UID
        -- and the reverse exact entry-key navigation independently.
        , "begin;\n",oldSchema,oldData
        , prep "activity09" "text" (extract "activityStmt" activity)
        , prep "request09" "text" (extract "detailStmt" activity)
        , capture "exact_request" "activity09('{\"period\":\"all\",\"ledger\":\"invocation\",\"outcome\":\"all\",\"search\":\"i:1\",\"cursorTime\":\"\",\"cursorKey\":\"\"}')"
        , assert "reverse navigation exact key" "(select jsonb_array_length(payload::jsonb->'entries')=1 and payload::jsonb->'entries'->0->>'entryKey'='i:1' from exact_request)"
        , capture "request_detail09" "request09('i:1')"
        , assert "Activity exposes exact asset internal identity" "(select payload::jsonb->'assetLinks'->0->>'assetUid'='1' and payload::jsonb->'assetLinks'->0->>'sizeBytes'='9007199254740993' from request_detail09)"
        , "rollback;\n" ]
      live = "begin read only;\n"++prepared
        ++ "explain (analyze,timing off,summary off) execute "++allRows++";\n"
        ++ "explain (analyze,timing off,summary off) execute detail09(1,0);\nrollback;\n"
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="--fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM09 embedded SQL "++mode)
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
