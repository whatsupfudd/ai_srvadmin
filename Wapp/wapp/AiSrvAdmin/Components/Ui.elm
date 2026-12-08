module AiSrvAdmin.Components.Ui exposing (..)
import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Domain.Catalogue as C

region : List (Html msg) -> Html msg
region children = H.section [ A.id "ais-workspace", A.class "ais-workspace", A.attribute "aria-live" "polite" ] children

browse : C.Catalogue -> String -> Html msg
browse c title = H.button (Mx.invokeWithSwap "#ais-workspace" "aisBrowse" [ ("catalogue", Mx.strL (C.key c)) ] [ A.type_ "button", A.class "ais-button" ]) [ H.text title ]

provisionButton : String -> Html msg
provisionButton title = H.button (Mx.invokeWithSwap "#ais-workspace" "aisProvision" [] [ A.type_ "button", A.class "ais-button" ]) [ H.text title ]

statusLabel : Int -> String
statusLabel i =
    case i of
        1 -> "Enabled"
        2 -> "Disabled"
        3 -> "Retired"
        _ -> "Unknown (" ++ String.fromInt i ++ ")"

status : Int -> Html msg
status i = H.span [ A.class ("ais-status ais-status-" ++ String.fromInt i) ] [ H.text (statusLabel i) ]

providerForm : Maybe C.Row -> Html msg
providerForm mr =
    let
        p = Maybe.withDefault { id = "", name = "", detail = "", status = 2, note = "" } mr
        existing = not (String.isEmpty p.id)
        field name title value extra = H.label [ A.class "ais-field" ] [ H.span [] [ H.text title ], H.input ([ A.name name, A.value value, A.type_ "text" ] ++ extra) [] ]
    in
    H.form (Mx.invokeWithSwap "#ais-workspace" "aisSaveProvider" [] [ A.class "ais-form", A.attribute "method" "post" ])
        [ H.input [ A.type_ "hidden", A.name "id", A.value p.id ] []
        , field "name" "Provider dispatch name" p.name ([ A.attribute "required" "", A.attribute "maxlength" "120" ] ++ (if existing then [ A.attribute "readonly" "" ] else []))
        , H.label [ A.class "ais-field" ] [ H.span [] [ H.text "Description" ], H.textarea [ A.name "description", A.attribute "maxlength" "4000", A.attribute "rows" "3" ] [ H.text p.detail ] ]
        , H.label [ A.class "ais-field" ] [ H.span [] [ H.text "Catalogue status" ], H.select [ A.name "status" ] (List.map (\i -> H.option [ A.value (String.fromInt i), A.selected (i == p.status) ] [ H.text (statusLabel i) ]) [1,2,3]) ]
        , H.button [ A.class "ais-primary", A.type_ "submit" ] [ H.text (if existing then "Save provider" else "Register provider") ]
        ]

rowView : C.Catalogue -> C.Row -> Html msg
rowView c r = H.article [ A.class "ais-row" ]
    [ H.div [ A.class "ais-row-main" ] [ H.h3 [] [ H.text r.name ], H.p [] [ H.text r.detail ], H.p [ A.class "ais-note" ] [ H.text r.note ] ]
    , H.div [ A.class "ais-row-side" ] [ status r.status ]
    , H.node "details" [ A.class "ais-disclosure" ]
        ([ H.node "summary" [] [ H.text (if c == C.Providers then "Configure" else "Inspect identity") ], H.p [ A.class "ais-id" ] [ H.text r.id ] ] ++ (if c == C.Providers then [ providerForm (Just r) ] else []))
    ]

catalogueView : C.CatalogueResult -> Html msg
catalogueView result = region
    ([ H.header [ A.class "ais-heading" ]
        [ H.div [] [ H.h1 [] [ H.text (C.label result.catalogue) ], H.p [ A.class "ais-note" ] [ H.text (if result.notice == Nothing then String.fromInt (List.length result.rows) ++ " records" else "Committed change") ] ]
        , H.div [ A.class "ais-inline" ] [ provisionButton "Back to provisioning", browse result.catalogue "Reload catalogue" ]
        ]
    ] ++ (case result.notice of
        Just n -> [ H.p [ A.class "ais-feedback", A.attribute "role" "status" ] [ H.text n ] ]
        Nothing -> []
    ) ++ (if result.catalogue == C.Providers && result.notice == Nothing then
        [ H.node "details" [ A.class "ais-add" ] [ H.node "summary" [] [ H.text "+ Register provider" ], providerForm Nothing ] ] else []
    ) ++ (if List.isEmpty result.rows then [ H.p [ A.class "ais-empty" ] [ H.text "No records in this catalogue." ] ] else List.map (rowView result.catalogue) result.rows))

errorView : String -> String -> Html msg
errorView code msg = region
    [ H.h1 [] [ H.text "Operation not completed" ], H.p [ A.class "ais-feedback ais-error", A.attribute "role" "alert" ] [ H.text msg ], H.p [ A.class "ais-note" ] [ H.text code ], provisionButton "Open provisioning" ]

initial : Html msg
initial = region [ H.div [ A.class "ais-hero" ] [ H.p [ A.class "ais-note" ] [ H.text "AI Server / administration" ], H.h1 [] [ H.text "Manage your AI resources." ], H.p [] [ H.text "Configure services, inspect deployments and understand resource access from one workspace." ], provisionButton "Open provisioning" ] ]

planned : String -> Html msg
planned section = region [ H.h1 [] [ H.text section ], H.p [ A.class "ais-note" ] [ H.text "Scheduled after administrative feature validation." ], provisionButton "Back to provisioning" ]

providerCommitView : C.CatalogueResult -> Html msg
providerCommitView result = region
    ([ H.header [ A.class "ais-heading" ] [ H.h1 [] [ H.text "Provider saved" ], provisionButton "Return to provisioning" ]
     , H.p [ A.class "ais-feedback", A.attribute "role" "status" ] [ H.text (Maybe.withDefault "Provider change committed." result.notice) ]
     ] ++ List.map (rowView C.Providers) result.rows)
