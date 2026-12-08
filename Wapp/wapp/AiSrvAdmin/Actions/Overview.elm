module AiSrvAdmin.Actions.Overview exposing (registrations)

import FunctionRouter as R
import Json.Decode as D
import AiSrvAdmin.Domain.Overview as O
import AiSrvAdmin.Components.Overview as Ui

-- Opening swaps the main workspace; refreshing swaps only its overview child.
-- The latter cannot replace an unrelated catalogue workspace after navigation.
invoke : Bool -> R.DynInvokeFct msg
invoke opening _ raw =
    case D.decodeValue (R.hxParamsP (D.field "period" O.periodDecoder)) raw of
        Ok p -> R.ExecNative { package = "aisrvadmin.app", action = "getOverview", rcpt = "loaded", params = O.encodeRequest p }
        Err _ -> R.Forward [ Ui.wrap opening (Ui.errorContent "invalid_request" "Select a supported overview period.") ]

loaded : Bool -> R.CompContinuation msg
loaded opening _ raw = R.Forward
    [ Ui.wrap opening <|
        case D.decodeValue (D.oneOf [ R.resultParser O.responseDecoder, D.map (O.Rejected "host_error") (D.field "msg" D.string) ]) raw of
            Ok (O.Accepted result) -> Ui.content result
            Ok (O.Rejected code message) -> Ui.errorContent code message
            Err _ -> Ui.errorContent "invalid_result" "Unexpected overview response. Check the server logs."
    ]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations =
    [ ("aisOverview", invoke True, [("loaded", loaded True)])
    , ("aisRefreshOverview", invoke False, [("loaded", loaded False)])
    ]
