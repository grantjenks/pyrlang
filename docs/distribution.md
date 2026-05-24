# Distribution

Pyrlang can participate in Erlang distribution. Connected nodes can resolve
registered names, send messages to remote pids, monitor remote processes, and
run remote callables when the callable is importable on the remote node.

    >>> import erlang as erl
    >>> erl.node() == erl.node()
    True
    >>> len(erl.nodes()) >= 0
    True

## Node Names

Distribution depends on Erlang node names and cookies. Start Pyrlang in the same
runtime environment you would use for Erlang distribution: named nodes, matching
cookies, and reachable hostnames.

The current node name is:

```python
import erlang as erl

current = erl.node()
```

## Connecting

```python
remote = "worker@127.0.0.1"
connected = erl.connect_node(remote)
```

`connect_node` returns the VM result for the connection attempt. Once connected,
`erl.nodes()` includes visible peers.

```python
for node in erl.nodes():
    print(node)
```

## Registered Names

Registered process names are a useful cross-node boundary because they avoid
shipping application-specific discovery data in every message.

```python
pid = erl.whereis("remote_counter", node="worker@127.0.0.1")
value = erl.call(pid, "get", timeout=5000)
```

The remote name must already exist as an atom on the remote node. This avoids
creating atoms from untrusted input.

## Remote Spawn

Remote spawn works for callables that the remote node can import by module name.
Do not remote-spawn closures, local functions from `__main__`, or objects that
depend on caller-local state.

```python
import erlang as erl
from myapp import workers

pid, ref = erl.spawn_monitor(workers.report, erl.self(), node="worker@127.0.0.1")
message = erl.receive(timeout=5000)
```

In practice, prefer starting long-lived services locally on each node and using
registered names plus `erl.call` or ordinary messages across nodes.

## Failure Across Nodes

Remote pids can be monitored. A node disconnect or remote process crash becomes
a `DOWN` message to the monitoring actor. Treat remote calls as unreliable I/O:
set timeouts, handle missing names, and design retries at protocol boundaries.
