module AiSrvAdmin.Components.Activity exposing (openButton, openWith, wrap, pageView, detailView, errorPage, errorDetail)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Domain.Activity as D

import AiSrvAdmin.Components.Asset as Asset

queryParams q = List.map (\(k,v) -> (k,Mx.strL v)) (D.pairs q)

openWith : D.Query -> String -> Html msg
openWith q label = H.button (Mx.invokeWithSwap "#ais-workspace" "aisActivity" (queryParams q) [A.type_ "button", A.class "ais-button"]) [H.text label]

openButton : String -> Html msg
openButton = openWith D.defaultQuery

pageButton : D.Query -> String -> Html msg
pageButton q label = H.button (Mx.invokeWithSwap "#ais-activity-content" "aisActivityPage" (queryParams q) [A.type_ "button", A.class "ais-button"]) [H.text label]

wrap : Bool -> Html msg -> Html msg
wrap opening node = if opening then Ui.region [node] else node

region : List (Html msg) -> Html msg
region children = H.div [A.id "ais-activity-content", A.class "ais-activity"] children

detailRegion : Bool -> List (Html msg) -> Html msg
detailRegion inspected children = H.section ([A.id "ais-activity-detail", A.class "ais-overview-panel ais-inspector", A.attribute "aria-live" "polite"] ++ (if inspected then [A.attribute "data-ais-inspected" "",A.attribute "tabindex" "-1"] else [])) children

selectField : String -> String -> String -> List (String,String) -> Html msg
selectField name title selected choices = H.label [A.class "ais-field"]
    [ H.span [] [H.text title], H.select [A.name name] (List.map (\(v,l) -> H.option [A.value v,A.selected (v==selected)] [H.text l]) choices) ]

outcomeLabel : String -> String
outcomeLabel s = case s of
    "response" -> "Response recorded"
    "completed" -> "Completed"
    "error" -> "Error"
    "failed" -> "Failed"
    "timeout" -> "Timeout"
    "unresolved" -> "Unresolved"
    "running" -> "Recorded running"
    "overdue" -> "Deadline passed"
    "unknown" -> "Unknown"
    _ -> s

ledgerLabel : String -> String
ledgerLabel l = if l=="invocation" then "Invocation" else if l=="structured" then "Structured" else l

basisLabel : String -> String
basisLabel b = case b of
    "snapshot" -> "Request snapshot"
    "current_function" -> "Current function mapping"
    _ -> "No attribution"

filters : D.Query -> Html msg
filters q = H.form (Mx.invokeWithSwap "#ais-activity-content" "aisActivityFilter" [] [A.class "ais-activity-filter",A.attribute "method" "post"])
    [ selectField "period" "Submitted" q.period [("1h","Last hour"),("24h","Last 24 hours"),("7d","Last 7 days"),("30d","Last 30 days"),("all","All history")]
    , selectField "ledger" "Ledger" q.ledger [("all","Both ledgers"),("invocation","Invocations"),("structured","Structured requests")]
    , selectField "outcome" "Outcome" q.outcome (("all","All outcomes") :: List.map (\s -> (s,outcomeLabel s)) ["response","error","timeout","unresolved","completed","failed","running","overdue","unknown"])
    , H.label [A.class "ais-field ais-search-field"] [H.span [] [H.text "Search"],H.input [A.name "search",A.type_ "text",A.value q.search,A.attribute "maxlength" "200",A.placeholder "UUID, provider, consumer, model…"] []]
    , H.button [A.type_ "submit",A.class "ais-primary"] [H.text "Apply filters"] ]

outcomeBadge : String -> Html msg
outcomeBadge s = H.span [A.class ("ais-outcome " ++ (if List.member s ["response","completed"] then "ais-good" else if List.member s ["error","failed"] then "ais-bad" else if List.member s ["timeout","overdue","unknown"] then "ais-warn" else ""))] [H.text (outcomeLabel s)]

inspectButton : D.Entry -> Html msg
inspectButton e = H.button (Mx.invokeWithSwap "#ais-activity-detail" "aisRequestDetail" [("entryKey",Mx.strL e.entryKey)] [A.type_ "button",A.class "ais-button",A.attribute "aria-label" ("Inspect request " ++ e.requestId)]) [H.text "Inspect"]

rowView : D.Entry -> Html msg
rowView e = H.article [A.class "ais-activity-row"]
    [ H.div [A.class "ais-activity-row-main"]
        [ H.div [A.class "ais-inline"] [H.span [A.class "ais-ledger-tag"] [H.text (ledgerLabel e.ledgerKind)],outcomeBadge e.outcomeName]
        , H.h3 [] [H.text (e.providerName ++ " / " ++ e.operationName)]
        , H.p [A.class "ais-note"] [H.text (e.consumerName ++ " · " ++ e.modelName)]
        , H.p [A.class "ais-note"] [H.text (e.submitted ++ " · " ++ basisLabel e.attribution)]
        , H.p [A.class "ais-id"] [H.text e.requestId] ]
    , inspectButton e ]

pageView : D.Page -> Html msg
pageView p =
    let
        q = p.query
        reset = { q | cursorTime = "", cursorKey = "" }
        next = case List.reverse p.entries |> List.head of
            Just e -> if p.hasMore then [pageButton { q | cursorTime = e.submitted, cursorKey = e.entryKey } "Older requests"] else []
            Nothing -> []
    in
    region
        [ H.header [A.class "ais-heading"] [H.div [] [H.h1 [] [H.text "Activity"],H.p [A.class "ais-note"] [H.text "Explore recorded requests and their results."]],pageButton reset "Refresh newest"]
        , filters q
        , H.p [A.class "ais-note"] [H.text ("Showing " ++ String.fromInt (List.length p.entries) ++ " records · observed " ++ p.asOf ++ " · separate ledgers, no deduplication")]
        , H.div [A.class "ais-activity-columns"]
            [ H.div [A.class "ais-activity-list"]
                ((if List.isEmpty p.entries then [H.p [A.class "ais-empty"] [H.text "No matching requests. Broaden the filters or refresh."]] else List.map rowView p.entries)
                ++ [H.div [A.class "ais-inline ais-page-controls"] ((if String.isEmpty q.cursorKey then [] else [pageButton reset "Back to newest"]) ++ next)])
            , detailRegion False [H.h2 [] [H.text "Request inspector"],H.p [A.class "ais-note"] [H.text "Select Inspect on a request to view its recorded parameters, lifecycle, responses and linked assets."]] ] ]

errorPage : String -> String -> Html msg
errorPage code msg = region [H.h1 [] [H.text "Activity"],H.p [A.class "ais-feedback ais-error",A.attribute "role" "alert"] [H.text msg],H.p [A.class "ais-note"] [H.text code],filters D.defaultQuery]

errorDetail : String -> String -> Html msg
errorDetail code msg = detailRegion True [H.h2 [] [H.text "Request inspector"],H.p [A.class "ais-feedback ais-error",A.attribute "role" "alert"] [H.text msg],H.p [A.class "ais-note"] [H.text code]]

field : String -> String -> Html msg
field label value = H.div [A.class "ais-inspector-field"] [H.span [A.class "ais-note"] [H.text label],H.strong [] [H.text value]]

missing : Maybe String -> String
missing = Maybe.withDefault "Not recorded"

preview : String -> D.Preview -> Html msg
preview title p = H.node "details" [A.class "ais-disclosure ais-payload"]
    [ H.node "summary" [] [H.text title]
    , H.p [A.class "ais-note"] [H.text (case p.originalChars of
        Nothing -> "Not recorded"
        Just n -> n ++ " characters" ++ (if p.omitted then " · binary/base64 content omitted" else if p.truncated then " · preview truncated" else ""))]
    , case p.previewText of
        Nothing -> H.text ""
        Just t -> H.pre [] [H.text t] ]

eventLabel : Int -> String
eventLabel k = case k of
    1 -> "Kind 1 · submission/completion marker"
    2 -> "Kind 2 · reply marker"
    3 -> "Kind 3 · replay"
    4 -> "Kind 4 · timeout"
    5 -> "Kind 5 · error"
    _ -> "Kind " ++ String.fromInt k

eventView : D.Event -> Html msg
eventView e = H.li [A.class "ais-event"]
    [ H.strong [] [H.text (eventLabel e.eventKind)],H.p [A.class "ais-note"] [H.text e.eventTime]
    , H.p [] [H.text (Maybe.withDefault "" e.eventNote ++ (if e.noteTruncated then " … [truncated]" else ""))] ]

responseLabel : Int -> String
responseLabel k = case k of
    1 -> "Plain text"
    2 -> "JSON"
    3 -> "Base64"
    4 -> "Markdown"
    5 -> "Asset reference"
    _ -> "Kind " ++ String.fromInt k

responseView : D.Response -> Html msg
responseView r = H.div [A.class "ais-response"]
    [ H.h3 [] [H.text (responseLabel r.responseKind)], H.p [A.class "ais-note"] [H.text r.responseTime],H.p [A.class "ais-id"] [H.text r.responseId],preview "Content preview" r.responsePreview ]

assetView : D.AssetLink -> Html msg
assetView a = H.div [A.class "ais-response"]
    [ H.h3 [] [H.text (Maybe.withDefault "Unnamed asset" a.assetName)],H.p [A.class "ais-note"] [H.text (missing a.mediaType ++ " · " ++ a.sizeBytes ++ " bytes")]
    , H.p [A.class "ais-id"] [H.text a.assetId],field "Linked response" a.linkedResponseId
    , H.p [A.class "ais-note"] [H.text ("Asset: " ++ Ui.statusLabel a.assetStatus ++ " · link: " ++ Ui.statusLabel a.linkStatus)], Asset.focusButton a.assetUid "Explore asset" ]

countLabel : String -> List a -> String -> String
countLabel label rows total = label ++ " · showing " ++ String.fromInt (List.length rows) ++ " of " ++ total

usageView : Maybe D.Usage -> Html msg
usageView u = case u of
    Nothing -> H.p [A.class "ais-note"] [H.text "No providerusage row recorded for this invocation (not zero usage)."]
    Just x -> H.div [A.class "ais-inspector-grid"] [field "Input tokens" (missing x.inputTokens),field "Output tokens" (missing x.outputTokens),field "Cached input tokens" (missing x.cachedInputTokens),field "Provider request ID" (missing x.providerRequestId)]

detailView : D.Detail -> Html msg
detailView d = detailRegion True
    ([ H.div [A.class "ais-panel-heading"] [H.h2 [] [H.text "Request inspector"],outcomeBadge d.entry.outcomeName]
     , H.h3 [] [H.text (d.entry.providerName ++ " / " ++ d.entry.operationName)]
     , H.p [A.class "ais-id"] [H.text d.entry.requestId]
     , H.div [A.class "ais-inspector-grid"]
        [field "Ledger" (ledgerLabel d.entry.ledgerKind),field "Consumer (current name)" d.entry.consumerName,field "Model (snapshot)" d.entry.modelName,field "Provider attribution" (basisLabel d.entry.attribution),field "Submitted UTC" d.entry.submitted,field "Observed UTC" d.observedAt,field "Grant internal reference" (missing d.grantRef),field (if d.entry.ledgerKind=="structured" then "Time to recorded settlement" else "Time to first response") (Maybe.map (\x -> x ++ " ms") d.elapsedMs |> missing)]
     , preview "Request parameters / body" d.requestPreview,preview "Recorded resource snapshot" d.snapshotPreview ]
    ++ (if d.entry.ledgerKind=="structured" then
        [ H.div [A.class "ais-inspector-grid"] [field "Deadline" (missing d.deadline),field "Settled at" (missing d.settledAt),field "Failure code" (missing d.failureCode)]
        , preview "Structured result" d.structuredResult
        , H.p [A.class "ais-note"] [H.text "The structured ledger has no authoritative link to ordinary invocation events, usage or assets."] ]
        else
        [ H.node "details" [A.class "ais-disclosure",A.attribute "open" ""] [H.node "summary" [] [H.text (countLabel "Execution timeline" d.events d.eventCount)],H.ul [A.class "ais-events"] (List.map eventView d.events)]
        , H.node "details" [A.class "ais-disclosure",A.attribute "open" ""] (H.node "summary" [] [H.text (countLabel "Responses" d.responses d.responseCount)] :: List.map responseView d.responses)
        , H.node "details" [A.class "ais-disclosure"] (H.node "summary" [] [H.text (countLabel "Asset associations" d.assetLinks d.assetLinkCount)] :: List.map assetView d.assetLinks)
        , H.node "details" [A.class "ais-disclosure"] [H.node "summary" [] [H.text "Recorded provider usage"],usageView d.usage] ])
    ++ [H.p [A.class "ais-note"] [H.text ("Elapsed time is not provider-only latency. Legacy timestamps interpreted in " ++ d.timeZone ++ ". Payloads are escaped text previews; no replay or download is triggered.")]])
