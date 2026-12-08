module AiSrvAdmin.Components.Overview exposing (openButton, wrap, content, errorContent)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Components.Activity as Activity
import AiSrvAdmin.Domain.Activity as AD
import AiSrvAdmin.Domain.Overview as O

openButton : String -> Html msg
openButton title = H.button
    (Mx.invokeWithSwap "#ais-workspace" "aisOverview" [("period", Mx.strL (O.key O.LastDay))]
        [ A.type_ "button", A.class "ais-button", A.attribute "data-ais-overview-nav" "" ])
    [ H.text title ]

refreshButton : O.Period -> String -> Bool -> Bool -> Html msg
refreshButton p title selected periodChoice = H.button
    (Mx.invokeWithSwap "#ais-overview-content" "aisRefreshOverview" [("period", Mx.strL (O.key p))]
        ([ A.type_ "button", A.class (if selected then "ais-button ais-period-active" else "ais-button") ] ++
            (if periodChoice then [ A.attribute "aria-pressed" (if selected then "true" else "false") ] else [])))
    [ H.text title ]

wrap : Bool -> Html msg -> Html msg
wrap opening children = if opening then Ui.region [ children ] else children

region : List (Html msg) -> Html msg
region children = H.div [ A.id "ais-overview-content", A.class "ais-overview" ] children

errorContent : String -> String -> Html msg
errorContent code message = region
    [ H.header [ A.class "ais-heading" ] [ H.h1 [] [ H.text "Overview" ], refreshButton O.LastDay "Retry · 24h" False False ]
    , H.div [ A.class "ais-periods", A.attribute "role" "group", A.attribute "aria-label" "Retry with activity period" ]
        (List.map (\p -> refreshButton p (O.key p) False True) O.periods)
    , H.p [ A.class "ais-feedback ais-error", A.attribute "role" "alert" ] [ H.text message ]
    , H.p [ A.class "ais-note" ] [ H.text code ] ]

metric : String -> String -> String -> Html msg
metric label value note = H.div [ A.class "ais-overview-metric" ]
    [ H.span [ A.class "ais-note" ] [ H.text label ], H.strong [] [ H.text value ], H.span [ A.class "ais-note" ] [ H.text note ] ]

stat : String -> String -> String -> Html msg
stat tone label value = H.li [ A.class ("ais-stat " ++ tone) ]
    [ H.span [] [ H.text label ], H.strong [] [ H.text value ] ]

percent : Maybe String -> String
percent value = Maybe.map (\s -> s ++ "%") value |> Maybe.withDefault "—"

ledgerPanel : String -> String -> String -> Maybe String -> String -> List (Html msg) -> Html msg
ledgerPanel color label total rate rateLabel statuses = H.article [ A.class ("ais-ledger " ++ color) ]
    [ H.h2 [] [ H.text label ]
    , H.div [ A.class "ais-ledger-head" ]
        [ H.div [] [ H.strong [ A.class "ais-big-number" ] [ H.text total ], H.p [ A.class "ais-note" ] [ H.text "Requests submitted" ] ]
        , H.div [ A.class "ais-rate" ] [ H.strong [] [ H.text (percent rate) ], H.p [ A.class "ais-note" ] [ H.text rateLabel ] ] ]
    , H.ul [ A.class "ais-stat-list" ] statuses ]

ledgerViews : O.Overview -> Html msg
ledgerViews overview =
    let
        i = overview.invocations
        s = overview.structured
    in
    H.div [ A.class "ais-ledgers" ]
        [ ledgerPanel "ais-inv-ledger" "Invocations" i.invTotal i.invSuccessPct "Response share of known terminal outcomes"
            [ stat "ais-good" "Response recorded" i.invResponses, stat "ais-bad" "Error" i.invErrors
            , stat "ais-warn" "Timeout" i.invTimeouts, stat "" "Unresolved" i.invUnresolved ]
        , ledgerPanel "ais-sc-ledger" "Structured requests" s.scTotal s.scSuccessPct "Completed share of completed + failed"
            [ stat "ais-good" "Completed" s.scCompleted, stat "ais-bad" "Failed" s.scFailed
            , stat "" "Recorded running" s.scRunning, stat "ais-warn" "Deadline passed" s.scOverdue
            , stat "ais-warn" "Unknown outcome" s.scUnknown ] ]

asFloat : String -> Float
asFloat value = Maybe.withDefault 0 (String.toFloat value)

-- All geometry is calculated on the server. Browser only paints CSS bars.
bar : Float -> String -> String -> Html msg
bar maxValue color value = H.div
    [ A.class ("ais-overview-bar " ++ color)
    , A.attribute "style" ("height:" ++ String.fromFloat (100 * asFloat value / maxValue) ++ "%") ] []

compactTime : O.Period -> String -> String
compactTime p timestamp =
    case p of
        O.LastHour -> String.slice 11 16 timestamp
        O.LastDay -> String.slice 11 16 timestamp
        _ -> String.slice 5 10 timestamp

bucketView : O.Period -> Float -> O.Bucket -> Html msg
bucketView period maxValue bucket = H.div
    [ A.class "ais-bucket", A.attribute "title" (bucket.bucketStart ++ " — " ++ bucket.bucketEnd ++ ": " ++ bucket.bucketInvocations ++ " invocations / " ++ bucket.bucketStructured ++ " structured") ]
    [ H.div [ A.class "ais-bucket-bars" ] [ bar maxValue "ais-bar-inv" bucket.bucketInvocations, bar maxValue "ais-bar-sc" bucket.bucketStructured ]
    , H.span [ A.class "ais-bucket-label" ] [ H.text (compactTime period bucket.bucketStart) ] ]

headerCell : String -> Html msg
headerCell label = H.th [ A.attribute "scope" "col" ] [ H.text label ]

cell : String -> Html msg
cell value = H.td [] [ H.text value ]

bucketTable : List O.Bucket -> Html msg
bucketTable buckets = H.node "details" [ A.class "ais-disclosure" ]
    [ H.node "summary" [] [ H.text "View exact interval counts (UTC)" ]
    , H.div [ A.class "ais-overview-table-scroll" ]
        [ H.table [ A.class "ais-overview-table" ]
            [ H.thead [] [ H.tr [] (List.map headerCell ["From (inclusive)", "To (exclusive)", "Invocations", "Structured"]) ]
            , H.tbody [] (List.map (\b -> H.tr [] (List.map cell [b.bucketStart,b.bucketEnd,b.bucketInvocations,b.bucketStructured])) buckets) ] ] ]

chart : O.Overview -> Html msg
chart overview =
    let
        peak = List.concatMap (\b -> [b.bucketInvocations, b.bucketStructured]) overview.buckets |> List.sortBy (\v -> (String.length v, v)) |> List.reverse |> List.head |> Maybe.withDefault "0"
        maxValue = max 1 (asFloat peak)
        noActivity = List.all (\b -> b.bucketInvocations == "0" && b.bucketStructured == "0") overview.buckets
    in
    H.section [ A.class "ais-overview-panel" ]
        [ H.div [ A.class "ais-panel-heading" ]
            [ H.div [] [ H.h2 [] [ H.text "Request activity" ], H.p [ A.class "ais-note" ] [ H.text ("Submission time · UTC · scale 0–" ++ peak) ] ]
            , H.div [ A.class "ais-chart-key" ] [ H.span [ A.class "ais-key-inv" ] [ H.text "Invocations" ], H.span [ A.class "ais-key-sc" ] [ H.text "Structured" ] ] ]
        , if noActivity then H.p [ A.class "ais-empty" ] [ H.text "No requests submitted in this period." ] else
            H.div [ A.class "ais-overview-chart-scroll" ]
                [ H.div [ A.class "ais-overview-chart", A.attribute "aria-hidden" "true", A.attribute "style" ("--ais-slots:" ++ String.fromInt (List.length overview.buckets)) ]
                    (List.map (bucketView overview.period maxValue) overview.buckets) ]
        , bucketTable overview.buckets ]

basisLabel : String -> String
basisLabel basis =
    case basis of
        "snapshot" -> "Request snapshot"
        "current_function" -> "Current function mapping"
        _ -> "No attribution"

providerRow : O.ProviderActivity -> Html msg
providerRow row = H.tr []
    [ H.th [ A.attribute "scope" "row" ] [ H.text row.provider, H.p [ A.class "ais-note" ] [ H.text (basisLabel row.basis) ] ]
    , cell row.providerInvocations, cell row.providerStructured ]

providerPanel : List O.ProviderActivity -> Html msg
providerPanel rows = H.section [ A.class "ais-overview-panel" ]
    [ H.div [ A.class "ais-panel-heading" ] [ H.h2 [] [ H.text "Provider activity" ], Ui.provisionButton "Provisioning" ]
    , if List.isEmpty rows then H.p [ A.class "ais-empty" ] [ H.text "No provider activity in this period." ] else
        H.div [ A.class "ais-overview-table-scroll" ]
            [ H.table [ A.class "ais-overview-table ais-provider-table" ]
                [ H.thead [] [ H.tr [] (List.map headerCell ["Provider / attribution", "Invocations", "Structured"]) ]
                , H.tbody [] (List.map providerRow rows) ] ]
    , H.p [ A.class "ais-note" ] [ H.text "Snapshot names preserve recorded history. Current function mappings are a present-day association, not historical provenance." ] ]

inventoryPanel : O.Inventory -> Html msg
inventoryPanel i = H.section [ A.class "ais-overview-panel" ]
    [ H.div [ A.class "ais-panel-heading" ] [ H.h2 [] [ H.text "Resource catalogue" ], Ui.provisionButton "Provisioning" ]
    , H.div [ A.class "ais-inventory-grid" ]
        [ inventoryItem "Enabled providers" i.providersEnabled
        , inventoryItem "Enabled models" i.modelsEnabled
        , inventoryItem "Enabled deployments" i.deploymentsEnabled
        , inventoryItem "Enabled consumers" i.consumersEnabled
        , inventoryItem "Enabled grants" i.grantsEnabled
        , inventoryItem "Catalogue-eligible grants" i.grantsEligible ]
    , H.p [ A.class "ais-note" ] [ H.text "Enabled and eligible are configuration states, not live provider health." ] ]

inventoryItem : String -> String -> Html msg
inventoryItem label value = H.div [ A.class "ais-inventory-item" ]
    [ H.strong [] [ H.text value ], H.span [ A.class "ais-note" ] [ H.text label ] ]

attentionPanel : O.Overview -> Html msg
attentionPanel overview =
    let
        o = overview.outstanding
        i = overview.inventory
    in
    H.section [ A.class "ais-overview-panel" ]
        [ H.div [ A.class "ais-panel-heading" ] [ H.h2 [] [ H.text "Attention" ], H.span [ A.class "ais-note" ] [ H.text "All recorded history / current configuration" ] ]
        , H.div [ A.class "ais-attention-grid" ]
            [ metric "Unresolved invocations" o.invOutstanding "No response, error or timeout recorded"
            , metric "Structured · recorded running" o.scRecordedRunning "Deadline not passed"
            , metric "Structured · overdue" o.scDeadlinePassed "Still recorded running; deadline passed"
            , metric "Enabled grants not eligible" i.grantsIneligible "Configuration prevents catalogue eligibility"
            , metric "Provider accounts to review" i.accountsCredentialIssues "Enabled accounts with unsupported auth or unusable credential configuration" ]
        , H.div [ A.class "ais-panel-heading ais-attention-note" ] [ H.p [ A.class "ais-note" ] [ H.text "Outstanding is not a live queue size. No health probe or inference is run by this view." ], H.div [ A.class "ais-attention-links" ] [ Activity.openWith { activityDefault | period = "all", ledger = "invocation", outcome = "unresolved" } "Unresolved requests", Activity.openWith { activityDefault | period = "all", ledger = "structured", outcome = "overdue" } "Overdue requests", Ui.provisionButton "Provisioning" ] ] ]

content : O.Overview -> Html msg
content overview = region
    [ H.header [ A.class "ais-heading ais-overview-heading" ]
        [ H.div [] [ H.h1 [] [ H.text "Overview" ], H.p [ A.class "ais-note" ] [ H.text ("Observed activity · " ++ O.label overview.period) ] ]
        , H.div [ A.class "ais-inline" ] [ Activity.openWith { activityDefault | period = O.key overview.period } "Explore activity", refreshButton overview.period "Refresh" False False ] ]
    , H.div [ A.class "ais-overview-toolbar" ]
        [ H.div [ A.class "ais-periods", A.attribute "role" "group", A.attribute "aria-label" "Activity period" ]
            (List.map (\p -> refreshButton p (O.key p) (p == overview.period) True) O.periods)
        , H.p [ A.class "ais-note ais-as-of" ] [ H.text ("As of " ++ String.left 19 overview.asOf ++ " UTC") ] ]
    , ledgerViews overview
    , chart overview
    , attentionPanel overview
    , H.div [ A.class "ais-overview-columns" ] [ providerPanel overview.providers, inventoryPanel overview.inventory ]
    , H.node "details" [ A.class "ais-disclosure ais-overview-method" ]
        [ H.node "summary" [] [ H.text "How to read these numbers" ]
        , H.p [] [ H.text ("Submission window: " ++ overview.windowStart ++ " (inclusive) to " ++ overview.asOf ++ " (exclusive). Legacy timestamps interpreted in database session time zone: " ++ overview.legacyTimeZone ++ ". Confirm all AI Server writers use the same zone.") ]
        , H.p [] [ H.text "Invocations and structured requests are separate ledgers; no combined total or cross-ledger success rate is implied. Outcomes are observed as of this read, not restricted to the submission interval." ]
        , H.p [] [ H.text "A recorded response takes precedence over error/timeout evidence. Without a response, the latest error/timeout is used; other execution markers do not establish completion. Unknown and unresolved outcomes are excluded from terminal success shares. A dash means there is no known terminal denominator." ]
        , H.p [] [ H.text "Detailed tokens, generation times, asset sizes, pricing and comparative analysis are developed in the consumption and analysis workstreams." ] ] ]


activityDefault : AD.Query
activityDefault = AD.defaultQuery
