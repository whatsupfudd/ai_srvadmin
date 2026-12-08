module AiSrvAdmin.Domain.Admin exposing (..)

import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Catalogue as C

type alias Target = { kind : String, id : String }
type alias Identity =
    { editorKind : String, entityId : String, providerId : String, providerName : String, providerStatus : Int
    , entityName : String, entityStatus : Int, authMethod : Int }
type alias Config = { endpoint : String, pricingRule : String, privilegeRule : String, categories : String }
type alias Credential = { credentialLabel : String, credentialStatus : Int, credentialCreated : String, credentialNonEmpty : Bool }
type alias Editor = { identity : Identity, config : Config, credentials : List Credential }
type alias Commit = { committedKind : String, committedId : String, committedMessage : String }

targetDecoder : D.Decoder Target
targetDecoder = D.map2 Target (D.field "kind" D.string) (D.field "id" D.string)

encodeTarget : Target -> E.Value
encodeTarget t = E.object [("kind",E.string t.kind),("id",E.string t.id)]

identityDecoder : D.Decoder Identity
identityDecoder = D.map8 Identity
    (D.field "editorKind" D.string) (D.field "entityId" D.string) (D.field "providerId" D.string)
    (D.field "providerName" D.string) (D.field "providerStatus" D.int) (D.field "entityName" D.string) (D.field "entityStatus" D.int) (D.field "authMethod" D.int)

configDecoder : D.Decoder Config
configDecoder = D.map4 Config (D.field "endpoint" D.string) (D.field "pricingRule" D.string) (D.field "privilegeRule" D.string) (D.field "categories" D.string)

credentialDecoder : D.Decoder Credential
credentialDecoder = D.map4 Credential (D.field "credentialLabel" D.string) (D.field "credentialStatus" D.int) (D.field "credentialCreated" D.string) (D.field "credentialNonEmpty" D.bool)

editorDecoder : D.Decoder Editor
editorDecoder = D.map3 Editor identityDecoder configDecoder (D.field "credentials" (D.list credentialDecoder))

commitDecoder : D.Decoder Commit
commitDecoder = D.map3 Commit (D.field "committedKind" D.string) (D.field "committedId" D.string) (D.field "committedMessage" D.string)

stringField : String -> D.Decoder (String,E.Value)
stringField name = D.map (\s -> (name,E.string s)) (D.field name D.string)

commandDecoder : D.Decoder E.Value
commandDecoder = D.field "operation" D.string |> D.andThen (\op ->
    let
        common = D.map2 (\p i -> [("operation",E.string op),p,i]) (stringField "providerId") (stringField "entityId")
        status = D.map (\s -> ("status",E.int s)) (D.field "status" C.statusDecoder)
        accountFields = D.map2 (\n s -> [n,s]) (stringField "name") status
        functionFields = D.map5 (\ns e p v c -> ns ++ [e,p,v,c]) accountFields (stringField "endpoint") (stringField "pricingRule") (stringField "privilegeRule") (stringField "categories")
        credentialFields = D.map2 (\l s -> [l,s]) (stringField "credentialLabel") (stringField "secret")
        fields = case op of
            "saveAccount" -> accountFields
            "saveFunction" -> functionFields
            "installCredential" -> credentialFields
            "rotateCredential" -> credentialFields
            "disableCredentials" -> D.succeed []
            _ -> D.fail "Unknown administration operation"
    in D.map2 (\a b -> E.object (a++b)) common fields)
