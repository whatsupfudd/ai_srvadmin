module DynRoutes exposing (main)
import Dict as D
import FunctionRouter exposing (run)
import AiSrvAdmin.Actions.Catalogue as C
main =
    let
        functions = D.fromList (List.map (\(label,action,_) -> (label,action)) C.registrations)
        continuations = D.fromList (List.concatMap (\(label,_,handlers) -> List.map (\(recipient,handler) -> (label ++ "." ++ recipient,handler)) handlers) C.registrations)
    in
    run (functions,continuations)
