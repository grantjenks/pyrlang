# Erlang API Surface

The `erlang` proxy is intentionally small. It exposes the BEAM features Pyrlang
programs need for actors, OTP-style services, distribution, and Mnesia without
turning the whole Erlang standard library into Python syntax.

    >>> import erlang as erl
    >>> ref = erl.make_ref()
    >>> ref == ref
    True

## Actor Identity

`erl.self()` returns the current actor pid. `erl.node()` returns the current node
name, and `erl.nodes()` returns currently connected nodes.

    >>> me = erl.self()
    >>> current_node = erl.node()
    >>> peers = erl.nodes()
    >>> me == erl.self() and current_node == erl.node() and len(peers) >= 0
    True

## Spawning And Messaging

Use `spawn`, `spawn_link`, and `spawn_monitor` to start actors. Use `send` or the
pid `send` method to deliver messages.

    >>> def api_worker(reply_to, value):
    ...     reply_to.send(("work", value))
    >>> pid = erl.spawn(api_worker, erl.self(), 1)
    >>> erl.receive_match(("work", 1), 1000) == ("work", 1)
    True
    >>> pid, ref = erl.spawn_monitor(api_worker, erl.self(), 2)
    >>> erl.receive_match(("work", 2), 1000) == ("work", 2)
    True
    >>> down = erl.receive(timeout=1000)
    >>> down[0] == erl.atom("DOWN") and down[1] == ref and down[2] == pid
    True
    >>> _ = erl.send(erl.self(), ("work", 3))
    >>> erl.receive_match(("work", 3), 1000) == ("work", 3)
    True

Receive helpers:

- `receive(timeout=None, default=None, match=None)`
- `receive_match(pattern, timeout=None, default=None)`
- `receive_match_bindings(pattern, timeout=None, default=None)`
- `any()` for wildcard pattern parts
- `var(name)` for named pattern bindings

## Links And Monitors

Use links for coupled lifetimes and monitors for observation.

    >>> def waiting_worker():
    ...     erl.receive()
    >>> pid = erl.spawn(waiting_worker)
    >>> _ = erl.link(pid)
    >>> _ = erl.unlink(pid)
    >>> ref = erl.monitor(pid)
    >>> _ = erl.demonitor(ref)
    >>> _ = erl.exit(pid, "shutdown")
    >>> True
    True

Pid objects expose the common operations as methods:

    >>> pid = erl.spawn(waiting_worker)
    >>> _ = pid.link()
    >>> _ = pid.unlink()
    >>> ref = pid.monitor()
    >>> _ = erl.demonitor(ref)
    >>> _ = pid.send(("shutdown",))
    >>> True
    True

## GenServer Helpers

`erl.GenServer` is the base class. The helper functions return explicit result
objects understood by the runtime:

- `call(server, request, timeout=5000)`
- `cast(server, request)`
- `reply(value)`
- `noreply()`
- `stop(reason="normal", value=None)`

Server addresses can be pids or registered names where the operation supports
names.

## Supervisor Helpers

Pyrlang exposes a compact supervisor surface:

- `child(id, start=callable, args=[], restart="permanent", name=None)`
- `supervise(children=[...], strategy="one_for_one", max_restarts=3, max_seconds=5)`
- `which_children(supervisor)`
- `stop_child(supervisor, id)`
- `restart_child(supervisor, id)`

## Distribution Helpers

Use `connect_node(node)` and `disconnect_node(node)` for peer node management.
`whereis(name, node=remote_node)` resolves a registered process on another
node. Distributed spawn is available when the callable can be loaded by module
name on the remote node.

## System Message Classes

The message classes are normal Python-style objects used to make OTP-shaped
protocols more readable:

- `Call(ref, reply_to, request)`
- `Reply(ref, value)`
- `Down(ref, pid, reason)`
- `Exit(pid, reason)`

They can be constructed directly and used with `match` statements.

## Mnesia

`from erlang import mnesia` exposes a curated Mnesia API:

- schema and lifecycle: `schema_exists`, `create_schema`, `start`, `stop`
- tables: `create_table`, `wait_for_tables`, `add_table_copy`, `del_table_copy`
- data: `read`, `write`, `delete`
- transactions: `transaction`, `safe_transaction`
- events: `subscribe`, `table_events`
