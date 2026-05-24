# GenServer

`erl.GenServer` is the standard shape for a long-running actor with a request
protocol, local state, and lifecycle callbacks. It keeps the actor model visible
while removing the boilerplate of a manual receive loop.

    >>> import erlang as erl
    >>> class Counter(erl.GenServer):
    ...     def init(self, start=0):
    ...         self.n = start
    ...         return self
    ...     def handle_call(self, request, from_):
    ...         if request == "inc":
    ...             self.n += 1
    ...             return erl.reply(self.n)
    ...         if request == "get":
    ...             return erl.reply(self.n)
    ...         return erl.reply(None)
    ...     def handle_cast(self, message):
    ...         if message == "add":
    ...             self.n += 10
    ...         return erl.noreply()
    ...     def handle_info(self, message):
    ...         if message == "tick":
    ...             self.n += 100
    ...         return erl.noreply()
    >>> pid = Counter.start(1)
    >>> erl.call(pid, "inc", timeout=1000)
    2
    >>> _ = erl.cast(pid, "add")
    >>> _ = pid.send("tick")
    >>> erl.call(pid, "get", timeout=1000)
    112
    >>> _ = pid.exit(erl.atom("normal"))

## Starting

`start` creates an unlinked server. `start_link` creates a server linked to the
caller, which is the normal choice under a supervisor.

    >>> pid = Counter.start(0)
    >>> erl.call(pid, "get", timeout=1000)
    0
    >>> _ = pid.exit(erl.atom("normal"))
    >>> linked = Counter.start_link(0)
    >>> erl.call(linked, "get", timeout=1000)
    0
    >>> _ = linked.exit(erl.atom("normal"))
    >>> _ = erl.apply("erlang", "binary_to_atom", ["docs_counter", erl.atom("utf8")])
    >>> named = Counter.start_link(0, name="docs_counter")
    >>> erl.call("docs_counter", "get", timeout=1000)
    0

Registered names let callers use a stable address:

    >>> _ = erl.cast("docs_counter", "add")
    >>> erl.call("docs_counter", "get", timeout=1000)
    10
    >>> _ = named.exit(erl.atom("normal"))

## Callbacks

`init(*args, **kwargs)` runs inside the server actor. Return `self` after
initializing actor-local state.

`handle_call(request, from_)` handles synchronous requests. Return:

- `erl.reply(value)` to answer the caller
- `erl.stop(reason, value)` to stop and optionally answer

`handle_cast(message)` handles asynchronous requests. Return:

- `erl.noreply()` to keep running
- `erl.stop(reason)` to stop

`handle_info(message)` handles ordinary mailbox messages, including timer,
monitor, linked-exit, and Mnesia event messages.

`terminate(reason)` is optional. It runs before the server exits when the runtime
has a chance to call it.

## State

GenServer state is ordinary actor-local Python object state. Put it on `self`.
Do not expect other actors to observe mutations directly.

    >>> class Cache(erl.GenServer):
    ...     def init(self):
    ...         self.values = {}
    ...         return self
    >>> cache = Cache.start()
    >>> cache is not None
    True
    >>> _ = cache.exit(erl.atom("normal"))

## When To Use It

Use a GenServer when one actor owns state and other actors need to request or
notify changes. Use raw actors for tiny worker jobs and one-off protocols. Use
supervisors when the server should be restarted.
