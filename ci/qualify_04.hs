-- Execute the exact embedded SQL in psql. No provider calls. Fixture data is temporary.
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
assert label expression = "do $$ begin if ("++expression++") is distinct from true then raise exception 'ADM04: "++label++"'; end if; end $$;\n"

main :: IO ()
main = do
  args <- getArgs
  (mode,db) <- case args of
    [m,conn] | m `elem` ["--fixture","--live"] -> pure (m,conn)
    _ -> die "Usage: runghc ci/qualify_04.hs --fixture|--live <test-db> (checkout root)"
  source <- readFile "Native/src/Wapp/Apps/AiSrvAdmin/Admin/Statements.hs"
  fixtureSchema <- readFile "Support/tests/adm04-fixture.sql"
  let specs = [("adm_editor","text,int","editorStmt"),("adm_add_account","int,text,int","createAccountStmt"),("adm_edit_account","int,int,text,int","updateAccountStmt"),("adm_add_function","int,text,int,text,text,text,text","createFunctionStmt"),("adm_edit_function","int,int,text,int,text,text,text,text","updateFunctionStmt"),("adm_credential","int,int,text,text,text","credentialStmt")]
      prepared = concatMap (\(n,a,s) -> prep n a (extract s source)) specs
      credential p a op label value = run ("adm_credential("++show (p::Int)++","++show (a::Int)++",'"++op++"','"++label++"','"++value++"')")
      fixture = concat
        [ "begin;\n",fixtureSchema,prepared
        , capture "new_account" "adm_editor('newAccount',1)"
        , assert "new account defaults disabled API-key mode" "(select payload::jsonb->>'entityId'='' and payload::jsonb->>'entityStatus'='2' and payload::jsonb->>'authMethod'='1' from new_account)"
        , capture "retired_provider" "adm_editor('newAccount',3)"
        , assert "retired provider cannot create account" "(select count(*)=0 from retired_provider)"
        , "lock table servaccount in share row exclusive mode;\n"
        , run "adm_add_account(1,'lab',2)",run "adm_add_account(1,'lab',1)",run "adm_add_account(2,'lab',2)",run "adm_add_account(3,'lab',1)"
        , assert "account duplicate and retired parent rejected" "(select count(*)=2 from servaccount where acctname='lab') and (select status=2 and authmethod=1 from servaccount where uid=1)"
        , run "adm_edit_account(2,1,'wrong provider',1)"
        , assert "account parent constraint" "(select acctname='lab' and status=2 from servaccount where uid=1)"
        , run "adm_edit_account(1,1,'Lab account',1)"
        , assert "account update" "(select acctname='Lab account' and status=1 from servaccount where uid=1)"
        , "lock table servfunction in share row exclusive mode;\n"
        , run "adm_add_function(1,'message',2,'https://example.invalid','provider-metered','explicit-resource-grant','[\"text-generation\"]')"
        , run "adm_add_function(1,'message',1,'https://example.invalid/duplicate','x','y','[]')"
        , assert "function duplicate rejected" "(select count(*)=1 from servfunction) and (select status=2 and category=array['text-generation']::varchar[] from servfunction where uid=1)"
        , run "adm_edit_function(1,1,'renamed',1,'https://example.invalid/other','x','y','[]')"
        , run "adm_edit_function(2,1,'message',1,'https://example.invalid/other','x','y','[]')"
        , assert "function dispatch label and parent immutable" "(select label='message' and status=2 from servfunction where uid=1)"
        , run "adm_edit_function(1,1,'message',1,'https://example.invalid/v2','metered','explicit','[\"text-generation\",\"structured-generation\"]')"
        , capture "function_editor" "adm_editor('function',1)"
        , assert "function projection updated" "(select payload::jsonb->>'endpoint'='https://example.invalid/v2' and payload::jsonb->>'entityStatus'='1' and jsonb_array_length((payload::jsonb->>'categories')::jsonb)=2 from function_editor)"
        , "lock table servauth in share row exclusive mode;\n"
        , credential 1 1 "rotateCredential" "not installed" "FIXTURE-NOT-INSTALLED"
        , assert "rotate requires existing active credential" "(select count(*)=0 from servauth)"
        , credential 1 1 "installCredential" "first" "FIXTURE-KEY-ONE"
        , credential 1 1 "installCredential" "duplicate" "FIXTURE-KEY-DUPLICATE"
        , assert "install refuses existing active key" "(select count(*)=1 from servauth where servaccount_fk=1 and status=1) and (select secret='FIXTURE-KEY-ONE' from servauth where servaccount_fk=1 and status=1)"
        , credential 2 1 "rotateCredential" "wrong parent" "FIXTURE-KEY-WRONG"
        , assert "credential parent constraint" "(select secret='FIXTURE-KEY-ONE' from servauth where servaccount_fk=1 and status=1)"
        , "insert into servauth(servaccount_fk,status,idlabel,secret) values(1,1,'ambiguous','FIXTURE-KEY-AMBIGUOUS');\n"
        , credential 1 1 "rotateCredential" "replacement" "FIXTURE-KEY-TWO"
        , assert "rotation repairs ambiguity and retains history" "(select count(*)=1 from servauth where servaccount_fk=1 and status=1) and (select count(*)=2 from servauth where servaccount_fk=1 and status=2) and (select secret='FIXTURE-KEY-TWO' from servauth where servaccount_fk=1 and status=1)"
        , capture "account_editor" "adm_editor('account',1)"
        , assert "credential values never projected" "(select payload not like '%FIXTURE-KEY-%' and jsonb_array_length(payload::jsonb->'credentials')=3 and exists(select 1 from jsonb_array_elements(payload::jsonb->'credentials') c where c->>'credentialLabel'='replacement' and (c->>'credentialNonEmpty')::bool) from account_editor)"
        , credential 1 90 "installCredential" "oauth" "FIXTURE-KEY-OAUTH"
        , credential 1 91 "installCredential" "retired" "FIXTURE-KEY-RETIRED"
        , credential 3 92 "installCredential" "retired provider" "FIXTURE-KEY-PROVIDER"
        , assert "legacy or retired accounts reject key installation" "not exists(select 1 from servauth where servaccount_fk in (90,91,92))"
        , credential 1 1 "disableCredentials" "" ""
        , credential 1 1 "disableCredentials" "" ""
        , assert "disable is idempotent and preserves history" "(select count(*)=3 from servauth where servaccount_fk=1 and status=2) and not exists(select 1 from servauth where servaccount_fk=1 and status=1)"
        , "rollback;\n" ]
      live = "begin read only;\n"++prepared++"explain (analyze,timing off,summary off) execute adm_editor('newAccount',1);\nexplain (analyze,timing off,summary off) execute adm_editor('account',1);\nexplain (analyze,timing off,summary off) execute adm_editor('function',1);\nrollback;\n"
  (code,_,err) <- readProcessWithExitCode "psql" ["-X","-q","-v","ON_ERROR_STOP=1","-d",db,"-f","-"] (if mode=="--fixture" then fixture else live)
  case code of
    ExitSuccess -> putStrLn ("PASS: ADM04 embedded SQL "++mode)
    ExitFailure n -> die ("PostgreSQL qualification failed ("++show n++"):\n"++err)
