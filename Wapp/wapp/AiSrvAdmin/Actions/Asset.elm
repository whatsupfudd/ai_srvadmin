module AiSrvAdmin.Actions.Asset exposing (registrations)

import FunctionRouter as R
import Json.Decode as D
import AiSrvAdmin.Domain.Activity as Reply
import AiSrvAdmin.Domain.Asset as A
import AiSrvAdmin.Components.Asset as Ui

invoke : Bool -> Bool -> R.DynInvokeFct msg
invoke opening form _ raw =
    case D.decodeValue (if form then R.formParamsP A.formDecoder else R.hxParamsP A.queryDecoder) raw of
        Ok q -> R.ExecNative {package="aisrvadmin.app",action="listAssets",rcpt="loaded",params=A.encode (A.pairs q)}
        Err _ -> R.Forward [Ui.wrap opening (Ui.errorPage "invalid_request" "Check inventory filters.")]
loaded : Bool -> R.CompContinuation msg
loaded opening _ raw = R.Forward [Ui.wrap opening <|
    case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder A.pageDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted p) -> Ui.pageView p
        Ok (Reply.Rejected code message) -> Ui.errorPage code message
        Err _ -> Ui.errorPage "invalid_result" "Unexpected asset inventory projection."]

inspect : R.DynInvokeFct msg
inspect _ raw = case D.decodeValue (R.hxParamsP (D.map2 (\i b -> A.encode [("assetUid",i),("beforeLink",b)]) (Reply.str "assetUid") (Reply.str "beforeLink"))) raw of
    Ok q -> R.ExecNative {package="aisrvadmin.app",action="getAssetDetail",rcpt="loaded",params=q}
    Err _ -> R.Forward [Ui.errorDetail "invalid_request" "Invalid asset identity."]
inspected : R.CompContinuation msg
inspected _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder A.detailDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted p) -> Ui.detailView p
    Ok (Reply.Rejected code message) -> Ui.errorDetail code message
    Err _ -> Ui.errorDetail "invalid_result" "Unexpected asset detail projection."]

save : R.DynInvokeFct msg
save _ raw = case D.decodeValue (R.formParamsP A.commandDecoder) raw of
    Ok q -> R.ExecNative {package="aisrvadmin.app",action="saveAsset",rcpt="loaded",params=q}
    Err _ -> R.Forward [Ui.errorDetail "invalid_request" "Check asset configuration fields."]
saved : R.CompContinuation msg
saved _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder A.commitDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted p) -> Ui.commitView p
    Ok (Reply.Rejected "host_error" _) -> Ui.errorDetail "host_error" "Commit acknowledgement unavailable; reopen before retrying."
    Ok (Reply.Rejected code message) -> Ui.errorDetail code message
    Err _ -> Ui.errorDetail "invalid_result" "Commit acknowledgement unavailable; reopen before retrying."]

access : R.DynInvokeFct msg
access _ raw = case D.decodeValue (R.hxParamsP (D.map2 (\i m -> A.encode [("assetUid",i),("mode",m)]) (Reply.str "assetUid") (Reply.str "mode"))) raw of
    Ok q -> R.ExecNative {package="aisrvadmin.app",action="getAssetAccess",rcpt="loaded",params=q}
    Err _ -> R.Forward [Ui.accessError "invalid_request" "Invalid storage access request."]
accessed : R.CompContinuation msg
accessed _ raw = R.Forward [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder A.accessDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
    Ok (Reply.Accepted p) -> Ui.accessView p
    Ok (Reply.Rejected "host_error" _) -> Ui.accessError "host_error" "Storage access acknowledgement unavailable. Reopen the record."
    Ok (Reply.Rejected code message) -> Ui.accessError code message
    Err _ -> Ui.accessError "invalid_result" "Unexpected storage response."]

registrations : List (String, R.DynInvokeFct msg, List (String,R.CompContinuation msg))
registrations = [("aisAssets",invoke True False,[("loaded",loaded True)]),("aisAssetFilter",invoke False True,[("loaded",loaded False)]),("aisAssetPage",invoke False False,[("loaded",loaded False)]),("aisAssetDetail",inspect,[("loaded",inspected)]),("aisAssetSave",save,[("loaded",saved)]),("aisAssetAccess",access,[("loaded",accessed)])]
