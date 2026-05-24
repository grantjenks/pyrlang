# System Messages

Pyrlang keeps common BEAM protocol messages readable by exposing small message
classes from `erlang`: `Call`, `Reply`, `Down`, and `Exit`.

    >>> from erlang import Reply
    >>> reply = Reply(ref="abc", value=42)
    >>> reply.ref == "abc" and reply.value == 42
    True

These classes are useful when a protocol should be explicit but still feel like
Python code.

## `Call`

`Call(ref, reply_to, request)` represents a request that expects a reply. The
`ref` correlates the reply to the request. `reply_to` is the pid that should
receive the reply.

    >>> from erlang import Call, make_ref, self
    >>> message = Call(ref=make_ref(), reply_to=self(), request=("get", "state"))
    >>> message.reply_to == self() and message.request == ("get", "state")
    True

## `Reply`

`Reply(ref, value)` carries the response for a call.

    >>> result = {"status": "ok"}
    >>> reply = Reply(ref=message.ref, value=result)
    >>> _ = message.reply_to.send(reply)
    >>> import erlang as erl
    >>> received = erl.receive(timeout=1000)
    >>> received.ref == message.ref and received.value["status"] == "ok"
    True

`erl.GenServer` and `erl.call` handle this shape for the common server case, so
most application code should use those helpers instead of hand-writing the
protocol.

## `Down`

`Down(ref, pid, reason)` is the Python-style wrapper for monitor results.
Low-level monitor messages from the BEAM also arrive as tuple-shaped messages
whose first element is the atom `DOWN`.

    >>> import erlang as erl
    >>> def worker():
    ...     return "done"
    >>> pid, ref = erl.spawn_monitor(worker)
    >>> message = erl.receive(timeout=1000)
    >>> matched = message[0] == erl.atom("DOWN") and message[1] == ref and message[2] == pid
    >>> matched
    True

Constructed message classes can also be used in ordinary Python code:

    >>> from erlang import Down
    >>> down = Down(ref="r1", pid="pid", reason="normal")
    >>> down.ref == "r1" and down.reason == "normal"
    True

## `Exit`

`Exit(pid, reason)` represents an exit signal as a structured value. When
`trap_exit(True)` is enabled, linked-process exits arrive in the mailbox instead
of killing the current actor.

    >>> _ = erl.trap_exit(True)
    >>> def linked_worker():
    ...     erl.receive()
    >>> pid = erl.spawn_link(linked_worker)
    >>> _ = erl.exit(pid, "shutdown")
    >>> message = erl.receive(timeout=1000)
    >>> _ = erl.trap_exit(False)
    >>> message[0] == erl.atom("EXIT") and message[1] == pid
    True

## Matching Style

Use system message classes for protocols you own. Use tuple matching for raw VM
messages such as monitor and Mnesia events. That keeps the boundary clear:
application protocol messages are objects, VM notifications are direct BEAM
shapes translated into Pyrlang values.
