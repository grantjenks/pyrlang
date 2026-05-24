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

```python
import erlang as erl

me = erl.self()
node = erl.node()
peers = erl.nodes()
```

## Spawning And Messaging

Use `spawn`, `spawn_link`, and `spawn_monitor` to start actors. Use `send` or the
pid `send` method to deliver messages.

```python
pid = erl.spawn(worker, arg1, arg2)
pid = erl.spawn_link(worker)
pid, ref = erl.spawn_monitor(worker)

erl.send(pid, ("work", 1))
pid.send(("work", 2))
```

Receive helpers:

- `receive(timeout=None, default=None, match=None)`
- `receive_match(pattern, timeout=None, default=None)`
- `receive_match_bindings(pattern, timeout=None, default=None)`
- `any()` for wildcard pattern parts
- `var(name)` for named pattern bindings

## Links And Monitors

Use links for coupled lifetimes and monitors for observation.

```python
erl.link(pid)
erl.unlink(pid)
ref = erl.monitor(pid)
erl.demonitor(ref)
erl.trap_exit(True)
erl.exit(pid, "shutdown")
```

Pid objects expose the common operations as methods:

```python
pid.send(message)
pid.link()
pid.unlink()
ref = pid.monitor()
pid.exit("shutdown")
```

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
