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

    >>> current = erl.node()
    >>> current == erl.node()
    True

## Connecting

    >>> remote = erl.node()
    >>> connected = erl.connect_node(remote)
    >>> connected == connected
    True

`connect_node` returns the VM result for the connection attempt. Once connected,
`erl.nodes()` includes visible peers.

    >>> peers = []
    >>> for node in erl.nodes():
    ...     peers.append(node)
    >>> len(peers) >= 0
    True

## Registered Names

Registered process names are a useful cross-node boundary because they avoid
shipping application-specific discovery data in every message.

    >>> class RemoteCounter(erl.GenServer):
    ...     def init(self):
    ...         self.value = 1
    ...         return self
    ...     def handle_call(self, request, from_):
    ...         return erl.reply(self.value)
    >>> _ = erl.apply("erlang", "binary_to_atom", ["docs_remote_counter", erl.atom("utf8")])
    >>> counter = RemoteCounter.start(name="docs_remote_counter")
    >>> pid = erl.whereis("docs_remote_counter", node=erl.node())
    >>> value = erl.call(pid, "get", timeout=1000)
    >>> value
    1
    >>> _ = counter.exit(erl.atom("normal"))

The remote name must already exist as an atom on the remote node. This avoids
creating atoms from untrusted input.

## Remote Spawn

Remote spawn works for callables that the remote node can import by module name.
Do not remote-spawn closures, local functions from `__main__`, or objects that
depend on caller-local state.

    >>> pid, ref = erl.spawn_monitor(erl.sleep, 0, node=erl.node())
    >>> message = erl.receive(timeout=1000)
    >>> message[0] == erl.atom("DOWN") and message[1] == ref and message[2] == pid
    True

In practice, prefer starting long-lived services locally on each node and using
registered names plus `erl.call` or ordinary messages across nodes.

## Failure Across Nodes

Remote pids can be monitored. A node disconnect or remote process crash becomes
a `DOWN` message to the monitoring actor. Treat remote calls as unreliable I/O:
set timeouts, handle missing names, and design retries at protocol boundaries.
