-- Run at repository root; psql executes the exact SQL embedded in Hasql-TH.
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
prep n args sql = "prepare "++n++"("++args++") as\n"++sql++";\n"
run :: String -> String
run s = "execute "++s++";\n"
capture :: String -> String -> String
capture n s = "create temp table "++n++"(payload) as execute "++s++";\n"
assert :: String -> String -> String
assert label expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM05: "++label++"'; end if; end $$;\n"
main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    [m,conn] | m `elem` ["--fixture","--live"] -> pure (m,conn)
    _ -> die "Usage: runghc ci/qualify_05.hs --fixture|--live <test-db>"
  source <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Resource/Statements.hs"
  fixtureSchema <- readFile "Support/tests/adm05-fixture.sql"
  let specs = [("re_editor","text,bigint","editorStmt"),("re_model","text,text,text,int","createModelStmt"),("re_model_status","bigint,int","setModelStatusStmt"),("re_deploy","bigint,bigint,text,text,text,int","createDeploymentStmt"),("re_deploy_status","bigint,bigint,int","setDeploymentStatusStmt"),("re_cap","bigint,bigint,text,text,int","createCapabilityStmt"),("re_cap_update","bigint,bigint,text,int","updateCapabilityStmt")]
      prepared = concatMap (\(n,a,s) -> prep n a (extract s source)) specs
      fixture = concat
        [ "begin;\n",fixtureSchema,prepared
        , capture "new_model" "re_editor('newModel',0)"
        , assert "new model disabled" "(select payload::jsonb->>'entityStatus'='2' and payload::jsonb->>'entityId'='' from new_model)"
        , run "re_model('Lab','Model','r1',2)",run "re_model('Lab','Model','r1',1)",run "re_model('Lab','Model','r2',2)"
        , assert "model duplicate rejected revision distinct" "(select count(*)=2 from aimodel where name='Model') and (select status=2 from aimodel where uid=100)"
        , capture "new_deploy" "re_editor('newDeployment',1)"
        , assert "model choices preserve bigint and exclude retired" "(select exists(select 1 from jsonb_array_elements(payload::jsonb->'choices') c where c->>'choiceId'='9007199254740993') and not exists(select 1 from jsonb_array_elements(payload::jsonb->'choices') c where c->>'choiceId'='9007199254740994') from new_deploy)"
        , run "re_deploy(1,9007199254740993,'wire','lab.fixture','',2)"
        , run "re_deploy(1,100,'wire','lab.fixture','',1)"
        , run "re_deploy(3,100,'wire','lab.fixture','',1)"
        , run "re_deploy(1,9007199254740994,'retired-model','lab.fixture','',1)"
        , run "re_deploy(2,9007199254740993,'wire','lab.fixture','',1)"
        , assert "deployment uniqueness and parent checks" "(select count(*)=2 from modeldeployment) and (select model_fk=9007199254740993 and status=2 from modeldeployment where uid=100)"
        , capture "new_cap" "re_editor('newCapability',100)"
        , assert "function choices provider scoped" "(select jsonb_array_length(payload::jsonb->'choices')=2 and not exists(select 1 from jsonb_array_elements(payload::jsonb->'choices') c where c->>'choiceId' in ('2','3')) from new_cap)"
        , run "re_cap(100,2,'wrong','{}',1)",run "re_cap(100,3,'retired','{}',1)"
        , run "re_cap(100,1,'generate','{\"limit\":100}',2)",run "re_cap(100,1,'duplicate','{}',1)"
        , assert "cap uniqueness and provider constraints" "(select count(*)=1 from deploymentcap) and (select constraints->>'limit'='100' and status=2 from deploymentcap where uid=100)"
        , capture "remaining_functions" "re_editor('newCapability',100)"
        , assert "occupied function omitted" "(select jsonb_array_length(payload::jsonb->'choices')=1 and payload::jsonb->'choices'->0->>'choiceId'='4' from remaining_functions)"
        , run "re_deploy_status(2,100,1)",run "re_cap_update(999,100,'{}',1)"
        , assert "wrong parents refuse update" "(select status=2 from modeldeployment where uid=100) and (select status=2 and constraints->>'limit'='100' from deploymentcap where uid=100)"
        , run "re_deploy_status(1,100,1)",run "re_cap_update(100,100,'{\"limit\":200}',1)"
        , "insert into resourcegrant values(1,100,1,1);\n"
        , capture "model_impact" "re_editor('model',9007199254740993)"
        , assert "shared model impact" "(select payload::jsonb->>'relatedDeployments'='2' and payload::jsonb->>'relatedCapabilities'='1' and payload::jsonb->>'relatedGrants'='1' and payload::jsonb->>'eligibleGrants'='1' from model_impact)"
        , capture "cap_impact" "re_editor('capability',100)"
        , assert "capability updated and identity unchanged" "(select payload::jsonb->>'capability'='generate' and (payload::jsonb->>'constraints')::jsonb->>'limit'='200' and payload::jsonb->>'selectedLabel'='message' and payload::jsonb->>'eligibleGrants'='1' from cap_impact)"
        , run "re_model_status(9007199254740993,2)"
        , capture "disabled_impact" "re_editor('deployment',100)"
        , assert "status affects eligibility not grants" "(select payload::jsonb->>'eligibleGrants'='0' and payload::jsonb->>'relatedGrants'='1' from disabled_impact) and (select status=1 from resourcegrant where uid=1)"
        , run "re_model_status(9007199254740993,3)"
        , capture "retired_cap" "re_editor('newCapability',100)"
        , assert "retired model blocks new capability" "(select count(*)=0 from retired_cap)"
        , "rollback;\n" ]
      live = "begin read only;\n"++prepared++concatMap (\k -> "explain (analyze,timing off,summary off) execute re_editor('"++k++"',"++(if k=="newModel" then "0" else "1")++");\n") ["newModel","model","newDeployment","deployment","newCapability","capability"]++"rollback;\n"
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="--fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM05 embedded SQL "++mode)
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
