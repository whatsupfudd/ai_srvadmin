module AiSrvAdmin.Components.Asset exposing (openButton, focusButton, wrap, pageView, errorPage, detailView, errorDetail, commitView, accessView, accessError)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Components.Admin as Admin
import AiSrvAdmin.Domain.Asset as D
import AiSrvAdmin.Domain.Activity as Activity

note : String -> Html msg
note t = H.p [A.class "ais-note"] [H.text t]
value : Maybe String -> String
value = Maybe.withDefault "Not recorded"
params ps = List.map (\(k,v) -> (k,Mx.strL v)) ps

-- The same workspace is reachable globally and from a specific Activity asset.
openWith : D.Query -> String -> Html msg
openWith q label = H.button (Mx.invokeWithSwap "#ais-workspace" "aisAssets" (params (D.pairs q)) [A.type_ "button",A.class "ais-button"]) [H.text label]
openButton : String -> Html msg
openButton = openWith D.defaultQuery
focusButton : String -> String -> Html msg
focusButton ident label =
    let q = D.defaultQuery
    in openWith {q | search = "id:" ++ ident} label
pageButton : D.Query -> String -> Html msg
pageButton q label = H.button (Mx.invokeWithSwap "#ais-assets-content" "aisAssetPage" (params (D.pairs q)) [A.type_ "button",A.class "ais-button"]) [H.text label]
wrap : Bool -> Html msg -> Html msg
wrap opening node = if opening then Ui.region [node] else node
region : List (Html msg) -> Html msg
region children = H.div [A.id "ais-assets-content",A.class "ais-activity"] children
detailRegion : Bool -> List (Html msg) -> Html msg
detailRegion inspected children = H.section ([A.id "ais-asset-detail",A.class "ais-overview-panel ais-inspector",A.attribute "aria-live" "polite"] ++ (if inspected then [A.attribute "data-ais-inspected" "",A.attribute "tabindex" "-1"] else [])) children
accessRegion : List (Html msg) -> Html msg
accessRegion children = H.section [A.id "ais-asset-access",A.class "ais-credential-section",A.attribute "aria-live" "polite"] children
selectField : String -> String -> String -> List (String,String) -> Html msg
selectField name label selected choices = H.label [A.class "ais-field"]
    [H.span [] [H.text label],H.select [A.name name] (List.map (\(k,v) -> H.option [A.value k,A.selected (k==selected)] [H.text v]) choices)]
filters : D.Query -> Html msg
filters q = H.form (Mx.invokeWithSwap "#ais-assets-content" "aisAssetFilter" [] [A.class "ais-activity-filter",A.attribute "method" "post"])
    [selectField "status" "Asset status" q.status [("all","All statuses"),("1","Enabled"),("2","Disabled"),("3","Retired"),("other","Other")]
    ,selectField "media" "Media type" q.media [("all","All types"),("image","Image"),("audio","Audio"),("video","Video"),("document","Document / text"),("other","Other"),("unknown","Unknown")]
    ,selectField "association" "Associations" q.association [("all","All records"),("linked","Has links"),("unlinked","No links"),("no_active","No active links")]
    ,H.label [A.class "ais-field ais-search-field"] [H.span [] [H.text "Search"],H.input [A.name "search",A.type_ "text",A.value q.search,A.attribute "maxlength" "200",A.placeholder "Asset, UUID, consumer, request…"] []]
    ,Admin.submit "Apply filters"]

detailButton : String -> String -> String -> Html msg
detailButton ident before label = H.button (Mx.invokeWithSwap "#ais-asset-detail" "aisAssetDetail" (params [("assetUid",ident),("beforeLink",before)]) [A.type_ "button",A.class "ais-button"]) [H.text label]
rowView : D.Row -> Html msg
rowView a = H.article [A.class "ais-activity-row"]
    [H.div [A.class "ais-activity-row-main"]
        [H.div [A.class "ais-inline"] [Ui.status a.assetStatus,H.span [A.class "ais-ledger-tag"] [H.text (value a.mediaType)]]
        ,H.h3 [] [H.text (Maybe.withDefault "Unnamed asset" a.assetName)]
        ,note (a.sizeBytes ++ " bytes · " ++ a.linkCount ++ " associations · " ++ a.activeLinks ++ " active")
        ,note (a.createdAt ++ " · v" ++ String.fromInt a.assetVersion),H.p [A.class "ais-id"] [H.text a.assetId]
        ,if a.eidRows/="1" then note ("UUID shared by " ++ a.eidRows ++ " records") else H.text ""]
    ,detailButton a.assetUid "0" "Inspect"]

pageView : D.Page -> Html msg
pageView p =
    let
        q = p.query
        reset = {q | before="0"}
        next = case p.nextBefore of
            Just b -> [pageButton {q | before=b} "More records"]
            Nothing -> []
        first = if q.before=="0" then [] else [pageButton reset "Back to first page"]
    in region
        [H.header [A.class "ais-heading"] [H.div [] [H.h1 [] [H.text "Assets"],note "Explore generated media, recorded lineage and reversible catalogue lifecycle."],pageButton reset "Refresh"]
        ,filters q
        ,H.section [A.class "ais-overview-panel"]
            [H.h2 [] [H.text "Matching inventory"],H.div [A.class "ais-inspector-grid"]
                [metric "Asset records" p.recordCount,metric "Distinct object UUIDs" p.distinctKeys,metric "No recorded links" p.unlinkedRows,metric "Recorded metadata bytes" (value p.metadataBytes)]
            ,note (p.knownSizeRows ++ " records with nonnegative size. Bytes sum database rows, not deduplicated physical storage. No links is not proof of a safe deletion.")]
        ,note ("Showing " ++ String.fromInt (List.length p.rows) ++ " of " ++ p.recordCount ++ " · descending internal ID · observed " ++ p.observedAt ++ " · legacy dates in " ++ p.timeZone)
        ,H.div [A.class "ais-activity-columns"]
            [H.div [A.class "ais-activity-list"] ((if List.isEmpty p.rows then [note "No matching asset records."] else List.map rowView p.rows) ++ [H.div [A.class "ais-inline ais-page-controls"] (first++next)])
            ,detailRegion False [H.h2 [] [H.text "Asset inspector"],note "Select a record to inspect metadata, check storage and review linked requests."]]]

metric : String -> String -> Html msg
metric label v = H.div [A.class "ais-inspector-field"] [H.span [A.class "ais-note"] [H.text label],H.strong [] [H.text v]]
errorPage : String -> String -> Html msg
errorPage code message = region [H.h1 [] [H.text "Assets"],H.p [A.class "ais-feedback ais-error"] [H.text message],note code,filters D.defaultQuery]
errorDetail : String -> String -> Html msg
errorDetail code message = detailRegion True [H.h2 [] [H.text "Asset inspector"],H.p [A.class "ais-feedback ais-error"] [H.text message],note code,openButton "Reload inventory"]

form : String -> String -> List (Html msg) -> Html msg
form ident op fields = H.form (Mx.invokeWithSwap "#ais-asset-detail" "aisAssetSave" [] [A.class "ais-form ais-admin-form",A.attribute "method" "post"])
    ([Admin.hidden "assetUid" ident,Admin.hidden "operation" op]++fields)
metadataForm : D.Detail -> Html msg
metadataForm d =
    if not d.editableMetadata then H.div [] [note "One or more metadata fields exceed editor limits; editing is withheld to avoid truncation.",metric "Description (preview)" (value d.description),metric "Notes (preview)" (value d.notes)]
    else form d.asset.assetUid "saveMetadata"
        [H.label [A.class "ais-field"] [H.span [] [H.text "Name"],H.input [A.name "name",A.type_ "text",A.value (Maybe.withDefault "" d.asset.assetName),A.attribute "maxlength" "240"] []]
        ,optionalArea "description" "Description" d.description,optionalArea "notes" "Notes" d.notes
        ,note "Blank fields clear their metadata value. UUID, media type, size and version are not changed.",Admin.submit "Save metadata"]
optionalArea : String -> String -> Maybe String -> Html msg
optionalArea name label v = H.label [A.class "ais-field"] [H.span [] [H.text label],H.textarea [A.name name,A.attribute "rows" "3",A.attribute "maxlength" "4000"] [H.text (Maybe.withDefault "" v)]]

accessButton : String -> String -> String -> Html msg
accessButton ident mode label = H.button (Mx.invokeWithSwap "#ais-asset-access" "aisAssetAccess" (params [("assetUid",ident),("mode",mode)]) [A.type_ "button",A.class "ais-button"]) [H.text label]
accessControls : D.Row -> Html msg
accessControls a = accessRegion
    [H.h3 [] [H.text "Object storage"],note "Explicitly check the configured S3 bucket, or request a short-lived content link. No object bytes pass through the WebSocket."
    ,H.div [A.class "ais-inline"] ([accessButton a.assetUid "check" "Check object"] ++ (if a.assetStatus==1 && a.eidRows=="1" then [accessButton a.assetUid "open" "Open content"] else []))]

-- Navigate with the exact ledger-qualified invocation identity.
requestButton : D.Link -> Html msg
requestButton l =
    let q = Activity.defaultQuery
        target = {q | period="all",ledger="invocation",search="i:" ++ l.requestUid}
    in H.button (Mx.invokeWithSwap "#ais-workspace" "aisActivity" (params (Activity.pairs target)) [A.type_ "button",A.class "ais-button"]) [H.text "Find request in Activity"]
linkView : String -> D.Link -> Html msg
linkView ident l = H.node "details" [A.class "ais-disclosure"]
    [H.node "summary" [] [H.text (l.consumerName ++ " · " ++ Ui.statusLabel l.linkStatus ++ " · link #" ++ l.linkUid)]
    ,note (l.linkedAt ++ " · " ++ l.providerLabel),metric "Request UUID" l.requestId,metric "Request record" ("i:" ++ l.requestUid),metric "Response UUID" l.responseId
    ,requestButton l
    ,form ident "setLinkStatus" [Admin.hidden "linkUid" l.linkUid,Admin.statusField l.linkStatus,Admin.submit "Save association status"]]

detailView : D.Detail -> Html msg
detailView d =
    let a = d.asset
        more = case d.nextLink of
            Just b -> [detailButton a.assetUid b "Older associations"]
            Nothing -> []
    in detailRegion True
        [H.div [A.class "ais-panel-heading"] [H.h2 [] [H.text (Maybe.withDefault "Unnamed asset" a.assetName)],Ui.status a.assetStatus]
        ,metric "Object UUID" a.assetId,metric "Record / version" (a.assetUid ++ " / " ++ String.fromInt a.assetVersion)
        ,H.div [A.class "ais-inspector-grid"] [metric "Media type" (value a.mediaType),metric "Recorded size (bytes)" a.sizeBytes,metric "Associations" a.linkCount,metric "Active associations" a.activeLinks]
        ,note ("Observed " ++ d.observedDetailAt ++ " · Created " ++ a.createdAt ++ " (" ++ d.detailTimeZone ++ ")")
        ,if a.eidRows/="1" then note "This UUID is shared by several records. The storage key has no database version component. Content access is withheld." else H.text ""
        ,accessControls a
        ,H.node "details" [A.class "ais-disclosure"] [H.node "summary" [] [H.text "Metadata"],metadataForm d]
        ,H.node "details" [A.class "ais-disclosure"] [H.node "summary" [] [H.text "Asset lifecycle"],note "Disabling or retiring updates this record only. Links and S3 object remain; previously issued URLs may still work. AI Server ownership checks operate by UUID.",form a.assetUid "setAssetStatus" [Admin.statusField a.assetStatus,Admin.submit "Save asset status"]]
        ,H.section [A.class "ais-credential-section"] ([H.h3 [] [H.text ("Lineage · showing " ++ String.fromInt (List.length d.lineage) ++ " of " ++ a.linkCount)],note "All recorded link statuses are included. Association edits do not change the asset or request. Structured requests have no authoritative asset FK path."] ++ List.map (linkView a.assetUid) d.lineage ++ [H.div [A.class "ais-inline"] (detailButton a.assetUid "0" "Reload first associations" :: more)])]

commitView : D.Commit -> Html msg
commitView c = detailRegion True [H.h2 [] [H.text "Change committed"],H.p [A.class "ais-feedback"] [H.text c.committedMessage],note "The inventory retains its previous snapshot until refreshed.",detailButton c.committedAsset "0" "Reopen saved record"]

accessError : String -> String -> Html msg
accessError code message = accessRegion [H.h3 [] [H.text "Storage access"],H.p [A.class "ais-feedback ais-error"] [H.text message],note code]
-- Do not embed active documents or arbitrary URLs; signed URLs come only from Native.
safeUrl : String -> Bool
safeUrl u = String.startsWith "https://" u || String.startsWith "http://" u
preview : D.Access -> List (Html msg)
preview r = case (r.previewKind,r.previewUrl) of
    (Just kind,Just url) ->
        if not (safeUrl url) then [] else
            case kind of
                "image" -> [H.node "img" [A.src url,A.attribute "alt" "Stored asset preview",A.attribute "loading" "lazy",A.attribute "referrerpolicy" "no-referrer",A.class "ais-asset-media"] []]
                "audio" -> [H.node "audio" [A.src url,A.attribute "controls" "",A.attribute "preload" "none",A.class "ais-asset-media"] []]
                "video" -> [H.node "video" [A.src url,A.attribute "controls" "",A.attribute "preload" "metadata",A.attribute "playsinline" "",A.class "ais-asset-media"] []]
                _ -> []
    _ -> []
accessView : D.Access -> Html msg
accessView r = accessRegion
    ([H.h3 [] [H.text "Object storage"],note r.accessMessage,metric "Asset record" r.accessAsset,metric "Check result" r.storageState,metric "Object size (bytes)" (value r.objectBytes)]
    ++ preview r
    ++ (case r.downloadUrl of
        Just url -> if safeUrl url then [H.a [A.href url,A.attribute "target" "_blank",A.attribute "rel" "noopener noreferrer",A.attribute "referrerpolicy" "no-referrer",A.class "ais-button"] [H.text "Open download link"]] else []
        Nothing -> [])
    ++ (case r.expiresSeconds of
        Just s -> [note ("Expires after " ++ String.fromInt s ++ " seconds. Reopen the record and request a fresh link if needed.")]
        Nothing -> [])
    ++ [H.div [A.class "ais-inline"] [detailButton r.accessAsset "0" "Reopen asset / clear link"]])
