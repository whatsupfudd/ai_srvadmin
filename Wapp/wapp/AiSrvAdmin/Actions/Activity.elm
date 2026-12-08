module AiSrvAdmin.Actions.Activity exposing (registrations)

import FunctionRouter as R
import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Activity as A
import AiSrvAdmin.Components.Activity as Ui

invoke : Bool -> Bool -> R.DynInvokeFct msg
invoke opening form _ raw =
    let
        decoder = if form then R.formParamsP A.formDecoder else R.hxParamsP A.queryDecoder
    in
    case D.decodeValue decoder raw of
        Ok q -> R.ExecNative { package = "aisrvadmin.app", action = "listActivity", rcpt = "loaded", params = A.encodeQuery q }
        Err _ -> R.Forward [Ui.wrap opening (Ui.errorPage "invalid_request" "Check the activity filters.")]

loaded : Bool -> R.CompContinuation msg
loaded opening _ raw = R.Forward
    [ Ui.wrap opening <|
        case D.decodeValue (D.oneOf [R.resultParser (A.replyDecoder A.pageDecoder),D.map (A.Rejected "host_error") (D.field "msg" D.string)]) raw of
            Ok (A.Accepted p) -> Ui.pageView p
            Ok (A.Rejected code message) -> Ui.errorPage code message
            Err _ -> Ui.errorPage "invalid_result" "Unexpected activity result. Check server logs." ]

inspect : R.DynInvokeFct msg
inspect _ raw = case D.decodeValue (R.hxParamsP (D.field "entryKey" D.string)) raw of
    Ok k -> R.ExecNative {package="aisrvadmin.app",action="getRequestDetail",rcpt="loaded",params=E.object [("entryKey",E.string k)]}
    Err _ -> R.Forward [Ui.errorDetail "invalid_request" "Invalid request identity."]

inspected : R.CompContinuation msg
inspected _ raw = R.Forward
    [ case D.decodeValue (D.oneOf [R.resultParser (A.replyDecoder A.detailDecoder),D.map (A.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (A.Accepted d) -> Ui.detailView d
        Ok (A.Rejected code message) -> Ui.errorDetail code message
        Err _ -> Ui.errorDetail "invalid_result" "Unexpected request details. Check server logs." ]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations =
    [ ("aisActivity",invoke True False,[("loaded",loaded True)])
    , ("aisActivityPage",invoke False False,[("loaded",loaded False)])
    , ("aisActivityFilter",invoke False True,[("loaded",loaded False)])
    , ("aisRequestDetail",inspect,[("loaded",inspected)]) ]
