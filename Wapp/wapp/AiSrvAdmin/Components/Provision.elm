module AiSrvAdmin.Components.Provision exposing (view)
import Dict exposing (Dict)
import Html.String as H exposing (Html)
import Html.String.Attributes as A
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Domain.Provision as P

childrenIndex : List P.Node -> Dict String (List P.Node)
childrenIndex nodes = List.foldr (\n acc -> Dict.update n.parentKey (\old -> Just (n :: Maybe.withDefault [] old)) acc) Dict.empty nodes

nodeView : Dict String (List P.Node) -> Int -> P.Node -> Html msg
nodeView index depth n =
    let
        children = Dict.get n.nodeKey index |> Maybe.withDefault []
        status = case n.nodeStatus of
            Just s -> [Ui.status s]
            Nothing -> []
        summary = H.node "summary" [A.class "ais-tree-summary"]
            ([H.span [A.class "ais-tree-title"] [H.text n.nodeLabel],H.span [A.class "ais-note"] [H.text (if n.nodeKind == "group" then String.fromInt (List.length children) ++ " entries" else n.nodeKind)]] ++ status)
        info = [H.p [A.class "ais-note"] [H.text n.nodeDetail]] ++ (if String.isEmpty n.refId then [] else [H.p [A.class "ais-id"] [H.text n.refId]])
        edit = if n.nodeKind=="provider" then
            [H.node "details" [A.class "ais-disclosure"] [H.node "summary" [] [H.text "Configure provider"],Ui.providerForm (Just {id=n.refId,name=n.nodeLabel,detail=n.nodeDetail,status=Maybe.withDefault 2 n.nodeStatus,note=""})]] else []
        branch = if depth>=8 then [H.p [A.class "ais-note"] [H.text "Tree depth limit reached."]] else if List.isEmpty children && n.nodeKind=="group" then [H.p [A.class "ais-empty"] [H.text "No entries."]] else List.map (nodeView index (depth+1)) children
    in
    H.node "details" ([A.class "ais-tree-node"] ++ (if n.nodeKey=="providers" then [A.attribute "open" ""] else []))
        [summary,H.div [A.class "ais-tree-children"] (info ++ edit ++ branch)]

view : P.Tree -> Html msg
view tree =
    let
        index = childrenIndex tree.nodes
        roots = Dict.get "" index |> Maybe.withDefault []
        ordered = List.concatMap (\k -> List.filter (\n -> n.nodeKey==k) roots) ["providers","models","consumers"]
    in
    Ui.region
        ([ H.header [A.class "ais-heading"] [H.div [] [H.h1 [] [H.text "Provisioning"],H.p [A.class "ais-note"] [H.text "Expand a resource to inspect its configuration and related entries."]],Ui.provisionButton "Reload tree"]
         , H.node "details" [A.class "ais-add"] [H.node "summary" [] [H.text "+ Register provider"],Ui.providerForm Nothing]
         , H.p [A.class "ais-note"] [H.text "Model identities are shared across deployments. Grant eligibility is configuration, not live service health. Other configuration editing is delivered by AIS-ADM-04/05/06."] ]
        ++ List.map (nodeView index 0) ordered)
