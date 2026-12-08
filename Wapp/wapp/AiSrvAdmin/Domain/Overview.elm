module AiSrvAdmin.Domain.Overview exposing (..)

import Json.Decode as D
import Json.Encode as E

type Period = LastHour | LastDay | LastWeek | LastMonth

periods : List Period
periods = [ LastHour, LastDay, LastWeek, LastMonth ]

key : Period -> String
key p =
    case p of
        LastHour -> "1h"
        LastDay -> "24h"
        LastWeek -> "7d"
        LastMonth -> "30d"

label : Period -> String
label p =
    case p of
        LastHour -> "1 hour"
        LastDay -> "24 hours"
        LastWeek -> "7 days"
        LastMonth -> "30 days"

periodDecoder : D.Decoder Period
periodDecoder = D.string |> D.andThen (\s ->
    case List.filter (\p -> key p == s) periods |> List.head of
        Just p -> D.succeed p
        Nothing -> D.fail "Unknown overview period"
    )

encodeRequest : Period -> E.Value
encodeRequest p = E.object [ ("period", E.string (key p)) ]

type alias Invocations =
    { invTotal : String, invResponses : String, invErrors : String, invTimeouts : String
    , invUnresolved : String, invSuccessPct : Maybe String }

type alias Structured =
    { scTotal : String, scCompleted : String, scFailed : String, scRunning : String
    , scUnknown : String, scOverdue : String, scSuccessPct : Maybe String }

type alias Inventory =
    { providersEnabled : String, modelsEnabled : String, deploymentsEnabled : String
    , consumersEnabled : String, grantsEnabled : String, grantsEligible : String
    , grantsIneligible : String, accountsCredentialIssues : String }

type alias Outstanding =
    { invOutstanding : String, scRecordedRunning : String, scDeadlinePassed : String }

type alias Bucket =
    { bucketStart : String, bucketEnd : String, bucketInvocations : String, bucketStructured : String }

type alias ProviderActivity =
    { provider : String, basis : String, providerInvocations : String, providerStructured : String }

type alias Overview =
    { period : Period, windowStart : String, asOf : String, legacyTimeZone : String
    , invocations : Invocations, structured : Structured, inventory : Inventory
    , outstanding : Outstanding, buckets : List Bucket, providers : List ProviderActivity }

type Response = Accepted Overview | Rejected String String

-- The SQL wire format preserves exact integer counts through JS as strings.
count : D.Decoder String
count = D.string |> D.andThen (\s ->
    if not (String.isEmpty s) && String.all (\c -> c >= '0' && c <= '9') s then D.succeed s else D.fail "Invalid count"
    )

fieldCount : String -> D.Decoder String
fieldCount field = D.field field count

percentage : D.Decoder (Maybe String)
percentage = D.nullable (D.string |> D.andThen (\s ->
    case String.toFloat s of
        Just n -> if n >= 0 && n <= 100 then D.succeed s else D.fail "Percentage out of range"
        Nothing -> D.fail "Invalid percentage"
    ))

invocationsDecoder : D.Decoder Invocations
invocationsDecoder = D.map6 Invocations
    (fieldCount "invTotal") (fieldCount "invResponses") (fieldCount "invErrors")
    (fieldCount "invTimeouts") (fieldCount "invUnresolved") (D.field "invSuccessPct" percentage)

structuredDecoder : D.Decoder Structured
structuredDecoder = D.map7 Structured
    (fieldCount "scTotal") (fieldCount "scCompleted") (fieldCount "scFailed") (fieldCount "scRunning")
    (fieldCount "scUnknown") (fieldCount "scOverdue") (D.field "scSuccessPct" percentage)

inventoryDecoder : D.Decoder Inventory
inventoryDecoder = D.map8 Inventory
    (fieldCount "providersEnabled") (fieldCount "modelsEnabled") (fieldCount "deploymentsEnabled")
    (fieldCount "consumersEnabled") (fieldCount "grantsEnabled") (fieldCount "grantsEligible") (fieldCount "grantsIneligible") (fieldCount "accountsCredentialIssues")

outstandingDecoder : D.Decoder Outstanding
outstandingDecoder = D.map3 Outstanding (fieldCount "invOutstanding") (fieldCount "scRecordedRunning") (fieldCount "scDeadlinePassed")

bucketDecoder : D.Decoder Bucket
bucketDecoder = D.map4 Bucket (D.field "bucketStart" D.string) (D.field "bucketEnd" D.string)
    (fieldCount "bucketInvocations") (fieldCount "bucketStructured")

basisDecoder : D.Decoder String
basisDecoder = D.string |> D.andThen (\s -> if List.member s ["snapshot", "current_function", "unknown"] then D.succeed s else D.fail "Unknown attribution basis")

providerDecoder : D.Decoder ProviderActivity
providerDecoder = D.map4 ProviderActivity (D.field "provider" D.string) (D.field "basis" basisDecoder)
    (fieldCount "providerInvocations") (fieldCount "providerStructured")

-- Elm map8 is the largest built-in arity. Compose with a function, not an oversized tuple.
overviewDecoder : D.Decoder Overview
overviewDecoder = D.map3 (\build buckets providers -> build buckets providers)
    (D.map8 Overview
        (D.field "period" periodDecoder) (D.field "windowStart" D.string) (D.field "asOf" D.string)
        (D.field "legacyTimeZone" D.string) (D.field "invocations" invocationsDecoder)
        (D.field "structured" structuredDecoder) (D.field "inventory" inventoryDecoder) (D.field "outstanding" outstandingDecoder))
    (D.field "buckets" (D.list bucketDecoder))
    (D.field "providers" (D.list providerDecoder))

responseDecoder : D.Decoder Response
responseDecoder = D.oneOf
    [ D.field "ok" D.bool |> D.andThen (\ok ->
        if ok then D.map Accepted (D.field "data" overviewDecoder)
        else D.map2 Rejected (D.field "code" D.string) (D.field "message" D.string))
    , D.map (Rejected "host_error") (D.field "msg" D.string)
    ]
