module AiSrvAdmin.MainFrame exposing (default)

import AppDef exposing (AppDef)
import Html.String exposing (..)
import Html.String as H
import Html.String.Attributes exposing (..)
import Options exposing (RenderOptions)
import AiSrvAdmin.Config as Cf

ewApiBase : Bool -> String -> String
ewApiBase isSecure hostURI =
    (if isSecure then "https" else "http") ++ "://" ++ hostURI

default : RenderOptions -> ( List (Html msg), List (Html msg), AppDef ) -> ( List (Html msg), List (Html msg), AppDef )
default rtOpts (children, scripts, appDef) =
    ( [ div
            [ id "ew-wapp-root"
            , attribute "data-ew-app-id" Cf.appId
            , attribute "data-ew-api-base" (ewApiBase rtOpts.secureHttp Cf.apiHost)
            , attribute "data-ew-ws-path" Cf.wsPath
            ]
            [ authGate
            , div [ id "wsConnector", attribute "hx-disable" "" ] [ div [ id "mainContainer", attribute "hidden" "" ] children ]
            , authDialog
            ]
      ]
    , scripts
    , appDef
    )

authGate : Html msg
authGate =
    div [ id "wapp-auth-gate", class "wapp-auth-gate" ]
        [ h2 [] [ text "Welcome to AiSrvAdmin" ]
        , p [] [ text "Sign in to open the EasyWordy workspace." ]
        , button [ type_ "button", attribute "data-ew-auth-open" "signin" ] [ text "Sign in" ]
        , button [ type_ "button", attribute "data-ew-auth-open" "signup" ] [ text "Create account" ]
        ]

authDialog : Html msg
authDialog =
    H.node "dialog" [ id "ewAuthDialog", class "ew-auth-dialog", attribute "aria-label" "Account authentication" ]
        [ button [ type_ "button", attribute "data-ew-auth-close" "", class "ew-auth-close" ] [ text "Close" ]
        , div [ id "auth_modal_content", attribute "aria-live" "polite" ] []
        ]
