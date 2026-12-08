port module Tests.Overview exposing (main)

import AiSrvAdmin.Domain.Overview as O
import Json.Decode as D
import Json.Encode as E
import Platform

port report : E.Value -> Cmd msg

check : String -> Bool -> E.Value
check label ok = E.object [("label", E.string label), ("ok", E.bool ok)]

acceptedFixture : E.Value -> Bool
acceptedFixture raw =
    case D.decodeValue O.responseDecoder raw of
        Ok (O.Accepted v) -> v.period == O.LastHour && v.invocations.invTotal == "2" && v.structured.scSuccessPct == Nothing && List.length v.buckets == 12 && List.length v.providers == 2 && v.inventory.grantsIneligible == "1"
        _ -> False

rejected : String -> String -> Bool
rejected json expected =
    case D.decodeString O.responseDecoder json of
        Ok (O.Rejected code _) -> code == expected
        _ -> False

main : Program E.Value () Never
main = Platform.worker
    { init = \raw -> ((), report (E.list identity
        [ check "full overview fixture" (acceptedFixture raw)
        , check "invalid period" (D.decodeString O.periodDecoder "\"2h\"" |> Result.toMaybe |> (==) Nothing)
        , check "precision-safe count" (D.decodeString O.count "\"9007199254740993\"" == Ok "9007199254740993")
        , check "reject numeric count" (D.decodeString O.count "3" |> Result.toMaybe |> (==) Nothing)
        , check "reject negative count" (D.decodeString O.count "\"-1\"" |> Result.toMaybe |> (==) Nothing)
        , check "undefined success share" (D.decodeString O.percentage "null" == Ok Nothing)
        , check "reject invalid percentage" (D.decodeString O.percentage "\"101\"" |> Result.toMaybe |> (==) Nothing)
        , check "application failure" (rejected "{\"ok\":false,\"code\":\"database_error\",\"message\":\"test\"}" "database_error")
        , check "host failure" (rejected "{\"msg\":\"test\"}" "host_error")
        , check "missing projection fields" (D.decodeString O.responseDecoder "{\"ok\":true,\"data\":{}}" |> Result.toMaybe |> (==) Nothing)
        ]))
    , update = \msg _ -> never msg
    , subscriptions = \_ -> Sub.none
    }
