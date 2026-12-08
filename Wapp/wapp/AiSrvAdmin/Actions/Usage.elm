module AiSrvAdmin.Actions.Usage exposing (registrations)

import FunctionRouter as R
import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Overview as O
import AiSrvAdmin.Domain.Activity as Reply
import AiSrvAdmin.Domain.Admin as Admin
import AiSrvAdmin.Domain.Usage as U
import AiSrvAdmin.Components.Usage as Ui
import AiSrvAdmin.Components.Admin as Editor

invoke : Bool -> R.DynInvokeFct msg
invoke opening _ raw = case D.decodeValue (R.hxParamsP (D.field "period" O.periodDecoder)) raw of
    Ok p -> R.ExecNative {package="aisrvadmin.app",action="getConsumption",rcpt="loaded",params=O.encodeRequest p}
    Err _ -> R.Forward [Ui.wrap opening (Ui.errorContent "invalid_request" "Select a supported period.")]

loaded : Bool -> R.CompContinuation msg
loaded opening _ raw = R.Forward [Ui.wrap opening <|
    case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder U.consumptionDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted x) -> Ui.content x
        Ok (Reply.Rejected code message) -> Ui.errorContent code message
        Err _ -> Ui.errorContent "invalid_result" "Unexpected consumption projection."]

edit : R.DynInvokeFct msg
edit _ raw = case D.decodeValue (R.hxParamsP (D.field "id" D.string)) raw of
    Ok ident -> R.ExecNative {package="aisrvadmin.app",action="getPricingEditor",rcpt="loaded",params=E.object [("id",E.string ident)]}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Invalid capability identity."]

edited : R.CompContinuation msg
edited _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder U.pricingDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted x) -> Ui.pricingView x
    Ok (Reply.Rejected code message) -> Editor.errorView code message
    Err _ -> Editor.errorView "invalid_result" "Unexpected pricing projection."]

save : R.DynInvokeFct msg
save _ raw = case D.decodeValue (R.formParamsP U.priceCommandDecoder) raw of
    Ok command -> R.ExecNative {package="aisrvadmin.app",action="savePricing",rcpt="loaded",params=command}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Check pricing fields."]

saved : R.CompContinuation msg
saved _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Admin.commitDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted x) -> Ui.commitView x
    Ok (Reply.Rejected "host_error" _) -> Editor.errorView "host_error" "Commit acknowledgement unavailable. Reopen pricing before retrying."
    Ok (Reply.Rejected code message) -> Editor.errorView code message
    Err _ -> Editor.errorView "invalid_result" "Commit acknowledgement unavailable. Reopen pricing before retrying."]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations = [("aisConsumption",invoke True,[("loaded",loaded True)]),("aisRefreshConsumption",invoke False,[("loaded",loaded False)]),("aisPricingEditor",edit,[("loaded",edited)]),("aisPricingSave",save,[("loaded",saved)])]
