module AiSrvAdmin.Components.Admin exposing (placeholder, openButton, editorView, commitView, errorView, panel, hidden, field, area, statusField, submit)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Domain.Admin as D
import AiSrvAdmin.Components.Ui as Ui

panel : Bool -> List (Html msg) -> Html msg
panel active children = H.section
    ([A.id "ais-provision-editor",A.class "ais-provision-editor",A.attribute "aria-live" "polite",A.attribute "tabindex" "-1"]
      ++ (if active then [A.attribute "data-ais-admin-open" ""] else [])) children

placeholder : Html msg
placeholder = panel False [H.h2 [] [H.text "Resource configuration"],H.p [A.class "ais-note"] [H.text "Choose Add or Configure in the tree to manage accounts, functions, models, deployments, capabilities, consumers and grants."]]

openButton : String -> String -> String -> Html msg
openButton kind ident label = H.button
    (Mx.invokeWithSwap "#ais-provision-editor" "aisAdminEditor" [("kind",Mx.strL kind),("id",Mx.strL ident)] [A.type_ "button",A.class "ais-tree-action"])
    [H.text label]

hidden : String -> String -> Html msg
hidden name value = H.input [A.type_ "hidden",A.name name,A.value value] []

form : D.Identity -> String -> List (Html msg) -> Html msg
form i operation fields = H.form (Mx.invokeWithSwap "#ais-provision-editor" "aisAdminSave" [] [A.class "ais-form ais-admin-form",A.attribute "method" "post",A.attribute "autocomplete" "off"])
    ([hidden "operation" operation,hidden "providerId" i.providerId,hidden "entityId" i.entityId] ++ fields)

field : String -> String -> String -> Int -> Bool -> Html msg
field name label value limit readonly = H.label [A.class "ais-field"]
    [H.span [] [H.text label],H.input ([A.name name,A.type_ "text",A.value value,A.attribute "required" "",A.attribute "maxlength" (String.fromInt limit)] ++ (if readonly then [A.attribute "readonly" ""] else [])) []]

area : String -> String -> String -> Int -> Html msg
area name label value limit = H.label [A.class "ais-field"]
    [H.span [] [H.text label],H.textarea [A.name name,A.attribute "rows" "3",A.attribute "maxlength" (String.fromInt limit),A.attribute "required" ""] [H.text value]]

statusField : Int -> Html msg
statusField status = H.label [A.class "ais-field"]
    [H.span [] [H.text "Catalogue status"],H.select [A.name "status"] (List.map (\s -> H.option [A.value (String.fromInt s),A.selected (s==status)] [H.text (Ui.statusLabel s)]) (if List.member status [1,2,3] then [1,2,3] else status :: [1,2,3]))]

submit : String -> Html msg
submit label = H.button [A.class "ais-primary",A.type_ "submit"] [H.text label]

editorHeading : D.Identity -> String -> Html msg
editorHeading i title = H.header [A.class "ais-admin-heading"]
    [H.p [A.class "ais-note"] [H.text ("Provider / " ++ i.providerName)],H.h2 [] [H.text title]]

accountEditor : D.Editor -> List (Html msg)
accountEditor e =
    let
        i = e.identity
        creating = i.editorKind == "newAccount"
        method = case i.authMethod of
            1 -> "API key"
            2 -> "OAuth2 (existing legacy account)"
            _ -> "Unknown legacy method (" ++ String.fromInt i.authMethod ++ ")"
    in
    [editorHeading i (if creating then "Add provider account" else i.entityName)
    , form i "saveAccount"
        [field "name" "Account name" i.entityName 255 False,statusField i.entityStatus
        ,H.p [A.class "ais-note"] [H.text ("Authentication: " ++ method ++ ". Authentication method is fixed after registration.")]
        ,submit (if creating then "Register account" else "Save account")]
    ] ++ (if creating then [H.p [A.class "ais-note"] [H.text "Install the credential after creating the account. New accounts default to disabled."]] else credentialSection e)

credentialRow : D.Credential -> Html msg
credentialRow c = H.li [A.class "ais-credential-row"]
    [H.div [] [H.strong [] [H.text c.credentialLabel],H.p [A.class "ais-note"] [H.text c.credentialCreated]],Ui.status c.credentialStatus
    ,H.p [A.class "ais-note"] [H.text (if c.credentialNonEmpty then "Value present" else "Blank stored value")]]

credentialSection : D.Editor -> List (Html msg)
credentialSection e =
    let
        i = e.identity
        active = List.filter (\c -> c.credentialStatus==1) e.credentials
        count = List.length active
        eligible = count==1 && List.all .credentialNonEmpty active && i.authMethod==1
        canInstall = i.authMethod==1 && i.entityStatus/=3 && i.providerStatus/=3
        operation = if count==0 then "installCredential" else "rotateCredential"
        actionLabel = if count==0 then "Install credential" else "Replace active credentials"
    in
    [H.section [A.class "ais-credential-section"]
        ([H.h3 [] [H.text "Credentials"],H.p [A.class "ais-note"] [H.text (String.fromInt count ++ " active · " ++ (if eligible then "Credential configuration valid" else "Credential configuration not eligible") ++ " · not a live provider check.")]
        ,if List.isEmpty e.credentials then H.p [A.class "ais-note"] [H.text "No credential history."] else H.ul [A.class "ais-credential-list"] (List.map credentialRow e.credentials)]
         ++ (if canInstall then
            [H.node "details" [A.class "ais-admin-disclosure"]
                [H.node "summary" [] [H.text actionLabel]
                ,H.p [A.class "ais-note"] [H.text (if count==0 then "Installation requires no existing active credential." else "Replacement disables every active credential and installs exactly one new key in the same transaction. Old records are retained.")]
                ,form i operation
                    [field "credentialLabel" "Credential label" i.entityName 255 False
                    ,H.label [A.class "ais-field"] [H.span [] [H.text "New credential value"],H.input [A.type_ "password",A.name "secret",A.attribute "autocomplete" "new-password",A.attribute "required" "",A.attribute "maxlength" "16384",A.attribute "spellcheck" "false"] []]
                    ,submit actionLabel]]]
            else [H.p [A.class "ais-note"] [H.text "Key installation and rotation require a non-retired API-key account and provider."]])
         ++ (if count>0 then
            [H.node "details" [A.class "ais-admin-disclosure"] [H.node "summary" [] [H.text "Disable active credentials"],H.p [A.class "ais-note"] [H.text "This makes resource grants using this account ineligible until a new key is installed. Existing history is retained."],form i "disableCredentials" [H.button [A.class "ais-button",A.type_ "submit"] [H.text "Confirm disable all active credentials"]]]]
            else []))]

functionEditor : D.Editor -> List (Html msg)
functionEditor e =
    let
        i = e.identity
        c = e.config
        creating = i.editorKind == "newFunction"
    in
    [editorHeading i (if creating then "Add service function" else i.entityName)
    ,form i "saveFunction"
        [field "name" "Function dispatch label" i.entityName 120 (not creating)
        ,field "endpoint" "Endpoint" c.endpoint 4000 False
        ,area "pricingRule" "Pricing rule" c.pricingRule 4000
        ,area "privilegeRule" "Privilege rule" c.privilegeRule 4000
        ,area "categories" "Categories (JSON array of strings)" c.categories 4096
        ,H.p [A.class "ais-note"] [H.text "Each category is 1–32 characters. Example: [\"text-generation\"]. Rules are stored as configured, not interpreted by this editor."]
        ,statusField i.entityStatus,submit (if creating then "Register function" else "Save function")]
    ,H.p [A.class "ais-note"] [H.text "Function label remains fixed after registration because it selects adapter behaviour. Configuration does not implement or test an adapter."]]

editorView : D.Editor -> Html msg
editorView e = panel True (if List.member e.identity.editorKind ["account","newAccount"] then accountEditor e else functionEditor e)

commitView : D.Commit -> Html msg
commitView c = panel True
    [H.h2 [] [H.text "Change committed"],H.p [A.class "ais-feedback",A.attribute "role" "status"] [H.text c.committedMessage]
    ,H.p [A.class "ais-note"] [H.text "The tree shows the previous snapshot until reloaded. Reopen the saved configuration or reload provisioning."]
    ,H.div [A.class "ais-inline"] [openButton c.committedKind c.committedId "Open saved configuration",Ui.provisionButton "Reload tree"]]

errorView : String -> String -> Html msg
errorView code message = panel True
    [H.h2 [] [H.text "Operation not completed"],H.p [A.class "ais-feedback ais-error",A.attribute "role" "alert"] [H.text message],H.p [A.class "ais-note"] [H.text code],Ui.provisionButton "Reload tree"]
