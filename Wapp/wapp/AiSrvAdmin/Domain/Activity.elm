module AiSrvAdmin.Domain.Activity exposing (..)

import Json.Decode as D exposing (Decoder)
import Json.Encode as E

andMap : Decoder a -> Decoder (a -> b) -> Decoder b
andMap value fn = D.map2 (\f v -> f v) fn value

str : String -> Decoder String
str name = D.field name D.string

maybeStr : String -> Decoder (Maybe String)
maybeStr name = D.field name (D.nullable D.string)

bool : String -> Decoder Bool
bool name = D.field name D.bool

int : String -> Decoder Int
int name = D.field name D.int

type alias Query = { period : String, ledger : String, outcome : String, search : String, cursorTime : String, cursorKey : String }

defaultQuery : Query
defaultQuery = { period = "24h", ledger = "all", outcome = "all", search = "", cursorTime = "", cursorKey = "" }

queryDecoder : Decoder Query
queryDecoder = D.map6 Query (str "period") (str "ledger") (str "outcome") (str "search") (str "cursorTime") (str "cursorKey")

formDecoder : Decoder Query
formDecoder = D.map4 (\p l o s -> Query p l o s "" "") (str "period") (str "ledger") (str "outcome") (D.oneOf [str "search", D.succeed ""])

pairs : Query -> List (String, String)
pairs q = [ ("period",q.period), ("ledger",q.ledger), ("outcome",q.outcome), ("search",q.search), ("cursorTime",q.cursorTime), ("cursorKey",q.cursorKey) ]

encodeQuery : Query -> E.Value
encodeQuery q = E.object (List.map (\(k,v) -> (k,E.string v)) (pairs q))

type alias Entry =
    { entryKey : String, requestId : String, ledgerKind : String, submitted : String
    , outcomeName : String, providerName : String, attribution : String
    , consumerName : String, modelName : String, operationName : String }

entryDecoder : Decoder Entry
entryDecoder = D.succeed Entry
    |> andMap (str "entryKey") |> andMap (str "requestId") |> andMap (str "ledgerKind") |> andMap (str "submitted")
    |> andMap (str "outcomeName") |> andMap (str "providerName") |> andMap (str "attribution")
    |> andMap (str "consumerName") |> andMap (str "modelName") |> andMap (str "operationName")

type alias Page = { query : Query, asOf : String, legacyTimeZone : String, entries : List Entry, hasMore : Bool }

pageDecoder : Decoder Page
pageDecoder = D.map5 Page (D.field "query" queryDecoder) (str "asOf") (str "legacyTimeZone") (D.field "entries" (D.list entryDecoder)) (bool "hasMore")

type alias Preview = { previewText : Maybe String, originalChars : Maybe String, omitted : Bool, truncated : Bool }

previewDecoder : Decoder Preview
previewDecoder = D.map4 Preview (maybeStr "previewText") (maybeStr "originalChars") (bool "omitted") (bool "truncated")

type alias Event = { eventTime : String, eventKind : Int, eventNote : Maybe String, noteTruncated : Bool }
eventDecoder : Decoder Event
eventDecoder = D.map4 Event (str "eventTime") (int "eventKind") (maybeStr "eventNote") (bool "noteTruncated")

type alias Response = { responseId : String, responseTime : String, responseKind : Int, responsePreview : Preview }
responseDecoder : Decoder Response
responseDecoder = D.map4 Response (str "responseId") (str "responseTime") (int "responseKind") (D.field "responsePreview" previewDecoder)

type alias AssetLink = { assetUid : String, assetId : String, assetName : Maybe String, mediaType : Maybe String, sizeBytes : String, assetStatus : Int, linkStatus : Int, linkedResponseId : String }
assetDecoder : Decoder AssetLink
assetDecoder = D.map8 AssetLink (str "assetUid") (str "assetId") (maybeStr "assetName") (maybeStr "mediaType") (str "sizeBytes") (int "assetStatus") (int "linkStatus") (str "linkedResponseId")

type alias Usage = { inputTokens : Maybe String, outputTokens : Maybe String, cachedInputTokens : Maybe String, providerRequestId : Maybe String }
usageDecoder : Decoder Usage
usageDecoder = D.map4 Usage (maybeStr "inputTokens") (maybeStr "outputTokens") (maybeStr "cachedInputTokens") (maybeStr "providerRequestId")

type alias Detail =
    { entry : Entry, observedAt : String, timeZone : String, requestPreview : Preview
    , snapshotPreview : Preview, grantRef : Maybe String, elapsedMs : Maybe String
    , deadline : Maybe String, settledAt : Maybe String, failureCode : Maybe String
    , structuredResult : Preview, events : List Event, eventCount : String
    , responses : List Response, responseCount : String, assetLinks : List AssetLink
    , assetLinkCount : String, usage : Maybe Usage }

detailDecoder : Decoder Detail
detailDecoder = D.succeed Detail
    |> andMap (D.field "entry" entryDecoder) |> andMap (str "observedAt") |> andMap (str "timeZone")
    |> andMap (D.field "requestPreview" previewDecoder) |> andMap (D.field "snapshotPreview" previewDecoder)
    |> andMap (maybeStr "grantRef") |> andMap (maybeStr "elapsedMs") |> andMap (maybeStr "deadline")
    |> andMap (maybeStr "settledAt") |> andMap (maybeStr "failureCode") |> andMap (D.field "structuredResult" previewDecoder)
    |> andMap (D.field "events" (D.list eventDecoder)) |> andMap (str "eventCount")
    |> andMap (D.field "responses" (D.list responseDecoder)) |> andMap (str "responseCount")
    |> andMap (D.field "assetLinks" (D.list assetDecoder)) |> andMap (str "assetLinkCount")
    |> andMap (D.field "usage" (D.nullable usageDecoder))

type Reply a = Accepted a | Rejected String String

replyDecoder : Decoder a -> Decoder (Reply a)
replyDecoder decoder = D.oneOf
    [ D.field "ok" D.bool |> D.andThen (\ok -> if ok then D.map Accepted (D.field "data" decoder) else D.map2 Rejected (str "code") (str "message"))
    , D.map (Rejected "host_error") (str "msg") ]
