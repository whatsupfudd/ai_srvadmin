module AiSrvAdmin.Actions.Finance exposing (registrations)

import FunctionRouter as R
import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Finance as F
import AiSrvAdmin.Domain.Admin as A
import AiSrvAdmin.Domain.Activity as Reply
import AiSrvAdmin.Components.Finance as Ui

invoke : Bool -> R.DynInvokeFct msg
invoke opening _ raw =
    let
        parser = if opening then R.hxParamsP F.queryDecoder else R.formParamsP F.queryDecoder
    in
    case D.decodeValue parser raw of
        Ok q -> R.ExecNative {package="aisrvadmin.app",action="getFinance",rcpt="loaded",params=F.encodeQuery q}
        Err _ -> R.Forward [Ui.wrap opening (Ui.errorContent "invalid_request" "Check period, allocation dimension and month.")]

loaded : Bool -> R.CompContinuation msg
loaded opening _ raw = R.Forward [Ui.wrap opening <|
    case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder F.financeDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted x) -> Ui.content x
        Ok (Reply.Rejected code msg) -> Ui.errorContent code msg
        Err _ -> Ui.errorContent "invalid_result" "Unexpected financial projection."]

basis : Bool -> R.DynInvokeFct msg
basis lookup _ raw =
    let
        field = D.field "entryKey" D.string
        parser = if lookup then R.formParamsP field else R.hxParamsP field
    in
    case D.decodeValue parser raw of
        Ok k -> R.ExecNative {package="aisrvadmin.app",action="getCostBasis",rcpt="loaded",params=E.object [("entryKey",E.string k)]}
        Err _ -> R.Forward [Ui.basisError "invalid_request" "Enter a valid invocation identity."]

basisLoaded : R.CompContinuation msg
basisLoaded _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder F.basisDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted x) -> Ui.basisView x
    Ok (Reply.Rejected code msg) -> Ui.basisError code msg
    Err _ -> Ui.basisError "invalid_result" "Unexpected cost basis projection."]

budget : R.DynInvokeFct msg
budget _ raw = case D.decodeValue (R.formParamsP F.budgetCommandDecoder) raw of
    Ok q -> R.ExecNative {package="aisrvadmin.app",action="saveBudget",rcpt="loaded",params=q}
    Err _ -> R.Forward [Ui.budgetReply False "Check budget fields."]

budgetLoaded : R.CompContinuation msg
budgetLoaded _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder A.commitDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted x) -> Ui.budgetReply True x.committedMessage
    Ok (Reply.Rejected "host_error" _) -> Ui.budgetReply False "Commit acknowledgement unavailable. Refresh Analysis before retrying."
    Ok (Reply.Rejected _ msg) -> Ui.budgetReply False msg
    Err _ -> Ui.budgetReply False "Commit acknowledgement unavailable. Refresh Analysis before retrying."]

simulation : R.DynInvokeFct msg
simulation _ raw = case D.decodeValue (R.formParamsP F.scenarioDecoder) raw of
    Ok q -> R.ExecNative {package="aisrvadmin.app",action="simulateCost",rcpt="loaded",params=q}
    Err _ -> R.Forward [Ui.simulationError "invalid_request" "Check token counts and both rate schedules."]

simulationLoaded : R.CompContinuation msg
simulationLoaded _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder F.simulationDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted x) -> Ui.simulationView x
    Ok (Reply.Rejected code msg) -> Ui.simulationError code msg
    Err _ -> Ui.simulationError "invalid_result" "Unexpected simulation result."]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations =
    [("aisFinance",invoke True,[("loaded",loaded True)])
    ,("aisRefreshFinance",invoke False,[("loaded",loaded False)])
    ,("aisCostBasis",basis False,[("loaded",basisLoaded)])
    ,("aisCostLookup",basis True,[("loaded",basisLoaded)])
    ,("aisBudgetSave",budget,[("loaded",budgetLoaded)])
    ,("aisSimulateCost",simulation,[("loaded",simulationLoaded)])]
