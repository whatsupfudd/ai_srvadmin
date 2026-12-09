module DynRoutes exposing (main)
import Dict as D
import FunctionRouter exposing (run)
import AiSrvAdmin.Actions.Catalogue as C
import AiSrvAdmin.Actions.Overview as O
import AiSrvAdmin.Actions.Activity as A
import AiSrvAdmin.Actions.Provision as P
import AiSrvAdmin.Actions.Usage as U
import AiSrvAdmin.Actions.Finance as F
import AiSrvAdmin.Actions.Asset as AS
main =
    let
        registrations = C.registrations ++ O.registrations ++ A.registrations ++ P.registrations ++ U.registrations ++ F.registrations ++ AS.registrations
        functions = D.fromList (List.map (\(label,action,_) -> (label,action)) registrations)
        continuations = D.fromList (List.concatMap (\(label,_,handlers) -> List.map (\(recipient,handler) -> (label ++ "." ++ recipient,handler)) handlers) registrations)
    in
    run (functions,continuations)
