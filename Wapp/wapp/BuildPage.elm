module BuildPage exposing (main)
import AppDef exposing (AppDef, defaultApp)
import Dict as D
import Html.StaticRender exposing (FunctionDef(..), run)
import Html.String exposing (Html)
import Options exposing (RenderOptions)
import RootLayout as Root
import AiSrvAdmin.MainFrame as Frame
import AiSrvAdmin.Pages.Home as Home

appDefinition : RenderOptions -> AppDef
appDefinition options =
    let
        base = defaultApp "AiSrvAdmin.title"
    in
    { base | description = "AiSrvAdmin.description", css = [ options.appRoot ++ "/css/aisrvadmin.css" ], isActive = True, bodyClass = Just "aisrvadmin-wapp", imports = [] }

page : RenderOptions -> Html msg
page options =
    let
        (children,scripts) = Home.default options
    in
    Root.default options (Frame.default options (children,scripts,appDefinition options))

main = run (D.fromList [("aisrvadmin", FullPage page)])
