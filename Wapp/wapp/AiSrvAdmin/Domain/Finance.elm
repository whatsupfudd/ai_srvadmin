module AiSrvAdmin.Domain.Finance exposing (..)

import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Admin as Admin
import AiSrvAdmin.Domain.Catalogue as C
import AiSrvAdmin.Domain.Overview as O

type alias Query = { period : O.Period, dimension : String, budgetMonth : String }
queryDecoder : D.Decoder Query
queryDecoder = D.map3 Query (D.field "period" O.periodDecoder) (D.field "dimension" D.string) (D.field "budgetMonth" D.string)
encodeQuery : Query -> E.Value
encodeQuery q = E.object [("period",E.string (O.key q.period)),("dimension",E.string q.dimension),("budgetMonth",E.string q.budgetMonth)]

type alias Cost = { currency : String, priced : String, amount : String }
costDecoder : D.Decoder Cost
costDecoder = D.map3 Cost (D.field "currency" D.string) (D.field "priced" D.string) (D.field "amount" D.string)

type alias Counts = { invocations : String, structured : String, unpriced : String }
countsDecoder : D.Decoder Counts
countsDecoder = D.map3 Counts (D.field "invocations" D.string) (D.field "structured" D.string) (D.field "unpriced" D.string)

type alias AllocationIdentity = { groupId : String, label : String, basis : String }
type alias Measurements = { inputKnown : String, inputTotal : Maybe String, outputKnown : String, outputTotal : Maybe String, elapsedKnown : String, elapsedMeanMs : Maybe String }
type alias Allocation = { identity : AllocationIdentity, counts : Counts, measurements : Measurements, costs : List Cost }
maybeText : String -> D.Decoder (Maybe String)
maybeText name = D.field name (D.nullable D.string)
allocationDecoder : D.Decoder Allocation
allocationDecoder = D.map4 Allocation
    (D.map3 AllocationIdentity (D.field "groupId" D.string) (D.field "label" D.string) (D.field "basis" D.string))
    countsDecoder
    (D.map6 Measurements (D.field "inputKnown" D.string) (maybeText "inputTotal") (D.field "outputKnown" D.string) (maybeText "outputTotal") (D.field "elapsedKnown" D.string) (maybeText "elapsedMeanMs"))
    (D.field "costs" (D.list costDecoder))

type alias Trend = { bucketStart : String, counts : Counts, costs : List Cost }
trendDecoder : D.Decoder Trend
trendDecoder = D.map3 Trend (D.field "bucketStart" D.string) countsDecoder (D.field "costs" (D.list costDecoder))

type alias BudgetConfig = { budgetId : String, scopeId : String, scopeLabel : String, currency : String, ceiling : String, warningPercent : Int, status : Int, note : String }
type alias BudgetObservation = { used : Maybe String, usedPercent : Maybe String, budgetState : String, sameCurrency : String, otherCurrency : String }
type alias Budget = { config : BudgetConfig, observation : BudgetObservation, counts : Counts }
budgetDecoder : D.Decoder Budget
budgetDecoder = D.map3 Budget
    (D.map8 BudgetConfig (D.field "budgetId" D.string) (D.field "scopeId" D.string) (D.field "scopeLabel" D.string) (D.field "currency" D.string) (D.field "ceiling" D.string) (D.field "warningPercent" D.int) (D.field "status" D.int) (D.field "note" D.string))
    (D.map5 BudgetObservation (maybeText "used") (maybeText "usedPercent") (D.field "budgetState" D.string) (D.field "sameCurrency" D.string) (D.field "otherCurrency" D.string))
    countsDecoder

type alias Consumer = { id : String, name : String, status : Int }
consumerDecoder : D.Decoder Consumer
consumerDecoder = D.map3 Consumer (D.field "id" D.string) (D.field "name" D.string) (D.field "status" D.int)

type alias Sample = { entryKey : String, requestId : String, label : String, currency : String, amount : String }
sampleDecoder : D.Decoder Sample
sampleDecoder = D.map5 Sample (D.field "entryKey" D.string) (D.field "requestId" D.string) (D.field "label" D.string) (D.field "currency" D.string) (D.field "amount" D.string)

type alias Leader = { groupId : String, label : String, basis : String, currency : String, priced : String, amount : String, sharePercent : Maybe String }
leaderDecoder : D.Decoder Leader
leaderDecoder = D.map7 Leader (D.field "groupId" D.string) (D.field "label" D.string) (D.field "basis" D.string) (D.field "currency" D.string) (D.field "priced" D.string) (D.field "amount" D.string) (maybeText "sharePercent")

type alias Evidence = { samples : List Sample, leaders : List Leader }
evidenceDecoder : D.Decoder Evidence
evidenceDecoder = D.map2 Evidence (D.field "samples" (D.list sampleDecoder)) (D.field "leaders" (D.list leaderDecoder))

type alias Window = { query : Query, windowStart : String, asOf : String, legacyTimeZone : String }
type alias Finance = { window : Window, counts : Counts, costs : List Cost, allocations : List Allocation, trend : List Trend, budgets : List Budget, consumers : List Consumer, evidence : Evidence }
financeDecoder : D.Decoder Finance
financeDecoder = D.map8 Finance
    (D.map4 Window queryDecoder (D.field "windowStart" D.string) (D.field "asOf" D.string) (D.field "legacyTimeZone" D.string)) countsDecoder
    (D.field "costs" (D.list costDecoder)) (D.field "allocations" (D.list allocationDecoder)) (D.field "trend" (D.list trendDecoder))
    (D.field "budgets" (D.list budgetDecoder)) (D.field "consumers" (D.list consumerDecoder)) evidenceDecoder

type alias BasisIdentity = { entryKey : String, requestId : String, consumer : String, provider : String, providerBasis : String, model : String, deployment : String, capability : String }
type alias BasisUsage = { submitted : String, asOf : String, input : Maybe String, cached : Maybe String, output : Maybe String }
type alias Rate = { rateDay : Maybe String, rateMode : Maybe String, currency : Maybe String, inputRate : Maybe String, cachedRate : Maybe String, outputRate : Maybe String, source : Maybe String }
type alias Basis = { identity : BasisIdentity, usage : BasisUsage, rate : Rate, amount : Maybe String, reason : String }
basisDecoder : D.Decoder Basis
basisDecoder = D.map5 Basis
    (D.map8 BasisIdentity (D.field "entryKey" D.string) (D.field "requestId" D.string) (D.field "consumer" D.string) (D.field "provider" D.string) (D.field "providerBasis" D.string) (D.field "model" D.string) (D.field "deployment" D.string) (D.field "capability" D.string))
    (D.map5 BasisUsage (D.field "submitted" D.string) (D.field "asOf" D.string) (maybeText "input") (maybeText "cached") (maybeText "output"))
    (D.map7 Rate (maybeText "rateDay") (maybeText "rateMode") (maybeText "currency") (maybeText "inputRate") (maybeText "cachedRate") (maybeText "outputRate") (maybeText "source"))
    (maybeText "amount") (D.field "reason" D.string)

type alias Simulation = { currency : String, baseline : String, alternative : String, difference : String }
simulationDecoder : D.Decoder Simulation
simulationDecoder = D.map4 Simulation (D.field "currency" D.string) (D.field "baseline" D.string) (D.field "alternative" D.string) (D.field "difference" D.string)

stringFields : List String -> D.Decoder (List (String,E.Value))
stringFields names = List.foldr (\name acc -> D.map2 (::) (Admin.stringField name) acc) (D.succeed []) names

budgetCommandDecoder : D.Decoder E.Value
budgetCommandDecoder = D.map3 (\fields warning status -> E.object (fields ++ [("warningPercent",E.int warning),("status",E.int status)]))
    (stringFields ["month","scopeId","currency","amount","note"])
    (D.field "warningPercent" C.statusDecoder) (D.field "status" C.statusDecoder)

scenarioDecoder : D.Decoder E.Value
scenarioDecoder = D.map E.object (stringFields ["currency","input","cached","output","baseInput","baseCached","baseOutput","altInput","altCached","altOutput"])
