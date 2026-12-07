module AiSrvAdmin.Config exposing (appId, apiHost, wsPath, wsUrl)
import Options exposing (RenderOptions)
appId : String
appId = "36a4c921-59dc-42b0-8fa2-5c9fd2bb2da1"
apiHost : String
apiHost = "ledna:8885"
wsPath : String
wsPath = "/ezwd/stream?sid={sid}"
wsUrl : RenderOptions -> String
wsUrl options =
    (if options.secureHttp then "wss://" else "ws://") ++ apiHost ++ wsPath
