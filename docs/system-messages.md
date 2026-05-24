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

```python
from erlang import Call, make_ref, self

message = Call(ref=make_ref(), reply_to=self(), request=("get", "state"))
```

## `Reply`

`Reply(ref, value)` carries the response for a call.

```python
from erlang import Reply

reply = Reply(ref=call.ref, value=result)
call.reply_to.send(reply)
```

`erl.GenServer` and `erl.call` handle this shape for the common server case, so
most application code should use those helpers instead of hand-writing the
protocol.

## `Down`

`Down(ref, pid, reason)` is the Python-style wrapper for monitor results.
Low-level monitor messages from the BEAM also arrive as tuple-shaped messages
whose first element is the atom `DOWN`.

```python
import erlang as erl

pid, ref = erl.spawn_monitor(worker)
message = erl.receive(timeout=5000)
match message:
    case (tag, got_ref, got_pid, reason) if tag == erl.atom("DOWN"):
        assert got_ref == ref
        assert got_pid == pid
```

Constructed message classes can also be used in ordinary Python code:

    >>> from erlang import Down
    >>> down = Down(ref="r1", pid="pid", reason="normal")
    >>> down.ref == "r1" and down.reason == "normal"
    True

## `Exit`

`Exit(pid, reason)` represents an exit signal as a structured value. When
`trap_exit(True)` is enabled, linked-process exits arrive in the mailbox instead
of killing the current actor.

```python
import erlang as erl

erl.trap_exit(True)
pid = erl.spawn_link(worker)
message = erl.receive(timeout=5000)
erl.trap_exit(False)
```

## Matching Style

Use system message classes for protocols you own. Use tuple matching for raw VM
messages such as monitor and Mnesia events. That keeps the boundary clear:
application protocol messages are objects, VM notifications are direct BEAM
shapes translated into Pyrlang values.
