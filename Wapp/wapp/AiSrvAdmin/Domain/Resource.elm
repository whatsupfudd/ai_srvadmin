module AiSrvAdmin.Domain.Resource exposing (..)

import Json.Decode as D
import Json.Encode as E
import AiSrvAdmin.Domain.Catalogue as C
import AiSrvAdmin.Domain.Admin as Admin

type alias Identity = { editorKind : String, entityId : String, parentId : String, contextLabel : String, entityStatus : Int }
type alias Configuration = { developer : String, modelName : String, revision : String, wireModel : String, protocol : String, region : String, capability : String, constraints : String }
type alias Choice = { choiceId : String, choiceLabel : String, choiceStatus : Int }
type alias Impact = { relatedDeployments : String, relatedCapabilities : String, relatedGrants : String, eligibleGrants : String }
type alias Editor = { identity : Identity, configuration : Configuration, selectedLabel : String, choices : List Choice, impact : Impact }

editorDecoder : D.Decoder Editor
editorDecoder = D.map5 Editor
    (D.map5 Identity (D.field "editorKind" D.string) (D.field "entityId" D.string) (D.field "parentId" D.string) (D.field "contextLabel" D.string) (D.field "entityStatus" D.int))
    (D.map8 Configuration (D.field "developer" D.string) (D.field "modelName" D.string) (D.field "revision" D.string) (D.field "wireModel" D.string) (D.field "protocol" D.string) (D.field "region" D.string) (D.field "capability" D.string) (D.field "constraints" D.string))
    (D.field "selectedLabel" D.string)
    (D.field "choices" (D.list (D.map3 Choice (D.field "choiceId" D.string) (D.field "choiceLabel" D.string) (D.field "choiceStatus" D.int))))
    (D.map4 Impact (D.field "relatedDeployments" D.string) (D.field "relatedCapabilities" D.string) (D.field "relatedGrants" D.string) (D.field "eligibleGrants" D.string))

commandDecoder : D.Decoder E.Value
commandDecoder = D.field "operation" D.string |> D.andThen (\op ->
    let
        fields names = List.foldr (\name acc -> D.map2 (::) (Admin.stringField name) acc) (D.succeed []) names
        status = D.map (\s -> ("status", E.int s)) (D.field "status" C.statusDecoder)
        capNames = case op of
            "createModel" -> Just ["developer","modelName","revision"]
            "setModelStatus" -> Just ["entityId"]
            "createDeployment" -> Just ["parentId","choiceId","wireModel","protocol","region"]
            "setDeploymentStatus" -> Just ["parentId","entityId"]
            "createCapability" -> Just ["parentId","choiceId","capability","constraints"]
            "updateCapability" -> Just ["parentId","entityId","constraints"]
            _ -> Nothing
    in
    case capNames of
        Just ns -> D.map2 (\s fs -> E.object (("operation",E.string op)::s::fs)) status (fields ns)
        Nothing -> D.fail "Unknown resource operation")
