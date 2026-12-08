module AiSrvAdmin.Actions.Provision exposing (registrations)
import FunctionRouter as R
import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Provision as P
import AiSrvAdmin.Domain.Admin as Admin
import AiSrvAdmin.Domain.Activity as Reply
import AiSrvAdmin.Components.Provision as Ui
import AiSrvAdmin.Components.Admin as Editor
import AiSrvAdmin.Components.Ui as Common
import AiSrvAdmin.Domain.Resource as Resource
import AiSrvAdmin.Components.Resource as ResourceUi
import AiSrvAdmin.Domain.Consumer as Consumer
import AiSrvAdmin.Components.Consumer as ConsumerUi

open : R.DynInvokeFct msg
open _ _ = R.ExecNative {package="aisrvadmin.app",action="getProvisionTree",rcpt="loaded",params=E.object []}

loaded : R.CompContinuation msg
loaded _ raw = R.Forward
    [ case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder P.decoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted tree) -> Ui.view tree
        Ok (Reply.Rejected code message) -> Common.errorView code message
        Err _ -> Common.errorView "invalid_result" "Unexpected provisioning tree. Check server logs." ]

edit : R.DynInvokeFct msg
edit _ raw = case D.decodeValue (R.hxParamsP Admin.targetDecoder) raw of
    Ok target -> R.ExecNative {package="aisrvadmin.app",action="getAdminEditor",rcpt="loaded",params=Admin.encodeTarget target}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Invalid resource identity."]

edited : R.CompContinuation msg
edited _ raw = R.Forward
    [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Admin.editorDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted result) -> Editor.editorView result
        Ok (Reply.Rejected code message) -> Editor.errorView code message
        Err _ -> Editor.errorView "invalid_result" "Unexpected editor result."]

save : R.DynInvokeFct msg
save _ raw = case D.decodeValue (R.formParamsP Admin.commandDecoder) raw of
    Ok command -> R.ExecNative {package="aisrvadmin.app",action="saveAdmin",rcpt="loaded",params=command}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Check the configuration fields."]

saved : R.CompContinuation msg
saved _ raw = R.Forward
    [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Admin.commitDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted result) -> Editor.commitView result
        Ok (Reply.Rejected "host_error" _) -> Editor.errorView "host_error" "Commit acknowledgement unavailable. Reload before retrying."
        Ok (Reply.Rejected code message) -> Editor.errorView code message
        Err _ -> Editor.errorView "invalid_result" "Commit acknowledgement unavailable. Reload before retrying."]

resourceEdit : R.DynInvokeFct msg
resourceEdit _ raw = case D.decodeValue (R.hxParamsP Admin.targetDecoder) raw of
    Ok target -> R.ExecNative {package="aisrvadmin.app",action="getResourceEditor",rcpt="loaded",params=Admin.encodeTarget target}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Invalid resource identity."]

resourceEdited : R.CompContinuation msg
resourceEdited _ raw = R.Forward
    [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Resource.editorDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted result) -> ResourceUi.editorView result
        Ok (Reply.Rejected code message) -> Editor.errorView code message
        Err _ -> Editor.errorView "invalid_result" "Unexpected resource editor result."]

resourceSave : R.DynInvokeFct msg
resourceSave _ raw = case D.decodeValue (R.formParamsP Resource.commandDecoder) raw of
    Ok command -> R.ExecNative {package="aisrvadmin.app",action="saveResource",rcpt="loaded",params=command}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Check the resource configuration fields."]

resourceSaved : R.CompContinuation msg
resourceSaved _ raw = R.Forward
    [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Admin.commitDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted result) -> ResourceUi.commitView result
        Ok (Reply.Rejected "host_error" _) -> Editor.errorView "host_error" "Commit acknowledgement unavailable. Reload before retrying."
        Ok (Reply.Rejected code message) -> Editor.errorView code message
        Err _ -> Editor.errorView "invalid_result" "Commit acknowledgement unavailable. Reload before retrying."]

consumerEdit : R.DynInvokeFct msg
consumerEdit _ raw = case D.decodeValue (R.hxParamsP Admin.targetDecoder) raw of
    Ok target -> R.ExecNative {package="aisrvadmin.app",action="getConsumerEditor",rcpt="loaded",params=Admin.encodeTarget target}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Invalid resource identity."]

consumerEdited : R.CompContinuation msg
consumerEdited _ raw = R.Forward
    [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Consumer.editorDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted result) -> ConsumerUi.editorView result
        Ok (Reply.Rejected code message) -> Editor.errorView code message
        Err _ -> Editor.errorView "invalid_result" "Unexpected consumer editor result."]

consumerSave : R.DynInvokeFct msg
consumerSave _ raw = case D.decodeValue (R.formParamsP Consumer.commandDecoder) raw of
    Ok command -> R.ExecNative {package="aisrvadmin.app",action="saveConsumer",rcpt="loaded",params=command}
    Err _ -> R.Forward [Editor.errorView "invalid_request" "Check the consumer configuration fields."]

consumerSaved : R.CompContinuation msg
consumerSaved _ raw = R.Forward
    [case D.decodeValue (D.oneOf [R.resultParser (Reply.replyDecoder Consumer.commitDecoder),D.map (Reply.Rejected "host_error") (D.field "msg" D.string)]) raw of
        Ok (Reply.Accepted result) -> ConsumerUi.commitView result
        Ok (Reply.Rejected "host_error" _) -> Editor.errorView "host_error" "Commit acknowledgement unavailable. Reload before retrying."
        Ok (Reply.Rejected code message) -> Editor.errorView code message
        Err _ -> Editor.errorView "invalid_result" "Commit acknowledgement unavailable. Reload before retrying."]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations = [("aisProvision",open,[("loaded",loaded)]),("aisAdminEditor",edit,[("loaded",edited)]),("aisAdminSave",save,[("loaded",saved)]),("aisResourceEditor",resourceEdit,[("loaded",resourceEdited)]),("aisResourceSave",resourceSave,[("loaded",resourceSaved)]),("aisConsumerEditor",consumerEdit,[("loaded",consumerEdited)]),("aisConsumerSave",consumerSave,[("loaded",consumerSaved)])]
