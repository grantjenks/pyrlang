-module(pyrlang_supervisor_tests).

-include_lib("eunit/include/eunit.hrl").

one_for_one_permanent_child_restarts_test() ->
    pyrlang_heap:init(),
    Sup = pyrlang_supervisor:start([
        pyrlang_supervisor:child(worker, fun worker_loop/0, [])
    ]),
    [{worker, Pid1, permanent}] = pyrlang_supervisor:which_children(Sup),
    erlang:exit(Pid1, killed),
    timer:sleep(50),
    [{worker, Pid2, permanent}] = pyrlang_supervisor:which_children(Sup),
    ?assertNotEqual(Pid1, Pid2),
    ?assert(erlang:is_process_alive(Pid2)),
    ok = pyrlang_supervisor:stop(Sup).

temporary_child_is_not_restarted_test() ->
    pyrlang_heap:init(),
    Sup = pyrlang_supervisor:start([
        pyrlang_supervisor:child(temp, fun() -> ok end, [], temporary)
    ]),
    timer:sleep(50),
    ?assertEqual([], pyrlang_supervisor:which_children(Sup)),
    ok = pyrlang_supervisor:stop(Sup).

transient_child_restarts_only_after_abnormal_exit_test() ->
    pyrlang_heap:init(),
    Sup1 = pyrlang_supervisor:start([
        pyrlang_supervisor:child(worker, fun worker_loop/0, [], transient)
    ]),
    [{worker, NormalPid, transient}] = pyrlang_supervisor:which_children(Sup1),
    ok = pyrlang_actor:send(NormalPid, stop),
    timer:sleep(50),
    ?assertEqual([], pyrlang_supervisor:which_children(Sup1)),
    ok = pyrlang_supervisor:stop(Sup1),

    Sup2 = pyrlang_supervisor:start([
        pyrlang_supervisor:child(worker, fun worker_loop/0, [], transient)
    ]),
    [{worker, CrashPid, transient}] = pyrlang_supervisor:which_children(Sup2),
    erlang:exit(CrashPid, killed),
    timer:sleep(50),
    [{worker, RestartedPid, transient}] = pyrlang_supervisor:which_children(Sup2),
    ?assertNotEqual(CrashPid, RestartedPid),
    ok = pyrlang_supervisor:stop(Sup2).

one_for_all_restarts_siblings_test() ->
    pyrlang_heap:init(),
    Sup = pyrlang_supervisor:start(#{
        strategy => one_for_all,
        children => [
            pyrlang_supervisor:child(a, fun worker_loop/0, []),
            pyrlang_supervisor:child(b, fun worker_loop/0, [])
        ]
    }),
    Children1 = lists:sort(pyrlang_supervisor:which_children(Sup)),
    [{a, PidA1, permanent}, {b, PidB1, permanent}] = Children1,
    erlang:exit(PidA1, killed),
    timer:sleep(50),
    Children2 = lists:sort(pyrlang_supervisor:which_children(Sup)),
    [{a, PidA2, permanent}, {b, PidB2, permanent}] = Children2,
    ?assertNotEqual(PidA1, PidA2),
    ?assertNotEqual(PidB1, PidB2),
    ok = pyrlang_supervisor:stop(Sup).

restart_intensity_terminates_supervisor_test() ->
    pyrlang_heap:init(),
    Sup = pyrlang_supervisor:start(#{
        max_restarts => 1,
        max_seconds => 5,
        children => [
            pyrlang_supervisor:child(worker, fun worker_loop/0, [])
        ]
    }),
    Ref = erlang:monitor(process, Sup),
    [{worker, Pid1, permanent}] = pyrlang_supervisor:which_children(Sup),
    erlang:exit(Pid1, killed),
    timer:sleep(50),
    [{worker, Pid2, permanent}] = pyrlang_supervisor:which_children(Sup),
    erlang:exit(Pid2, killed),
    receive
        {'DOWN', Ref, process, Sup, {shutdown, restart_intensity}} -> ok
    after 1000 ->
        ?assert(false)
    end.

stop_and_restart_child_test() ->
    pyrlang_heap:init(),
    Sup = pyrlang_supervisor:start([
        pyrlang_supervisor:child(worker, fun worker_loop/0, [])
    ]),
    [{worker, Pid1, permanent}] = pyrlang_supervisor:which_children(Sup),
    ?assertEqual(ok, pyrlang_supervisor:stop_child(Sup, worker)),
    timer:sleep(50),
    ?assertEqual(false, erlang:is_process_alive(Pid1)),
    ?assertEqual([], pyrlang_supervisor:which_children(Sup)),
    {ok, Pid2} = pyrlang_supervisor:restart_child(Sup, worker),
    ?assert(erlang:is_process_alive(Pid2)),
    ?assertNotEqual(Pid1, Pid2),
    ok = pyrlang_supervisor:stop(Sup).

worker_loop() ->
    case pyrlang_actor:recv() of
        stop -> ok;
        _ -> worker_loop()
    end.
