module AiSrvAdmin.Domain.Consumer exposing (..)

import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Admin as Admin
import AiSrvAdmin.Domain.Catalogue as C

type alias Identity =
    { editorKind : String, entityId : String, consumerId : String, consumerName : String, entityStatus : Int, consumerStatus : Int }

type alias Grant = { resourceLabel : String, outputLimit : String, eligible : Bool }
type alias Auth = { authId : String, authMethod : Int, authStatus : Int, authCreated : String }
type alias Choice = { choiceId : String, choiceLabel : String, choiceReady : Bool }
type alias Impact = { configuredGrants : String, eligibleGrants : String, uncancelledSessions : String }
type alias Editor = { identity : Identity, grant : Grant, authRecords : List Auth, choices : List Choice, impact : Impact }
type alias Commit = { committedKind : String, committedId : String, committedMessage : String, oneTimeToken : Maybe String }

editorDecoder : D.Decoder Editor
editorDecoder = D.map5 Editor
    (D.map6 Identity (D.field "editorKind" D.string) (D.field "entityId" D.string) (D.field "consumerId" D.string) (D.field "consumerName" D.string) (D.field "entityStatus" D.int) (D.field "consumerStatus" D.int))
    (D.map3 Grant (D.field "resourceLabel" D.string) (D.field "outputLimit" D.string) (D.field "eligible" D.bool))
    (D.field "authRecords" (D.list (D.map4 Auth (D.field "authId" D.string) (D.field "authMethod" D.int) (D.field "authStatus" D.int) (D.field "authCreated" D.string))))
    (D.field "choices" (D.list (D.map3 Choice (D.field "choiceId" D.string) (D.field "choiceLabel" D.string) (D.field "choiceReady" D.bool))))
    (D.map3 Impact (D.field "configuredGrants" D.string) (D.field "eligibleGrants" D.string) (D.field "uncancelledSessions" D.string))

commitDecoder : D.Decoder Commit
commitDecoder = D.map4 Commit (D.field "committedKind" D.string) (D.field "committedId" D.string) (D.field "committedMessage" D.string) (D.field "oneTimeToken" (D.nullable D.string))

commandDecoder : D.Decoder E.Value
commandDecoder = D.field "operation" D.string |> D.andThen (\op ->
    let
        fields names = List.foldr (\name acc -> D.map2 (::) (Admin.stringField name) acc) (D.succeed []) names
        status = D.map (\s -> ("status", E.int s)) (D.field "status" C.statusDecoder)
        withStatus names = D.map2 (\s fs -> E.object (("operation",E.string op)::s::fs)) status (fields names)
        noStatus names = D.map (\fs -> E.object (("operation",E.string op)::fs)) (fields names)
    in
    case op of
        "createConsumer" -> withStatus ["name"]
        "setConsumerStatus" -> withStatus ["consumerId"]
        "issueToken" -> noStatus ["consumerId"]
        "rotateToken" -> noStatus ["consumerId"]
        "revokeTokens" -> noStatus ["consumerId"]
        "cancelSessions" -> noStatus ["consumerId"]
        "createGrant" -> withStatus ["consumerId","choiceId","outputLimit"]
        "updateGrant" -> withStatus ["consumerId","entityId","outputLimit"]
        _ -> D.fail "Unknown consumer operation")
