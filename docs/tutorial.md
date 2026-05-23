# Tutorial

Pyrlang source looks like Python, but it is executed by the Pyrlang runtime on
the Erlang VM. Start with ordinary expressions, names, functions, and objects,
then reach for `import erlang` when a program needs BEAM concurrency.

Run a file with:

    ./bin/pyrlang path/to/program.py

Run a module or package `__main__.py` with:

    ./bin/pyrlang -m package_name arg1 arg2

The examples in these docs are doctests. They intentionally use indented prompt
blocks instead of fenced Markdown blocks because the existing Python `doctest`
module reads the Markdown file directly.

    >>> total = 1 + 2 * 3
    >>> total
    7

## Values And Functions

Pyrlang supports the Python-shaped values needed by the runtime and web stack:
numbers, strings, tuples, lists, dictionaries, classes, functions, exceptions,
and enough standard library behavior to load real Python modules.

    >>> name = "pyrlang"
    >>> name.upper()
    'PYRLANG'

    >>> def add(left, right):
    ...     return left + right
    >>> add(2, 5)
    7

Mutable objects are local to the actor that owns them. When values are sent to
another actor, Pyrlang copies sendable data into the receiving actor.

    >>> values = [1, 2]
    >>> values.append(3)
    >>> values == [1, 2, 3]
    True

## The Erlang Proxy Module

`import erlang` is special. It is a Pyrlang builtin/proxy module, not a normal
CPython package. Importing it exposes selected BEAM runtime operations with
Python syntax: actor identity, spawning, message passing, timers, links,
monitors, GenServer helpers, supervisor helpers, distribution, and Mnesia.

Most programs import it with an alias:

    >>> import erlang as erl
    >>> erl.node() == erl.node()
    True

The current actor is available as a pid. Pids are BEAM process identifiers, and
Pyrlang exposes convenience methods on them for common actor operations.

    >>> parent = erl.self()
    >>> parent == erl.self()
    True

    >>> _ = parent.send(("hello", 42))
    >>> erl.receive() == ("hello", 42)
    True

## Spawning Actors

`erl.spawn` starts a new BEAM process that runs a Python callable in its own
Pyrlang actor context. Arguments are copied into the new actor.

    >>> def worker(reply_to):
    ...     reply_to.send(("worker", 7))
    >>> pid = erl.spawn(worker, parent)
    >>> erl.receive() == ("worker", 7)
    True

Receiving can use a timeout and default value. This is the basic building block
for actors that wait for work without blocking forever.

    >>> erl.receive(0, "empty")
    'empty'

## What To Learn Next

The rest of the guide will build from this base:

- raw actors: `spawn`, `send`, `receive`, selective receive, links, and monitors
- system messages: `Call`, `Reply`, `Down`, and `Exit`
- GenServer-style classes
- supervisors and restart strategies
- distributed nodes
- Mnesia tables and transactions
- a small chat service backed by Mnesia
