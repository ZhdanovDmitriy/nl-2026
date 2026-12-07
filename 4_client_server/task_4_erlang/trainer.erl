-module(trainer).
-export([main/0]).

-define(PORT, 5004).

main() ->
    Texts = load_texts(),
    io:format("listening on tcp ~p, ~p sentences~n", [?PORT, length(Texts)]),
    {ok, Listen} = gen_tcp:listen(?PORT, [binary, {packet, line}, {reuseaddr, true}, {active, false}]),
    accept_loop(Listen, Texts).

accept_loop(Listen, Texts) ->
    {ok, Socket} = gen_tcp:accept(Listen),
    Pid = spawn(fun() -> client_loop(Socket, Texts, 1, 0, 0.0) end),
    ok = gen_tcp:controlling_process(Socket, Pid),
    accept_loop(Listen, Texts).

load_texts() ->
    case file:read_file("texts.txt") of
        {ok, Binary} ->
            Lines = [trim(binary_to_list(Line)) || Line <- binary:split(Binary, <<"\n">>, [global])],
            Filtered = [Line || Line <- Lines, Line =/= []],
            case Filtered of
                [] -> builtin_texts();
                _ -> Filtered
            end;
        _ ->
            builtin_texts()
    end.

builtin_texts() ->
    ["the quick brown fox jumps over the lazy dog",
     "programming in erlang is fun",
     "practice makes perfect"].

trim(Text) ->
    string:trim(Text).

client_loop(Socket, Texts, Round, Errors, AccuracySum) ->
    Text = lists:nth(((Round - 1) rem length(Texts)) + 1, Texts),
    ok = gen_tcp:send(Socket, ["SENTENCE ", Text, "\n"]),
    Started = erlang:monotonic_time(millisecond),
    case gen_tcp:recv(Socket, 0) of
        {ok, Data} ->
            Answer = trim(binary_to_list(Data)),
            case string:uppercase(Answer) of
                "QUIT" ->
                    send_summary(Socket, Round - 1, Errors, AccuracySum),
                    gen_tcp:close(Socket);
                _ ->
                    Distance = levenshtein(Answer, Text),
                    Elapsed = erlang:monotonic_time(millisecond) - Started,
                    Accuracy = accuracy(Answer, Text, Distance),
                    Reply = io_lib:format(
                        "RESULT correct=~s errors=~p accuracy=~.1f time_ms=~p~n",
                        [atom_to_list(Distance =:= 0), Distance, Accuracy, Elapsed]),
                    ok = gen_tcp:send(Socket, Reply),
                    client_loop(Socket, Texts, Round + 1, Errors + Distance, AccuracySum + Accuracy)
            end;
        {error, _} ->
            ok
    end.

accuracy(_Answer, Text, Distance) ->
    Length = max(length(Text), 1),
    Percent = 100.0 * (1.0 - Distance / Length),
    max(0.0, Percent).

send_summary(Socket, Rounds, Errors, AccuracySum) ->
    Average = case Rounds of
                  0 -> 0.0;
                  _ -> AccuracySum / Rounds
              end,
    Reply = io_lib:format("SUMMARY rounds=~p errors=~p avg_accuracy=~.1f~n", [Rounds, Errors, Average]),
    gen_tcp:send(Socket, Reply).

levenshtein(Left, Right) ->
    LA = list_to_tuple(Left),
    RA = list_to_tuple(Right),
    M = tuple_size(LA),
    N = tuple_size(RA),
    Row0 = maps:from_list([{{0, J}, J} || J <- lists:seq(0, N)]),
    Table = lists:foldl(
        fun(I, Acc) ->
            Start = Acc#{{I, 0} => I},
            lists:foldl(fun(J, Inner) -> cell(I, J, LA, RA, Inner) end, Start, lists:seq(1, N))
        end,
        Row0,
        lists:seq(1, M)),
    maps:get({M, N}, Table).

cell(I, J, LA, RA, Table) ->
    Cost = case element(I, LA) =:= element(J, RA) of
               true -> 0;
               false -> 1
           end,
    Delete = maps:get({I - 1, J}, Table) + 1,
    Insert = maps:get({I, J - 1}, Table) + 1,
    Substitute = maps:get({I - 1, J - 1}, Table) + Cost,
    Table#{{I, J} => lists:min([Delete, Insert, Substitute])}.
