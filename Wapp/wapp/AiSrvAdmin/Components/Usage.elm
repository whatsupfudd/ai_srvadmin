module AiSrvAdmin.Components.Usage exposing (openButton, wrap, content, errorContent, pricingButton, pricingView, commitView)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Domain.Usage as D
import AiSrvAdmin.Domain.Overview as O
import AiSrvAdmin.Domain.Admin as AD
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Components.Admin as Admin

note : String -> Html msg
note value = H.p [A.class "ais-note"] [H.text value]

openButton : String -> Html msg
openButton label = H.button (Mx.invokeWithSwap "#ais-workspace" "aisConsumption" [("period",Mx.strL "24h")] [A.class "ais-button",A.type_ "button"]) [H.text label]

refreshButton : O.Period -> String -> Bool -> Html msg
refreshButton p label selected = H.button
    (Mx.invokeWithSwap "#ais-consumption-content" "aisRefreshConsumption" [("period",Mx.strL (O.key p))] [A.class (if selected then "ais-primary" else "ais-button"),A.type_ "button",A.attribute "aria-pressed" (if selected then "true" else "false")]) [H.text label]

wrap : Bool -> List (Html msg) -> Html msg
wrap opening children =
    let
        region = H.section [A.id "ais-consumption-content",A.attribute "aria-live" "polite"] children
    in
    if opening then Ui.region [region] else region

errorContent : String -> String -> List (Html msg)
errorContent code msg = [H.h1 [] [H.text "Consumption unavailable"],H.p [A.class "ais-feedback ais-error",A.attribute "role" "alert"] [H.text msg],note code,openButton "Retry consumption"]

metric : String -> String -> D.Metric -> String -> Html msg
metric label unit m denominator = H.div [A.class "ais-usage-metric"]
    [note label,H.strong [] [H.text (case m.total of
        Nothing -> "—"
        Just v -> v ++ unit)],note (m.known ++ " / " ++ denominator ++ " requests with data")]

valueMetric : String -> String -> String -> Html msg
valueMetric label value caption = H.div [A.class "ais-usage-metric"] [note label,H.strong [] [H.text value],note caption]

section : String -> List (Html msg) -> Html msg
section label children = H.section [A.class "ais-usage-section"] (H.h2 [] [H.text label] :: children)

metricsGrid : List (Html msg) -> Html msg
metricsGrid = H.div [A.class "ais-usage-grid"]

costRow : D.Cost -> Html msg
costRow c = H.div [A.class "ais-usage-line"] [H.strong [] [H.text (c.costCurrency ++ " " ++ c.estimatedCost)],note (c.pricedRequests ++ " priced requests")]

providerRow : D.Provider -> Html msg
providerRow p = H.div [A.class "ais-usage-line"]
    [H.div [] [H.strong [] [H.text p.providerName],note (case p.basis of
        "snapshot" -> "Request snapshot"
        "current_function" -> "Current function mapping"
        _ -> "Unattributed")],H.div [] [H.text (p.invRequests ++ " invocations"),note (p.scRequests ++ " structured"),note ("Input: " ++ Maybe.withDefault "—" p.providerInput.total ++ " (" ++ p.providerInput.known ++ " known)"),note ("Output: " ++ Maybe.withDefault "—" p.providerOutput.total ++ " (" ++ p.providerOutput.known ++ " known)")]]

content : D.Consumption -> List (Html msg)
content c =
    let
        w = c.window
        n = c.counts
        m = c.metrics
        a = c.assets
    in
    [H.header [A.class "ais-heading"] [H.div [] [H.h1 [] [H.text "Consumption"],note "Recorded usage and configured token-price estimates"],refreshButton w.period "Refresh" False]
    ,H.div [A.class "ais-inline"] (List.map (\p -> refreshButton p (O.label p) (p==w.period)) O.periods)
    ,note (w.windowStart ++ " — " ++ w.asOf ++ " · UTC · legacy time zone: " ++ w.legacyTimeZone)
    ,section "Request coverage" [metricsGrid [valueMetric "Ordinary invocations" n.invocationRequests "Submission cohort",valueMetric "Structured requests" n.structuredRequests "Separate ledger",valueMetric "Usage records" n.usageRows ("of " ++ n.invocationRequests ++ " invocations")],note "No deduplicated cross-ledger total. Structured requests do not have a linked token usage record in the inspected schema."]
    ,section "Tokens" [metricsGrid [metric "Input tokens" "" m.inputTokens n.invocationRequests,metric "Cached input tokens" "" m.cachedTokens n.invocationRequests,metric "Output tokens" "" m.outputTokens n.invocationRequests],note "Only known token values are summed; cached input is a subset of input, not an additional token count."]
    ,section "Recorded elapsed time" [metricsGrid [metric "Mean time to first response" " ms" m.responseMs n.invocationRequests,metric "Mean structured completion time" " ms" m.structuredMs n.structuredRequests],note "Submission-to-recorded-response or completion, not provider-only latency. Negative durations are excluded."]
    ,section "Estimated token cost" ([note (n.unpricedRequests ++ " invocations have no calculable token estimate. All structured request costs are unknown here.")] ++ (if List.isEmpty c.costs then [note "No priced requests in this period."] else List.map costRow c.costs) ++ [note "Separate currencies; no exchange conversion. Estimates use configured rates effective on the UTC submission day. Not provider invoices, and non-token charges are excluded.",Ui.provisionButton "Open provisioning to configure capability pricing"])
    ,section "Associated assets" [metricsGrid [valueMetric "Unique assets" a.assetCount "Recorded associations",valueMetric "Stored bytes" a.assetBytes "Current metadata, each asset counted once",valueMetric "Association records" a.assetLinks "Includes repeated and inactive links"],note "Assets associated with responses to the selected invocation cohort, not storage billing or all assets created during the period."]
    ,section "Provider activity" (if List.isEmpty c.providers then [note "No activity in this period."] else List.map providerRow c.providers)
    ]

pricingButton : String -> String -> Html msg
pricingButton ident label = H.button (Mx.invokeWithSwap "#ais-provision-editor" "aisPricingEditor" [("id",Mx.strL ident)] [A.class "ais-tree-action",A.type_ "button"]) [H.text label]

priceVersion : D.PriceVersion -> Html msg
priceVersion v = H.article [A.class "ais-usage-price-version"]
    [H.h3 [] [H.text (v.effectiveDay ++ " UTC · " ++ (if v.mode=="unpriced" then "Unpriced" else v.currency))]
    ,if v.mode=="unpriced" then note "No estimate from this effective date until superseded." else H.p [] [H.text ("Input " ++ v.inputRate ++ " · cached " ++ v.cachedRate ++ " · output " ++ v.outputRate ++ " per million tokens")]
    ,note v.sourceNote]

rateForm : D.Pricing -> Bool -> Html msg
rateForm p unpriced = H.form (Mx.invokeWithSwap "#ais-provision-editor" "aisPricingSave" [] [A.class "ais-form ais-admin-form",A.attribute "method" "post"])
    ([Admin.hidden "id" p.capabilityId,Admin.hidden "mode" (if unpriced then "unpriced" else "token")
     ,H.label [A.class "ais-field"] [H.span [] [H.text "Effective UTC date"],H.input [A.name "effectiveDay",A.type_ "date",A.value p.todayUtc,A.attribute "required" ""] []]]
     ++ (if unpriced then List.map (\(k,v) -> Admin.hidden k v) [("currency","USD"),("inputRate","0"),("cachedRate","0"),("outputRate","0")] else
        [Admin.field "currency" "Currency code (3 uppercase letters)" "USD" 3 False
        ,Admin.field "inputRate" "Uncached input / million tokens" "" 22 False
        ,Admin.field "cachedRate" "Cached input / million tokens" "" 22 False
        ,Admin.field "outputRate" "Output / million tokens" "" 22 False])
     ++ [Admin.area "sourceNote" "Rate source / assumptions" "" 1000,Admin.submit (if unpriced then "Register unpriced interval" else "Register rate version")])

pricingView : D.Pricing -> Html msg
pricingView p = Admin.panel True
    [H.header [A.class "ais-admin-heading"] [note p.contextLabel,H.h2 [] [H.text "Capability pricing"]]
    ,note "Rates are per million tokens, not per request. Enter exact decimals (up to 12 whole and 9 fractional digits). For equal cached and uncached input charges, enter the same rate twice."
    ,note "Versions are append-only by effective UTC day. Backdated versions can change historical estimates; an existing day cannot be overwritten. Use a later date to supersede a rate."
    ,H.node "details" [A.class "ais-admin-disclosure",A.attribute "open" ""] [H.node "summary" [] [H.text "Register token rates"],rateForm p False]
    ,H.node "details" [A.class "ais-admin-disclosure"] [H.node "summary" [] [H.text "Stop estimating from a date"],rateForm p True]
    ,section "Rate history" (if List.isEmpty p.versions then [note "No configured rates."] else List.map priceVersion p.versions)]

commitView : AD.Commit -> Html msg
commitView c = Admin.panel True [H.h2 [] [H.text "Change committed"],H.p [A.class "ais-feedback",A.attribute "role" "status"] [H.text c.committedMessage],pricingButton c.committedId "Open pricing history",openButton "Open consumption"]
