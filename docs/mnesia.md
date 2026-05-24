# Mnesia

`erlang.mnesia` exposes a small Python-style bridge to Erlang Mnesia. It is for
actor-owned services that need local or distributed transactional tables without
leaving the BEAM runtime.

    >>> from erlang import mnesia
    >>> mnesia.__name__ == "erlang.mnesia"
    True

Mnesia has VM-wide state, schema files, and table names. The docs test task
cleans the generated local schema directory before and after running these
examples.

## Startup

Create a schema once, start Mnesia, create tables, and wait until tables are
available.

    >>> import erlang as erl
    >>> from erlang import mnesia
    >>> suffix = str(erl.apply("erlang", "unique_integer", [[erl.atom("positive")]]))
    >>> MESSAGES = "docs_messages_" + suffix
    >>> if not mnesia.schema_exists():
    ...     mnesia.create_schema([erl.node()])
    >>> mnesia.start()
    >>> mnesia.create_table(
    ...     MESSAGES,
    ...     fields=["id", "body", "sender"],
    ...     type="ordered_set",
    ...     ram_copies=[erl.node()],
    ... )
    >>> mnesia.wait_for_tables([MESSAGES], timeout=5000)

Table field names become record attributes. The first field is the key.

## Transactions

Use `@mnesia.transaction` for functions that should run atomically.

    >>> @mnesia.transaction(retries=5)
    ... def save_message(message_id, body):
    ...     mnesia.write(
    ...         MESSAGES,
    ...         {"id": message_id, "body": body, "sender": erl.node()},
    ...     )
    ...     return message_id
    >>> save_message(1, "hello")
    1

Reads return dictionaries:

    >>> rows = mnesia.read(MESSAGES, 1)
    >>> rows[0]["body"] == "hello"
    True

Deletes use the table and key:

    >>> mnesia.delete(MESSAGES, 1)
    >>> len(mnesia.read(MESSAGES, 1)) == 0
    True

## Safe Transactions

`safe_transaction` waits for tables before entering a transaction and exposes
transaction-bound table operations through the context object.

    >>> with mnesia.safe_transaction(tables=[MESSAGES], timeout=5000) as tx:
    ...     tx.write(MESSAGES, {"id": 2, "body": "safe", "sender": erl.node()})
    ...     row = tx.read(MESSAGES, 2)[0]
    >>> row["body"] == "safe"
    True
    >>> tx = None

Use this shape for request handlers where a missing table should fail before
application logic starts.

## Table Events

Actors can subscribe to table events and handle write notifications in
`handle_info`.

    >>> parent = erl.self()
    >>> def handle_write(record):
    ...     parent.send(("table-write", record[1], record[2]))
    >>> class TableSubscriber(erl.GenServer):
    ...     def init(self):
    ...         mnesia.table_events(MESSAGES)
    ...         return self
    ...     def handle_info(self, message):
    ...         if message[0] == erl.atom("mnesia_table_event"):
    ...             event = message[1]
    ...             if event[0] == erl.atom("write"):
    ...                 record = event[1]
    ...                 handle_write(record)
    ...         return erl.noreply()
    >>> subscriber = TableSubscriber.start()
    >>> mnesia.write(MESSAGES, {"id": 3, "body": "event", "sender": erl.node()})
    >>> event = erl.receive(timeout=1000)
    >>> event[0] == "table-write" and event[1] == 3 and event[2] == "event"
    True
    >>> _ = subscriber.exit(erl.atom("normal"))

Table events are VM notifications, so they arrive as tuple-shaped messages.

## Table Copies

With multiple connected nodes, add or remove table copies explicitly.

    >>> for remote in erl.nodes():
    ...     mnesia.add_table_copy(MESSAGES, remote, "ram_copies")
    ...     mnesia.wait_for_tables([MESSAGES], timeout=5000)
    ...     mnesia.del_table_copy(MESSAGES, remote)
    >>> len(erl.nodes()) >= 0
    True

Supported storage names are `ram_copies`, `disc_copies`, and
`disc_only_copies`.

## Operational Notes

Mnesia is not just a library import. It owns schema files and participates in
the Erlang node. For tests and demos, set a dedicated Mnesia directory before
starting the runtime. For applications, choose table names, storage types, and
node topology deliberately.
