module AiSrvAdmin.Domain.Asset exposing (..)

import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import AiSrvAdmin.Domain.Activity as A
import AiSrvAdmin.Domain.Admin as Admin
import AiSrvAdmin.Domain.Catalogue as C

type alias Query = { status : String, media : String, association : String, search : String, before : String }
defaultQuery : Query
defaultQuery = { status = "all", media = "all", association = "all", search = "", before = "0" }
queryDecoder : Decoder Query
queryDecoder = D.map5 Query (A.str "status") (A.str "media") (A.str "association") (A.str "search") (A.str "before")
formDecoder : Decoder Query
formDecoder = D.map4 (\s m a q -> Query s m a q "0") (A.str "status") (A.str "media") (A.str "association") (D.oneOf [A.str "search",D.succeed ""])
pairs : Query -> List (String,String)
pairs q = [("status",q.status),("media",q.media),("association",q.association),("search",q.search),("before",q.before)]
encode : List (String,String) -> E.Value
encode ps = E.object (List.map (\(k,v) -> (k,E.string v)) ps)

type alias Row =
    { assetUid : String, assetId : String, createdAt : String, assetStatus : Int, assetName : Maybe String, mediaType : Maybe String
    , sizeBytes : String, assetVersion : Int, linkCount : String, activeLinks : String, eidRows : String }
rowDecoder : Decoder Row
rowDecoder = D.succeed Row
    |> A.andMap (A.str "assetUid") |> A.andMap (A.str "assetId") |> A.andMap (A.str "createdAt") |> A.andMap (A.int "assetStatus")
    |> A.andMap (A.maybeStr "assetName") |> A.andMap (A.maybeStr "mediaType") |> A.andMap (A.str "sizeBytes") |> A.andMap (A.int "assetVersion")
    |> A.andMap (A.str "linkCount") |> A.andMap (A.str "activeLinks") |> A.andMap (A.str "eidRows")

type alias Page =
    { query : Query, observedAt : String, timeZone : String, rows : List Row, recordCount : String, distinctKeys : String
    , knownSizeRows : String, metadataBytes : Maybe String, unlinkedRows : String, nextBefore : Maybe String }
pageDecoder : Decoder Page
pageDecoder = D.succeed Page
    |> A.andMap (D.field "query" queryDecoder) |> A.andMap (A.str "observedAt") |> A.andMap (A.str "timeZone") |> A.andMap (D.field "rows" (D.list rowDecoder))
    |> A.andMap (A.str "recordCount") |> A.andMap (A.str "distinctKeys") |> A.andMap (A.str "knownSizeRows") |> A.andMap (A.maybeStr "metadataBytes")
    |> A.andMap (A.str "unlinkedRows") |> A.andMap (A.maybeStr "nextBefore")

type alias Link =
    { linkUid : String, linkStatus : Int, linkedAt : String, responseId : String, requestUid : String, requestId : String, consumerName : String, providerLabel : String }
linkDecoder : Decoder Link
linkDecoder = D.map8 Link (A.str "linkUid") (A.int "linkStatus") (A.str "linkedAt") (A.str "responseId") (A.str "requestUid") (A.str "requestId") (A.str "consumerName") (A.str "providerLabel")

type alias Detail =
    { asset : Row, description : Maybe String, notes : Maybe String, editableMetadata : Bool, lineage : List Link, nextLink : Maybe String, observedDetailAt : String, detailTimeZone : String }
detailDecoder : Decoder Detail
detailDecoder = D.map8 Detail (D.field "asset" rowDecoder) (A.maybeStr "description") (A.maybeStr "notes") (A.bool "editableMetadata")
    (D.field "lineage" (D.list linkDecoder)) (A.maybeStr "nextLink") (A.str "observedDetailAt") (A.str "detailTimeZone")

type alias Commit = { committedAsset : String, committedMessage : String }
commitDecoder : Decoder Commit
commitDecoder = D.map2 Commit (A.str "committedAsset") (A.str "committedMessage")

type alias Access = { accessAsset : String, storageState : String, accessMessage : String, objectBytes : Maybe String, previewKind : Maybe String, previewUrl : Maybe String, downloadUrl : Maybe String, expiresSeconds : Maybe Int }
accessDecoder : Decoder Access
accessDecoder = D.map8 Access (A.str "accessAsset") (A.str "storageState") (A.str "accessMessage") (A.maybeStr "objectBytes") (A.maybeStr "previewKind") (A.maybeStr "previewUrl") (A.maybeStr "downloadUrl") (D.field "expiresSeconds" (D.nullable D.int))

commandDecoder : Decoder E.Value
commandDecoder = A.str "operation" |> D.andThen (\op ->
    let
        common = D.map (\i -> [("operation",E.string op),("assetUid",E.string i)]) (A.str "assetUid")
        fields names = List.foldr (\name acc -> D.map2 (::) (Admin.stringField name) acc) (D.succeed []) names
        status = D.map (\s -> ("status",E.int s)) (D.field "status" C.statusDecoder)
        specific = case op of
            "saveMetadata" -> fields ["name","description","notes"]
            "setAssetStatus" -> D.map List.singleton status
            "setLinkStatus" -> D.map2 (\s l -> [s,l]) status (Admin.stringField "linkUid")
            _ -> D.fail "Unknown asset operation"
    in D.map2 (\a b -> E.object (a++b)) common specific)
