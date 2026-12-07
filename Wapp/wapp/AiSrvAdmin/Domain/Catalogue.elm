module AiSrvAdmin.Domain.Catalogue exposing (..)
import Json.Decode as D
import Json.Encode as E

type Catalogue = Providers | Accounts | Functions | Models | Deployments | Capabilities | Consumers | Grants

catalogues : List Catalogue
catalogues = [ Providers, Accounts, Functions, Models, Deployments, Capabilities, Consumers, Grants ]

key : Catalogue -> String
key c =
    case c of
        Providers -> "providers"
        Accounts -> "accounts"
        Functions -> "functions"
        Models -> "models"
        Deployments -> "deployments"
        Capabilities -> "capabilities"
        Consumers -> "consumers"
        Grants -> "grants"

label : Catalogue -> String
label c =
    case c of
        Providers -> "Providers"
        Accounts -> "Provider accounts"
        Functions -> "Service functions"
        Models -> "Models"
        Deployments -> "Deployments"
        Capabilities -> "Capabilities"
        Consumers -> "Consumers"
        Grants -> "Resource grants"

catalogueDecoder : D.Decoder Catalogue
catalogueDecoder =
    D.string |> D.andThen (\s ->
        case List.filter (\c -> key c == s) catalogues |> List.head of
            Just c -> D.succeed c
            Nothing -> D.fail "Unknown catalogue"
    )

type alias Row = { id : String, name : String, detail : String, status : Int, note : String }
type alias CatalogueResult = { catalogue : Catalogue, rows : List Row, notice : Maybe String }
type alias ProviderInput = { id : String, name : String, description : String, status : Int }
type Response = Accepted CatalogueResult | Rejected String String

rowDecoder : D.Decoder Row
rowDecoder = D.map5 Row (D.field "id" D.string) (D.field "name" D.string) (D.field "detail" D.string) (D.field "status" D.int) (D.field "note" D.string)

resultDecoder : D.Decoder CatalogueResult
resultDecoder = D.map3 CatalogueResult (D.field "catalogue" catalogueDecoder) (D.field "rows" (D.list rowDecoder)) (D.field "notice" (D.nullable D.string))

responseDecoder : D.Decoder Response
responseDecoder = D.oneOf
    [ D.field "ok" D.bool |> D.andThen (\ok ->
        if ok then D.map Accepted (D.field "data" resultDecoder)
        else D.map2 Rejected (D.field "code" D.string) (D.field "message" D.string))
    , D.map (Rejected "host_error") (D.field "msg" D.string)
    ]

statusDecoder : D.Decoder Int
statusDecoder =
    D.oneOf
        [ D.int
        , D.string |> D.andThen (\s ->
            case String.toInt s of
                Just i -> D.succeed i
                Nothing -> D.fail "Invalid status"
          )
        ]

providerDecoder : D.Decoder ProviderInput
providerDecoder =
    D.map4 ProviderInput
        (D.field "id" D.string)
        (D.field "name" D.string)
        (D.field "description" D.string)
        (D.field "status" statusDecoder)

encodeProvider : ProviderInput -> E.Value
encodeProvider p = E.object [ ("id", E.string p.id), ("name", E.string p.name), ("description", E.string p.description), ("status", E.int p.status) ]
