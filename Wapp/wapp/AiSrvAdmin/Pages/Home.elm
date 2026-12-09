module AiSrvAdmin.Pages.Home exposing (default)
import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Extra as X
import Options exposing (RenderOptions)
import AiSrvAdmin.Components.Ui as Ui
import AiSrvAdmin.Components.Overview as Overview
import AiSrvAdmin.Components.Activity as Activity
import AiSrvAdmin.Components.Usage as Usage
import AiSrvAdmin.Components.Finance as Finance

import AiSrvAdmin.Components.Asset as Asset

default : RenderOptions -> (List (Html msg),List (Html msg))
default options =
    ( [ H.div [ A.class "ais-app", A.id "ais-app" ]
        [ H.header [ A.class "ais-top" ] [ H.div [ A.class "ais-brand" ] [ H.span [ A.class "ais-mark" ] [ H.text "AI" ], H.strong [] [ H.text "AiSrvAdmin" ] ], H.span [ A.class "ais-environment" ] [ H.text "Development" ], H.button [ A.type_ "button", A.attribute "data-ais-theme" "", A.class "ais-button" ] [ H.text "Theme" ] ]
        , H.div [ A.class "ais-layout" ]
            [ H.nav [ A.class "ais-nav", A.attribute "aria-label" "Workspaces" ]
                [ H.h2 [] [ H.text "Workspaces" ], H.div [ A.class "ais-nav-list" ] ([Ui.provisionButton "Provisioning", Overview.openButton "Overview", Activity.openButton "Activity", Usage.openButton "Consumption", Finance.openButton "Analysis", Asset.openButton "Assets"]) ]
            , Ui.initial
            ]
        ] ], [ X.script [ A.src (options.appRoot ++ "/js/aisrvadmin-ui.js"), A.type_ "module" ] "" ] )
