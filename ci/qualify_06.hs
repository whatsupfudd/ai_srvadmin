-- Run at repository root. Execute the exact Hasql-TH SQL, removing only the
-- nullable parameter marker understood by Hasql, not by PostgreSQL itself.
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

sqlText :: String -> String
sqlText [] = []
sqlText s | "::int4?" `isPrefixOf` s = "::int4" ++ sqlText (drop 7 s)
sqlText (c:cs) = c:sqlText cs

prep :: String -> String -> String -> String
prep n args sql = "prepare "++n++" ("++args++") as\n"++sqlText sql++";\n"
run :: String -> String
run s = "execute "++s++";\n"
capture :: String -> String -> String
capture n s = "create temp table "++n++" (payload) as execute "++s++";\n"
assert :: String -> String -> String
assert label expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM06: "++label++"'; end if; end $$;\n"

main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    [m,conn] | m `elem` ["--fixture","--live"] -> pure (m,conn)
    _ -> die "Usage: runghc ci/qualify_06.hs --fixture|--live <test-db>"
  source <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Consumer/Statements.hs"
  fixtureSchema <- readFile "Support/tests/adm06-fixture.sql"
  let specs = [("ce_editor","text,bigint","editorStmt"),("ce_create","text,int","createConsumerStmt"),("ce_status","int,int","setConsumerStatusStmt"),("ce_token","int,text","tokenStmt"),("ce_grant","int,bigint,int,int,int","createGrantStmt"),("ce_update","int,bigint,int,int","updateGrantStmt")]
      prepared = concatMap (\(n,a,s) -> prep n a (extract s source)) specs
      locks = "lock table account in share row exclusive mode;\nlock table authentication in share row exclusive mode;\nlock table cconnection in share row exclusive mode;\nlock table ccancel in share row exclusive mode;\n"
      fixture = concat
        [ "begin;\n",fixtureSchema,prepared,locks
        , capture "new_consumer" "ce_editor('newConsumer',0)"
        , assert "new consumer disabled" "(select payload::jsonb->>'entityStatus'='2' and payload::jsonb->>'entityId'='' from new_consumer)"
        , run "ce_create('Lab',2)",run "ce_create('Other',1)",run "ce_create('Lab',1)"
        , assert "duplicate no upsert" "(select count(*)=2 from account) and (select status=2 from account where uid=1)"
        , capture "initial_token" "ce_token(1,'issueToken')"
        , assert "token and verifier match" "(select length(payload::jsonb->>'oneTimeToken')=68 and left(payload::jsonb->>'oneTimeToken',4)='ais_' and exists (select 1 from authentication where account_fk=1 and method=2 and status=1 and secret=encode(sha256(convert_to(payload::jsonb->>'oneTimeToken','UTF8')),'hex') and secret<>payload::jsonb->>'oneTimeToken') from initial_token)"
        , capture "refused_issue" "ce_token(1,'issueToken')"
        , assert "second issue refused" "(select count(*)=0 from refused_issue) and (select count(*)=1 from authentication where account_fk=1)"
        , run "ce_status(1,1)"
        , capture "consumer_editor" "ce_editor('consumer',1)"
        , assert "no verifier or token in editor" "(select jsonb_array_length(payload::jsonb->'authRecords')=1 and not (payload::jsonb->'authRecords'->0 ? 'secret') and not (payload::jsonb ? 'oneTimeToken') from consumer_editor)"
        , capture "grant_choices" "ce_editor('newGrant',1)"
        , assert "selector ready and staged, excludes OAuth and retired" "(select jsonb_array_length(payload::jsonb->'choices')=3 and exists (select 1 from jsonb_array_elements(payload::jsonb->'choices') c where c->>'choiceId'='9007199254740993:1' and c->>'choiceReady'='true') and exists (select 1 from jsonb_array_elements(payload::jsonb->'choices') c where c->>'choiceId'='9007199254740993:5' and c->>'choiceReady'='false') from grant_choices)"
        , run "ce_grant(1,9007199254740993,2,1,null)",run "ce_grant(1,9007199254740993,3,1,null)",run "ce_grant(1,3,4,1,null)"
        , assert "wrong provider OAuth retired blocked" "(select count(*)=0 from resourcegrant)"
        , run "ce_grant(1,9007199254740993,1,1,1000)",run "ce_grant(1,9007199254740993,1,2,null)",run "ce_grant(1,2,2,2,null)"
        , assert "duplicate grant no overwrite and staged grant" "(select count(*)=2 from resourcegrant) and (select status=1 and max_output_tokens=1000 and uid>9007199254740992 from resourcegrant where capability_fk=9007199254740993) and (select max_output_tokens is null and status=2 from resourcegrant where capability_fk=2)"
        , capture "remaining_choices" "ce_editor('newGrant',1)"
        , assert "occupied pairs removed" "(select jsonb_array_length(payload::jsonb->'choices')=1 and payload::jsonb->'choices'->0->>'choiceId'='9007199254740993:5' from remaining_choices)"
        , -- IDs are allocated even on conflicts: select the actual identity into a psql variable.
          "select uid as gid from resourcegrant where capability_fk=9007199254740993 and account_fk=1 \\gset\n"
        , run "ce_update(2,:gid,2,null)"
        , assert "wrong consumer update refused" "(select status=1 and max_output_tokens=1000 from resourcegrant where capability_fk=9007199254740993)"
        , run "ce_update(1,:gid,1,null)"
        , capture "grant_editor" "ce_editor('grant',:gid)"
        , assert "grant remains eligible and limit cleared" "(select payload::jsonb->>'eligible'='true' and payload::jsonb->>'outputLimit'='' and (payload::jsonb->>'entityId')::bigint>9007199254740992 from grant_editor)"
        , "insert into cconnection (account_fk,token) values (1,'fixture-session'),(1,'fixture-session2'),(2,'other-session');\ninsert into authentication (account_fk,method,secret,status) values (1,1,'legacy-fixture',1);\n"
        , capture "rotated" "ce_token(1,'rotateToken')"
        , assert "rotation replaces all active methods and cancels sessions" "(select count(*)=1 from authentication where account_fk=1 and status=1) and (select count(*)=2 from authentication where account_fk=1 and status=2) and (select count(*)=2 from ccancel) and (select payload::jsonb->>'oneTimeToken'<>(select payload::jsonb->>'oneTimeToken' from initial_token) from rotated)"
        , run "ce_status(1,2)"
        , assert "suspension revokes and keeps grants" "(select status=2 from account where uid=1) and not exists (select 1 from authentication where account_fk=1 and status=1) and (select count(*)=2 from resourcegrant) and (select count(*)=0 from ais_resource_description) and (select count(*)=2 from ccancel)"
        , run "ce_status(1,1)"
        , assert "reenable does not revive credentials" "not exists (select 1 from authentication where account_fk=1 and status=1) and (select count(*)=0 from ais_resource_description)"
        , capture "renewed" "ce_token(1,'issueToken')"
        , assert "new credential restores eligibility" "(select count(*)=1 from ais_resource_description where account_fk=1)"
        , "insert into cconnection (account_fk,token) values (1,'another-session');\n"
        , capture "cancel_ack" "ce_token(1,'cancelSessions')"
        , assert "session cancellation does not revoke tokens" "(select count(*)=3 from ccancel) and (select count(*)=1 from authentication where account_fk=1 and status=1) and (select payload::jsonb->>'oneTimeToken' is null from cancel_ack)"
        , capture "revoke_ack" "ce_token(1,'revokeTokens')"
        , assert "explicit revoke removes eligibility and retains records" "(select count(*)=0 from ais_resource_description) and (select count(*)=2 from resourcegrant) and (select count(*)=3 from ccancel)"
        , run "ce_status(1,3)"
        , capture "retired_token" "ce_token(1,'issueToken')"
        , capture "retired_grant" "ce_editor('newGrant',1)"
        , run "ce_grant(1,9007199254740993,5,2,null)"
        , assert "retired consumer cannot issue or create grant" "(select count(*)=0 from retired_token) and (select count(*)=0 from retired_grant) and (select count(*)=2 from resourcegrant)"
        , "rollback;\n" ]
      live = "begin read only;\n"++prepared++concatMap (\k -> "explain (analyze,timing off,summary off) execute ce_editor('"++k++"',"++(if k=="newConsumer" then "0" else "1")++");\n") ["newConsumer","consumer","newGrant","grant"]++"rollback;\n"
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="--fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM06 embedded SQL "++mode)
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
