pick(X, List, Rest) :-
    nb_getval(checked, C),
    C1 is C + 1,
    nb_setval(checked, C1),
    select(X, List, Rest).

solution(S, E, N, D, M, O, R, Y) :-
    pick(S, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], R1),
    S =\= 0,
    pick(M, R1, R2),
    M =\= 0,
    pick(O, R2, R3),
    pick(N, R3, R4),
    pick(R, R4, R5),
    pick(D, R5, R6),
    pick(E, R6, R7),
    pick(Y, R7, _),
    SEND is 1000 * S + 100 * E + 10 * N + D,
    MORE is 1000 * M + 100 * O + 10 * R + E,
    MONEY is 10000 * M + 1000 * O + 100 * N + 10 * E + Y,
    SEND + MORE =:= MONEY.

main :-
    nb_setval(checked, 0),
    findall(S-E-N-D-M-O-R-Y, solution(S, E, N, D, M, O, R, Y), Solutions),
    length(Solutions, Count),
    nb_getval(checked, Checked),
    format("solutions: ~w~n", [Count]),
    forall(
        member(S-E-N-D-M-O-R-Y, Solutions),
        (   format("S=~w E=~w N=~w D=~w~n", [S, E, N, D]),
            format("M=~w O=~w R=~w Y=~w~n", [M, O, R, Y]),
            SEND is 1000 * S + 100 * E + 10 * N + D,
            MORE is 1000 * M + 100 * O + 10 * R + E,
            MONEY is 10000 * M + 1000 * O + 100 * N + 10 * E + Y,
            format("~w + ~w = ~w~n", [SEND, MORE, MONEY])
        )),
    format("checked partial assignments: ~w~n", [Checked]).
