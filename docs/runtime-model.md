# Runtime Model

Pyrlang programs run on the Erlang VM, so the unit of concurrency is a BEAM
process. Each Pyrlang actor has its own Python-style execution context, heap
references, imports, call stack, and mailbox.

That model is intentionally different from CPython threads:

- actors do not share mutable Python objects
- messages copy sendable values into the receiver
- failures are process-local unless a process is linked or monitored
- scheduling is handled by the BEAM
- long-running services are expected to be supervised

The result is Python syntax with Erlang-shaped concurrency boundaries.

    >>> value = {"count": 1}
    >>> value["count"] += 1
    >>> value["count"]
    2

## Actor-Local State

Objects are local to the actor that owns them. A list or dictionary can be
mutated freely inside one actor, but sending it to another actor sends a value,
not a shared reference. This is the most important rule for writing Pyrlang
services: communicate by messages and keep ownership clear.

    >>> import erlang as erl
    >>> parent = erl.self()
    >>> def worker(reply_to):
    ...     local = ["owned by worker"]
    ...     reply_to.send(("length", len(local)))
    >>> _pid = erl.spawn(worker, parent)
    >>> erl.receive(timeout=1000) == ("length", 1)
    True

## Mailboxes

Every actor has a mailbox. `receive` removes one matching message from that
mailbox. Selective receive can skip earlier messages and leave them for later.

    >>> _ = parent.send(("skip", 1))
    >>> _ = parent.send(("want", 2))
    >>> erl.receive(match=("want", erl.any()), timeout=1000) == ("want", 2)
    True
    >>> erl.receive(timeout=1000) == ("skip", 1)
    True

## Failure Boundaries

A plain spawned process can fail without crashing its parent. A monitor reports
the failure as a message. A link turns failure into a linked-process signal, and
`trap_exit(True)` converts that signal into a message.

Use monitors when one actor wants to observe another. Use links when lifetimes
are coupled and a supervisor or parent should see abnormal exits.

## Runtime Shape

Pyrlang keeps the Python surface where it helps: source files, classes,
functions, exceptions, imports, and doctest examples. It exposes Erlang features
where the BEAM model should stay visible: pids, refs, mailboxes, links,
monitors, supervisors, node names, and Mnesia tables.

The practical rule is simple: ordinary code can look like Python, but
concurrency code should name the BEAM concepts directly.
