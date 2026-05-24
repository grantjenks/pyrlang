# Supervisors

Supervisors restart children according to a policy. In Pyrlang they are exposed
through `erl.child` and `erl.supervise`, keeping the API compact while retaining
the OTP idea: long-running actors should be started by a process whose job is
failure handling.

    >>> import erlang as erl
    >>> parent = erl.self()
    >>> class SupWorker(erl.GenServer):
    ...     def init(self, label):
    ...         self.label = label
    ...         parent.send(("started", label))
    ...         return self
    >>> child = erl.child("docs_worker", start=SupWorker.start_link, args=["docs"], restart="permanent")
    >>> sup = erl.supervise(children=[child], max_restarts=3, max_seconds=5)
    >>> erl.receive(timeout=1000) == ("started", "docs")
    True
    >>> len(erl.which_children(sup)) == 1
    True
    >>> _ = sup.exit(erl.atom("normal"))

## Child Specs

A child spec names the child, the function that starts it, optional arguments,
an optional registered name, and a restart policy.

    >>> _ = erl.apply("erlang", "binary_to_atom", ["docs_supervised_worker", erl.atom("utf8")])
    >>> worker = erl.child(
    ...     "worker",
    ...     start=SupWorker.start_link,
    ...     args=["primary"],
    ...     name="docs_supervised_worker",
    ...     restart="permanent",
    ... )
    >>> worker is not None
    True

Restart policies:

- `permanent`: restart after any exit
- `transient`: restart after abnormal exits
- `temporary`: do not restart

## Starting A Supervisor

    >>> sup = erl.supervise(
    ...     children=[worker],
    ...     strategy="one_for_one",
    ...     max_restarts=3,
    ...     max_seconds=5,
    ... )
    >>> erl.receive(timeout=1000) == ("started", "primary")
    True

The current supervisor strategy is `one_for_one`: a child failure restarts that
child according to its restart policy.

## Inspecting And Managing Children

    >>> children = erl.which_children(sup)
    >>> len(children) == 1
    True
    >>> _ = erl.stop_child(sup, "worker")
    >>> len(erl.which_children(sup)) == 0
    True
    >>> _pid = erl.restart_child(sup, "worker")
    >>> erl.receive(timeout=1000) == ("started", "primary")
    True
    >>> _ = sup.exit(erl.atom("normal"))

`which_children` returns child ids and pids. Use it for diagnostics and tests,
not as the primary application protocol.

## Design Guidance

Start GenServers with `start_link` under supervisors. Keep child `init`
functions fast and deterministic. Put retry loops and external resource waits
inside supervised actors rather than around the supervisor itself. A supervisor
should own restart policy; business logic should stay in the children.
