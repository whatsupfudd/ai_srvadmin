module AiSrvAdmin.Domain.Usage exposing (..)

import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Overview as O
import AiSrvAdmin.Domain.Admin as Admin

type alias Metric = { known : String, total : Maybe String }
type alias Cost = { costCurrency : String, pricedRequests : String, estimatedCost : String }
type alias Provider = { providerName : String, basis : String, invRequests : String, scRequests : String, providerInput : Metric, providerOutput : Metric }
type alias Window = { period : O.Period, windowStart : String, asOf : String, legacyTimeZone : String }
type alias Counts = { invocationRequests : String, structuredRequests : String, usageRows : String, unpricedRequests : String }
type alias Metrics = { inputTokens : Metric, cachedTokens : Metric, outputTokens : Metric, responseMs : Metric, structuredMs : Metric }
type alias Assets = { assetCount : String, assetBytes : String, assetLinks : String }
type alias Consumption = { window : Window, counts : Counts, metrics : Metrics, assets : Assets, costs : List Cost, providers : List Provider }

metricDecoder : D.Decoder Metric
metricDecoder = D.map2 Metric (D.field "known" D.string) (D.field "total" (D.nullable D.string))

consumptionDecoder : D.Decoder Consumption
consumptionDecoder = D.map6 Consumption
    (D.map4 Window (D.field "period" O.periodDecoder) (D.field "windowStart" D.string) (D.field "asOf" D.string) (D.field "legacyTimeZone" D.string))
    (D.map4 Counts (D.field "invocationRequests" D.string) (D.field "structuredRequests" D.string) (D.field "usageRows" D.string) (D.field "unpricedRequests" D.string))
    (D.map5 Metrics (D.field "inputTokens" metricDecoder) (D.field "cachedTokens" metricDecoder) (D.field "outputTokens" metricDecoder) (D.field "responseMs" metricDecoder) (D.field "structuredMs" metricDecoder))
    (D.map3 Assets (D.field "assetCount" D.string) (D.field "assetBytes" D.string) (D.field "assetLinks" D.string))
    (D.field "costs" (D.list (D.map3 Cost (D.field "costCurrency" D.string) (D.field "pricedRequests" D.string) (D.field "estimatedCost" D.string))))
    (D.field "providers" (D.list (D.map6 Provider (D.field "providerName" D.string) (D.field "basis" D.string) (D.field "invRequests" D.string) (D.field "scRequests" D.string) (D.field "providerInput" metricDecoder) (D.field "providerOutput" metricDecoder))))

type alias PriceVersion = { effectiveDay : String, mode : String, currency : String, inputRate : String, cachedRate : String, outputRate : String, sourceNote : String }
type alias Pricing = { capabilityId : String, contextLabel : String, todayUtc : String, versions : List PriceVersion }

pricingDecoder : D.Decoder Pricing
pricingDecoder = D.map4 Pricing (D.field "capabilityId" D.string) (D.field "contextLabel" D.string) (D.field "todayUtc" D.string)
    (D.field "versions" (D.list (D.map7 PriceVersion (D.field "effectiveDay" D.string) (D.field "mode" D.string) (D.field "currency" D.string) (D.field "inputRate" D.string) (D.field "cachedRate" D.string) (D.field "outputRate" D.string) (D.field "sourceNote" D.string))))

priceCommandDecoder : D.Decoder E.Value
priceCommandDecoder = List.foldr (\name acc -> D.map2 (::) (Admin.stringField name) acc) (D.succeed [])
    ["id","effectiveDay","mode","currency","inputRate","cachedRate","outputRate","sourceNote"] |> D.map E.object
