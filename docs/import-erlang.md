# `import erlang`

`import erlang` is a special Pyrlang proxy module. It is not a normal Python
package loaded from disk. The Pyrlang runtime recognizes the module name and
returns a module object backed by selected Erlang VM operations.

That makes this import the boundary between Python-style code and BEAM-native
concurrency:

    >>> import erlang as erl
    >>> erl.node() == erl.node()
    True

The common convention is to import it as `erl`, but ordinary import forms work:

    >>> from erlang import self, make_ref
    >>> self() == erl.self()
    True
    >>> ref = make_ref()
    >>> ref == ref
    True

## Why It Is A Proxy

The proxy keeps Erlang concepts explicit. A pid is still a pid, a ref is still a
ref, and a node name is still a node name. Pyrlang does not pretend these are
ordinary CPython objects with shared-memory behavior.

For example, the current actor can send to itself through either the module
function or the pid convenience method:

    >>> me = erl.self()
    >>> _ = erl.send(me, ("module-send", 1))
    >>> erl.receive(timeout=1000) == ("module-send", 1)
    True

    >>> _ = me.send(("method-send", 2))
    >>> erl.receive(timeout=1000) == ("method-send", 2)
    True

## Names And Atoms

Erlang names such as registered process names, table names, and node names are
atoms inside the VM. The proxy accepts strings in many places and converts them
carefully. Creation-oriented APIs that define application-owned names, such as
`erl.register(name, pid)` and `GenServer.start(name=...)`, create atoms from
Python strings. Lookup-oriented APIs do not create atoms.

    >>> erl.atom("ok") == erl.atom("ok")
    True

`erl.atom(name)` is an existing-atom lookup helper. `whereis` and `unregister`
also use existing atoms only: a missing registered name is simply absent.

    >>> erl.whereis("docs_missing_registered_name") is None
    True
    >>> erl.unregister("docs_missing_registered_name") is None
    True

When code owns a small, known registered name, register it directly from a
string.

    >>> _ = erl.unregister("docs_registered_self")
    >>> erl.register("docs_registered_self", erl.self())
    True
    >>> erl.whereis("docs_registered_self") == erl.self()
    True
    >>> _ = erl.unregister("docs_registered_self")

## Nested Proxy Modules

Mnesia is exposed as a nested proxy module:

    >>> from erlang import mnesia
    >>> mnesia.__name__ == "erlang.mnesia"
    True

The nested module follows the same rule: it is a Pyrlang runtime bridge over a
curated Erlang API, not a file-backed Python package.
