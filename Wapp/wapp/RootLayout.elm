module RootLayout exposing (default)
import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Extra as X
import AppDef exposing (AppDef)
import Options exposing (RenderOptions)
import Fuddle.Locales as L

default : RenderOptions -> (List (Html msg), List (Html msg), AppDef) -> Html msg
default rtOpts (children, scripts, appDef) =
    X.html [ A.lang rtOpts.locale, A.dir (L.directionFor rtOpts.locale), A.class "dark" ]
        [ headR appDef, bodyR rtOpts appDef children scripts ]

headR appDef =
    X.head [] <|
        [ X.title [] <| L.l appDef.title
        , X.style [ A.attribute "data-emotion" "cl-internal", A.attribute "nonce" "", A.attribute "data-s" "" ] []
        , X.meta [ X.name "description", X.content <| L.ls appDef.description ]
        , X.meta [ X.charset "utf-8" ]
        , X.meta [ A.name "viewport", X.content "width=device-width, initial-scale=1" ]
        , X.link [ A.href "https://fonts.googleapis.com", A.rel "preconnect" ]
        , X.link [ A.href "https://fonts.gstatic.com", A.rel "preconnect" ]
        , X.link [ A.href "https://fonts.googleapis.com/css2?family=Inter:wght@300;400;500;600;700;800;900&display=swap", A.rel "stylesheet" ]
        , X.script [ A.src "https://cdn.jsdelivr.net/npm/lucide@0.469.0/dist/umd/lucide.js" ] ""
        ]
        ++ List.map (\cssUrl -> X.link [ A.href cssUrl, A.rel "stylesheet", X.async ]) appDef.css
        ++ (if appDef.isActive then
                [ X.script [ A.src "https://unpkg.com/htmx.org@1.9.12/dist/htmx.min.js", X.crossOrigin "anonymous", X.defer ] ""
                , X.script [ A.src "https://unpkg.com/htmx.org@1.9.12/dist/ext/ws.js", X.crossOrigin "anonymous", X.defer ] ""
                ]
            else [])
        ++ (case appDef.imports of
                [] -> []
                _ -> [ makeImportMap appDef.imports ])

makeImportMap importList =
    let
        refDefs = List.map (\(label,url) -> "\"" ++ label ++ "\":\"" ++ url ++ "\"") importList
        jsObjDef = "{ \"imports\" : {" ++ String.concat (List.intersperse "," refDefs) ++ " }}"
    in
    X.script [ A.type_ "importmap" ] jsObjDef

bodyR rtOpts appDef children scripts =
    let
        bodyClasses = case appDef.bodyClass of
            Nothing -> []
            Just aClass -> [ A.class aClass ]
        runtimeScript = X.script [ A.src (rtOpts.appRoot ++ "/js/easyWordy_v2.js"), A.type_ "module" ] ""
    in
    X.body bodyClasses (children ++ [ runtimeScript ] ++ scripts)
