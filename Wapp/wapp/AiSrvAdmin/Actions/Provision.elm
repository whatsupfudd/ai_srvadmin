module AiSrvAdmin.Actions.Provision exposing (registrations)
import FunctionRouter as R
import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Provision as P
import AiSrvAdmin.Domain.Activity as Reply
import AiSrvAdmin.Components.Provision as Ui
import AiSrvAdmin.Components.Ui as Common

open : R.DynInvokeFct msg
open _ _ = R.ExecNative {package="aisrvadmin.app",action="getProvisionTree",rcpt="loaded",params=E.object []}

loaded : R.CompContinuation msg
loaded _ raw = R.Forward
    [ case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder P.decoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted tree) -> Ui.view tree
        Ok (Reply.Rejected code message) -> Common.errorView code message
        Err _ -> Common.errorView "invalid_result" "Unexpected provisioning tree. Check server logs." ]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations = [("aisProvision",open,[("loaded",loaded)])]
