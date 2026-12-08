module AiSrvAdmin.Components.Provision exposing (view)
import Dict exposing (Dict)
import Html.String as H exposing (Html)
import Html.String.Attributes as A
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Components.Admin as Admin
import AiSrvAdmin.Domain.Provision as P
import AiSrvAdmin.Components.Resource as Resource
import AiSrvAdmin.Components.Consumer as Consumer
import AiSrvAdmin.Components.Usage as Usage

childrenIndex : List P.Node -> Dict String (List P.Node)
childrenIndex nodes = List.foldr (\n acc -> Dict.update n.parentKey (\old -> Just (n :: Maybe.withDefault [] old)) acc) Dict.empty nodes

-- Names and state are the only summary content. A type is already conveyed
-- by the enclosing branch, so don't repeat it on every row.
nodeView : Dict String (List P.Node) -> Int -> P.Node -> Html msg
nodeView index depth n =
    let
        children = Dict.get n.nodeKey index |> Maybe.withDefault []
        suffix = if n.nodeKind == "group" then
            [H.span [A.class "ais-tree-count"] [H.text (String.fromInt (List.length children))]]
            else case n.nodeStatus of
                Just s -> [Ui.status s]
                Nothing -> []
        summary = H.node "summary" [A.class "ais-tree-summary"]
            ([H.span [A.class "ais-tree-title"] [H.text n.nodeLabel]] ++ suffix)
        info = if String.isEmpty n.nodeDetail && String.isEmpty n.refId then [] else
            [H.div [A.class "ais-tree-info"]
                ((if String.isEmpty n.nodeDetail then [] else [H.p [A.class "ais-note"] [H.text n.nodeDetail]])
                 ++ (if String.isEmpty n.refId then [] else [H.p [A.class "ais-id"] [H.text n.refId]]))]
        controls =
            if n.nodeKind == "provider" then
                [H.node "details" [A.class "ais-provider-settings"] [H.node "summary" [] [H.text "Configure provider"],Ui.providerForm (Just {id=n.refId,name=n.nodeLabel,detail=n.nodeDetail,status=Maybe.withDefault 2 n.nodeStatus,note=""})]]
            else if n.nodeKind == "account" then [Admin.openButton "account" n.refId "Configure account & credentials"]
            else if n.nodeKind == "function" then [Admin.openButton "function" (String.dropLeft 2 n.nodeKey) "Configure function"]
            else if String.startsWith "pa:" n.nodeKey then [Admin.openButton "newAccount" (String.dropLeft 3 n.nodeKey) "+ Add account"]
            else if String.startsWith "pf:" n.nodeKey then [Admin.openButton "newFunction" (String.dropLeft 3 n.nodeKey) "+ Add function"]
            else if n.nodeKey == "models" then [Resource.openButton "newModel" "0" "+ Register model"]
            else if n.nodeKind == "model" then [Resource.openButton "model" (String.dropLeft 2 n.nodeKey) "Configure model"]
            else if String.startsWith "pd:" n.nodeKey then [Resource.openButton "newDeployment" (String.dropLeft 3 n.nodeKey) "+ Add deployment"]
            else if n.nodeKind == "deployment" then [Resource.openButton "deployment" (String.dropLeft 2 n.nodeKey) "Configure deployment",Resource.openButton "newCapability" (String.dropLeft 2 n.nodeKey) "+ Add capability"]
            else if n.nodeKind == "capability" then [Resource.openButton "capability" n.refId "Configure capability", Usage.pricingButton n.refId "Configure pricing"]
            else if n.nodeKey == "consumers" then [Consumer.openButton "newConsumer" "0" "+ Register consumer"]
            else if n.nodeKind == "consumer" then [Consumer.openButton "consumer" (String.dropLeft 2 n.nodeKey) "Configure consumer & authentication",Consumer.openButton "newGrant" (String.dropLeft 2 n.nodeKey) "+ Add resource grant"]
            else if n.nodeKind == "grant" then [Consumer.openButton "grant" (String.dropLeft 2 n.nodeKey) "Configure resource grant"]
            else []
        ordered = if n.nodeKind == "provider" then
            List.concatMap (\prefix -> List.filter (\child -> String.startsWith prefix child.nodeKey) children) ["pa:","pf:","pd:"]
            else children
        branch = if depth>=8 then [H.p [A.class "ais-note"] [H.text "Tree depth limit reached."]] else if List.isEmpty children && n.nodeKind=="group" then [H.p [A.class "ais-tree-empty"] [H.text "No entries yet."]] else List.map (nodeView index (depth+1)) ordered
    in
    H.node "details" ([A.class ("ais-tree-node ais-tree-" ++ (if depth==0 then "root" else if n.nodeKind=="group" then "group" else "entry"))] ++ (if n.nodeKey=="providers" then [A.attribute "open" ""] else []))
        [summary,H.div [A.class "ais-tree-children"] (info ++ controls ++ branch)]

view : P.Tree -> Html msg
view tree =
    let
        index = childrenIndex tree.nodes
        roots = Dict.get "" index |> Maybe.withDefault []
        ordered = List.concatMap (\k -> List.filter (\n -> n.nodeKey==k) roots) ["providers","models","consumers"]
    in
    Ui.region
        [H.header [A.class "ais-heading"] [H.div [] [H.h1 [] [H.text "Provisioning"],H.p [A.class "ais-note"] [H.text "Manage AI resources and their relationships."]],Ui.provisionButton "Reload tree"]
        ,H.div [A.class "ais-provision-columns"]
            [H.div [A.class "ais-provision-tree"]
                ([H.node "details" [A.class "ais-register-provider"] [H.node "summary" [] [H.text "+ Register provider"],Ui.providerForm Nothing]] ++ List.map (nodeView index 0) ordered)
            ,Admin.placeholder]
        ,H.p [A.class "ais-note ais-provision-footnote"] [H.text "Model identities are shared across deployments. Grant eligibility describes configuration, not live service health."]]
