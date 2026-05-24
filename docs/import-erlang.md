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
carefully. `erl.atom(name)` returns an existing atom and raises if creating that
atom would be unsafe for the operation.

    >>> erl.atom("ok") == erl.atom("ok")
    True

For applications that must create a small, known set of runtime atoms, create
them deliberately during startup rather than inside hot paths.

    >>> def ensure_atom(name):
    ...     try:
    ...         return erl.atom(name)
    ...     except ValueError:
    ...         return erl.apply("erlang", "binary_to_atom", [name, erl.atom("utf8")])
    >>> ensure_atom("ok") == erl.atom("ok")
    True

## Nested Proxy Modules

Mnesia is exposed as a nested proxy module:

    >>> from erlang import mnesia
    >>> mnesia.__name__ == "erlang.mnesia"
    True

The nested module follows the same rule: it is a Pyrlang runtime bridge over a
curated Erlang API, not a file-backed Python package.
