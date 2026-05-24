-module(pyrlang_supervisor).

-export([
    child/3,
    child/4,
    child_call/5,
    start/1,
    start_link/1,
    which_children/1,
    stop_child/2,
    restart_child/2,
    stop/1
]).

-type restart() :: permanent | temporary | transient.
-type child_spec() :: #{
    id := term(),
    start := term(),
    args := [term()],
    kwargs => map(),
    start_type => spawn | call,
    restart := restart()
}.

-spec child(term(), fun(), [term()]) -> child_spec().
child(Id, Fun, Args) ->
    child(Id, Fun, Args, permanent).

-spec child(term(), fun(), [term()], restart()) -> child_spec().
child(Id, Fun, Args, Restart) when is_function(Fun), is_list(Args) ->
    #{id => Id, start => Fun, args => Args, kwargs => #{}, start_type => spawn, restart => Restart}.

-spec child_call(term(), term(), [term()], map(), restart()) -> child_spec().
child_call(Id, Start, Args, KwArgs, Restart) when is_list(Args), is_map(KwArgs) ->
    #{
        id => Id,
        start => Start,
        args => Args,
        kwargs => KwArgs,
        start_type => call,
        restart => Restart
    }.

-spec start([child_spec()] | map()) -> pid().
start(Config) ->
    start_common(Config, false).

-spec start_link([child_spec()] | map()) -> pid().
start_link(Config) ->
    start_common(Config, true).

start_common(Config, Linked) ->
    Parent = erlang:self(),
    Ref = erlang:make_ref(),
    Pid =
        case Linked of
            true -> pyrlang_actor:spawn_link(fun init/3, [Parent, Ref, Config]);
            false -> pyrlang_actor:spawn(fun init/3, [Parent, Ref, Config])
        end,
    MonitorRef = erlang:monitor(process, Pid),
    receive
        {pyrlang_supervisor_started, Ref, Pid} ->
            erlang:demonitor(MonitorRef, [flush]),
            Pid;
        {'DOWN', MonitorRef, process, Pid, Reason} ->
            erlang:error({supervisor_start_failed, Reason})
    after 5000 ->
        erlang:demonitor(MonitorRef, [flush]),
        erlang:exit(Pid, kill),
        erlang:error({supervisor_start_timeout, Config})
    end.

-spec which_children(pid()) -> [{term(), pid(), restart()}].
which_children(Sup) ->
    request(Sup, which_children).

-spec stop_child(pid(), term()) -> ok | {error, term()}.
stop_child(Sup, Id) ->
    request(Sup, {stop_child, Id}).

-spec restart_child(pid(), term()) -> {ok, pid()} | {error, term()}.
restart_child(Sup, Id) ->
    request(Sup, {restart_child, Id}).

-spec stop(pid()) -> ok.
stop(Sup) ->
    request(Sup, stop).

request(Sup, Request) ->
    Ref = erlang:make_ref(),
    Sup ! {pyrlang_supervisor_call, erlang:self(), Ref, Request},
    receive
        {pyrlang_supervisor_reply, Ref, Reply} -> Reply
    after 5000 ->
        erlang:error(timeout)
    end.

init(Parent, StartRef, Config0) ->
    erlang:process_flag(trap_exit, true),
    Config = normalize_config(Config0),
    Specs = maps:get(children, Config),
    Order = [maps:get(id, Spec) || Spec <- Specs],
    SpecsById = maps:from_list([{maps:get(id, Spec), Spec} || Spec <- Specs]),
    State0 = #{
        strategy => maps:get(strategy, Config),
        max_restarts => maps:get(max_restarts, Config),
        max_seconds => maps:get(max_seconds, Config),
        restart_times => [],
        order => Order,
        specs => SpecsById,
        children => #{},
        refs => #{}
    },
    State = lists:foldl(fun(Id, Acc) -> start_child_id(Id, Acc) end, State0, Order),
    Parent ! {pyrlang_supervisor_started, StartRef, erlang:self()},
    loop(State).

loop(State) ->
    receive
        {pyrlang_supervisor_call, From, Ref, which_children} ->
            From ! {pyrlang_supervisor_reply, Ref, child_summary(State)},
            loop(State);
        {pyrlang_supervisor_call, From, Ref, {stop_child, Id}} ->
            {Reply, State1} = stop_child_id(Id, State),
            From ! {pyrlang_supervisor_reply, Ref, Reply},
            loop(State1);
        {pyrlang_supervisor_call, From, Ref, {restart_child, Id}} ->
            {Reply, State1} = restart_child_id(Id, State),
            From ! {pyrlang_supervisor_reply, Ref, Reply},
            loop(State1);
        {pyrlang_supervisor_call, From, Ref, stop} ->
            stop_children(State),
            From ! {pyrlang_supervisor_reply, Ref, ok},
            ok;
        {'DOWN', MonitorRef, process, _Pid, Reason} ->
            loop(handle_down(MonitorRef, Reason, State));
        {'EXIT', _Pid, _Reason} ->
            loop(State)
    end.

normalize_config(Specs) when is_list(Specs) ->
    #{
        strategy => one_for_one,
        max_restarts => 3,
        max_seconds => 5,
        children => Specs
    };
normalize_config(Config) when is_map(Config) ->
    #{
        strategy => maps:get(strategy, Config, one_for_one),
        max_restarts => maps:get(max_restarts, Config, 3),
        max_seconds => maps:get(max_seconds, Config, 5),
        children => maps:get(children, Config, [])
    }.

start_child_id(Id, State) ->
    Spec = maps:get(Id, maps:get(specs, State)),
    start_child(Spec, State).

start_child(Spec, State0) ->
    #{id := Id} = Spec,
    Pid = start_child_pid(Spec),
    Ref = erlang:monitor(process, Pid),
    Child = #{spec => Spec, pid => Pid, ref => Ref},
    Children = maps:get(children, State0),
    Refs = maps:get(refs, State0),
    State0#{children := Children#{Id => Child}, refs := Refs#{Ref => Id}}.

start_child_pid(#{start_type := call, start := Start, args := Args, kwargs := KwArgs}) ->
    Pid = pyrlang_eval:call(Start, {call_args, Args, KwArgs}),
    true = is_pid(Pid),
    Pid;
start_child_pid(#{start := Fun, args := Args}) ->
    pyrlang_actor:spawn(Fun, Args).

handle_down(Ref, Reason, State0) ->
    Refs0 = maps:get(refs, State0),
    case maps:take(Ref, Refs0) of
        error ->
            State0;
        {Id, Refs1} ->
            Children0 = maps:get(children, State0),
            Child = maps:get(Id, Children0),
            Spec = maps:get(spec, Child),
            Children1 = maps:remove(Id, Children0),
            State1 = State0#{children := Children1, refs := Refs1},
            case should_restart(Spec, Reason) of
                true -> handle_restart(Id, State1);
                false -> State1
            end
    end.

should_restart(#{restart := temporary}, _Reason) ->
    false;
should_restart(#{restart := transient}, Reason) ->
    not normal_exit(Reason);
should_restart(#{restart := permanent}, _Reason) ->
    true.

normal_exit(normal) ->
    true;
normal_exit(shutdown) ->
    true;
normal_exit({shutdown, _Term}) ->
    true;
normal_exit(_Reason) ->
    false.

handle_restart(Id, State0) ->
    case record_restart(State0) of
        {ok, State1} ->
            restart_strategy_children(restart_ids(Id, State1), State1);
        {shutdown, State1} ->
            stop_children(State1),
            erlang:exit({shutdown, restart_intensity})
    end.

record_restart(State) ->
    MaxRestarts = maps:get(max_restarts, State),
    MaxSeconds = maps:get(max_seconds, State),
    Now = erlang:monotonic_time(millisecond),
    WindowStart = Now - (MaxSeconds * 1000),
    Recent = [Time || Time <- maps:get(restart_times, State), Time >= WindowStart],
    RestartTimes = [Now | Recent],
    case length(RestartTimes) > MaxRestarts of
        true -> {shutdown, State#{restart_times := RestartTimes}};
        false -> {ok, State#{restart_times := RestartTimes}}
    end.

restart_ids(Id, #{strategy := one_for_one}) ->
    [Id];
restart_ids(_Id, #{strategy := one_for_all, order := Order}) ->
    Order;
restart_ids(Id, #{strategy := rest_for_one, order := Order}) ->
    drop_until(Id, Order);
restart_ids(Id, _State) ->
    [Id].

drop_until(_Id, []) ->
    [];
drop_until(Id, [Id | Rest]) ->
    [Id | Rest];
drop_until(Id, [_Other | Rest]) ->
    drop_until(Id, Rest).

restart_strategy_children(Ids0, State0) ->
    Ids = [Id || Id <- Ids0, restartable_spec(maps:get(Id, maps:get(specs, State0)))],
    State1 = lists:foldl(fun stop_running_child/2, State0, Ids),
    lists:foldl(fun start_child_id/2, State1, Ids).

restartable_spec(#{restart := temporary}) ->
    false;
restartable_spec(_Spec) ->
    true.

stop_child_id(Id, State) ->
    case maps:is_key(Id, maps:get(children, State)) of
        true -> {ok, stop_running_child(Id, State)};
        false -> {{error, not_found}, State}
    end.

restart_child_id(Id, State) ->
    case {maps:is_key(Id, maps:get(specs, State)), maps:is_key(Id, maps:get(children, State))} of
        {false, _} ->
            {{error, not_found}, State};
        {true, true} ->
            {{error, running}, State};
        {true, false} ->
            State1 = start_child_id(Id, State),
            Child = maps:get(Id, maps:get(children, State1)),
            {{ok, maps:get(pid, Child)}, State1}
    end.

stop_running_child(Id, State0) ->
    Children0 = maps:get(children, State0),
    case maps:take(Id, Children0) of
        error ->
            State0;
        {Child, Children1} ->
            Ref = maps:get(ref, Child),
            _ = erlang:demonitor(Ref, [flush]),
            erlang:exit(maps:get(pid, Child), shutdown),
            Refs1 = maps:remove(Ref, maps:get(refs, State0)),
            State0#{children := Children1, refs := Refs1}
    end.

child_summary(State) ->
    [
        {Id, maps:get(pid, Child), maps:get(restart, maps:get(spec, Child))}
     || {Id, Child} <- maps:to_list(maps:get(children, State))
    ].

stop_children(State) ->
    lists:foreach(
        fun({_Id, Child}) ->
            erlang:exit(maps:get(pid, Child), shutdown)
        end,
        maps:to_list(maps:get(children, State))
    ).
