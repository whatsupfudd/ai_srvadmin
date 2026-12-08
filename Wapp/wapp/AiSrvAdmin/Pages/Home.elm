module AiSrvAdmin.Pages.Home exposing (default)
import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import Html.Extra as X
import Options exposing (RenderOptions)
import AiSrvAdmin.Domain.Catalogue as C
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Components.Overview as Overview

future : String -> Html msg
future section = H.button (Mx.invokeWithSwap "#ais-workspace" "aisPlanned" [("section",Mx.strL section)] [ A.type_ "button", A.class "ais-button ais-future" ]) [ H.text section ]

default : RenderOptions -> (List (Html msg),List (Html msg))
default options =
    ( [ H.div [ A.class "ais-app", A.id "ais-app" ]
        [ H.header [ A.class "ais-top" ] [ H.div [ A.class "ais-brand" ] [ H.span [ A.class "ais-mark" ] [ H.text "AI" ], H.strong [] [ H.text "AiSrvAdmin" ] ], H.span [ A.class "ais-environment" ] [ H.text "Development" ], H.button [ A.type_ "button", A.attribute "data-ais-theme" "", A.class "ais-button" ] [ H.text "Theme" ] ]
        , H.div [ A.class "ais-layout" ]
            [ H.nav [ A.class "ais-nav", A.attribute "aria-label" "Workspaces" ]
                [ H.h2 [] [ H.text "Administration" ], H.div [ A.class "ais-nav-list" ] (List.map (\c -> Ui.browse c (C.label c)) C.catalogues)
                , H.h2 [] [ H.text "Intelligence" ], H.div [ A.class "ais-nav-list" ] (Overview.openButton "Overview" :: List.map future ["Consumption", "Results", "Analysis"]) ]
            , Ui.initial
            ]
        ] ], [ X.script [ A.src (options.appRoot ++ "/js/aisrvadmin-ui.js"), A.type_ "module" ] "" ] )
