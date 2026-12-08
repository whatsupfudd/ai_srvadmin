module AiSrvAdmin.Actions.Catalogue exposing (registrations)
import FunctionRouter as R
import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Catalogue as C
import AiSrvAdmin.Components.Ui as Ui

browse : R.DynInvokeFct msg
browse _ raw =
    case D.decodeValue (R.hxParamsP (D.field "catalogue" C.catalogueDecoder)) raw of
        Ok c -> R.ExecNative { package = "aisrvadmin.app", action = "listCatalogue", rcpt = "loaded", params = E.object [("catalogue", E.string (C.key c))] }
        Err _ -> R.Forward [ Ui.errorView "invalid_request" "Select a known catalogue." ]

save : R.DynInvokeFct msg
save _ raw =
    case D.decodeValue (R.formParamsP C.providerDecoder) raw of
        Ok p -> R.ExecNative { package = "aisrvadmin.app", action = "saveProvider", rcpt = "loaded", params = C.encodeProvider p }
        Err _ -> R.Forward [ Ui.errorView "invalid_request" "Check provider fields and status." ]

loaded : R.CompContinuation msg
loaded _ raw = R.Forward
    [ case D.decodeValue (R.resultParser C.responseDecoder) raw of
        Ok (C.Accepted result) ->
            case result.notice of
                Just _ -> Ui.providerCommitView result
                Nothing -> Ui.catalogueView result
        Ok (C.Rejected code msg) -> Ui.errorView code msg
        Err _ -> Ui.errorView "invalid_result" "Unexpected Native result. Check the server logs."
    ]

planned : R.DynInvokeFct msg
planned _ raw =
    case D.decodeValue (R.hxParamsP (D.field "section" D.string)) raw of
        Ok s -> if List.member s ["Consumption", "Results", "Analysis"] then R.Forward [ Ui.planned s ] else R.Forward [ Ui.errorView "invalid_request" "Unknown workspace." ]
        Err _ -> R.Forward [ Ui.errorView "invalid_request" "Unknown workspace." ]

registrations : List (String, R.DynInvokeFct msg, List (String, R.CompContinuation msg))
registrations = [ ("aisBrowse", browse, [("loaded",loaded)]), ("aisSaveProvider", save, [("loaded",loaded)]), ("aisPlanned",planned,[]) ]
