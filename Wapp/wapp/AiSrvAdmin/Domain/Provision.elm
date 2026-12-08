module AiSrvAdmin.Domain.Provision exposing (Node, Tree, decoder)
import Json.Decode as D

type alias Node = { nodeKey : String, parentKey : String, nodeKind : String, nodeLabel : String, nodeDetail : String, nodeStatus : Maybe Int, refId : String }
type alias Tree = { nodes : List Node }

nodeDecoder : D.Decoder Node
nodeDecoder = D.map7 Node (D.field "nodeKey" D.string) (D.field "parentKey" D.string) (D.field "nodeKind" D.string) (D.field "nodeLabel" D.string) (D.field "nodeDetail" D.string) (D.field "nodeStatus" (D.nullable D.int)) (D.field "refId" D.string)

decoder : D.Decoder Tree
decoder = D.map Tree (D.field "nodes" (D.list nodeDecoder))
