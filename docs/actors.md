# Actors

Actors are the low-level concurrency primitive. Use them for independent work,
mailbox protocols, one-off background tasks, and as the implementation base for
higher-level GenServer services.

    >>> import erlang as erl
    >>> parent = erl.self()
    >>> _ = parent.send(("hello", 42))
    >>> erl.receive(timeout=1000) == ("hello", 42)
    True

## Spawn

`erl.spawn(callable, *args, **kwargs)` starts a new actor and calls the Python
callable in that actor. The return value of the callable is not sent anywhere by
default; send a message when a result matters.

    >>> def worker(reply_to, value):
    ...     reply_to.send(("result", value + 1))
    >>> _pid = erl.spawn(worker, parent, 9)
    >>> erl.receive(timeout=1000) == ("result", 10)
    True

Use `spawn_link` when the new actor should be linked to the caller. Use
`spawn_monitor` when the caller wants a `DOWN` message without linking lifetimes.

    >>> def quick():
    ...     return "done"
    >>> pid, ref = erl.spawn_monitor(quick)
    >>> down = erl.receive(timeout=1000)
    >>> down[0] == erl.atom("DOWN") and down[1] == ref and down[2] == pid
    True

## Receive

`receive` removes a message from the current actor mailbox. With no timeout it
waits indefinitely. With a timeout and default value, it returns the default when
no matching message arrives.

    >>> erl.receive(0, "empty")
    'empty'

Keyword arguments are clearer in application code:

    >>> message = erl.receive(timeout=0, default=("timeout",))
    >>> message == ("timeout",)
    True

## Selective Receive

Patterns let an actor wait for the message it needs while leaving other mailbox
entries in place.

    >>> _ = erl.send(parent, ("skip", 1))
    >>> _ = erl.send(parent, ("want", 2))
    >>> erl.receive_match(("want", erl.any()), 1000) == ("want", 2)
    True
    >>> erl.receive(timeout=1000) == ("skip", 1)
    True

Named variables bind values out of a matched message.

    >>> _ = erl.send(parent, ("data", 123))
    >>> matched = erl.receive_match_bindings(("data", erl.var("payload")), 1000)
    >>> matched[0] == ("data", 123) and matched[1]["payload"] == 123
    True

Use selective receive carefully in long-running actors. Leaving many skipped
messages in a mailbox can make later receives more expensive and harder to
reason about.

## Timers

`send_after` schedules a message to be sent later.

    >>> timer_ref = erl.send_after(10, erl.self(), ("tick",))
    >>> timer_ref == timer_ref
    True
    >>> erl.receive(timeout=1000) == ("tick",)
    True

The timeout is in milliseconds, matching Erlang conventions.

## Links, Monitors, And Exit Signals

Monitors are one-way observations. Links are bidirectional lifetime coupling.

    >>> pid, ref = erl.spawn_monitor(quick)
    >>> down = erl.receive_match((erl.atom("DOWN"), ref, pid, erl.any()), 1000)
    >>> down[0] == erl.atom("DOWN") and down[1] == ref and down[2] == pid
    True

When trapping exits, linked-process exits arrive as mailbox messages instead of
crashing the current actor.

    >>> erl.trap_exit(True)
    False
    >>> def linked_worker():
    ...     erl.receive()
    >>> pid = erl.spawn_link(linked_worker)
    >>> _ = erl.exit(pid, "boom")
    >>> message = erl.receive(timeout=1000)
    >>> _ = erl.trap_exit(False)
    >>> message[0] == erl.atom("EXIT") and message[1] == pid and message[2] == "boom"
    True

Prefer supervisors for production restart policy. Use raw links and monitors
for small protocols and tests.
