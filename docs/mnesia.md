# Mnesia

`erlang.mnesia` exposes a small Python-style bridge to Erlang Mnesia. It is for
actor-owned services that need local or distributed transactional tables without
leaving the BEAM runtime.

    >>> from erlang import mnesia
    >>> mnesia.__name__ == "erlang.mnesia"
    True

Mnesia has VM-wide state, schema files, and table names, so the examples below
are normal code blocks rather than doctest prompts.

## Startup

Create a schema once, start Mnesia, create tables, and wait until tables are
available.

```python
import erlang as erl
from erlang import mnesia

if not mnesia.schema_exists():
    mnesia.create_schema([erl.node()])

mnesia.start()
mnesia.create_table(
    "messages",
    fields=["id", "body", "sender"],
    type="ordered_set",
    ram_copies=[erl.node()],
)
mnesia.wait_for_tables(["messages"], timeout=5000)
```

Table field names become record attributes. The first field is the key.

## Transactions

Use `@mnesia.transaction` for functions that should run atomically.

```python
@mnesia.transaction(retries=5)
def save_message(message_id, body):
    mnesia.write(
        "messages",
        {"id": message_id, "body": body, "sender": erl.node()},
    )
    return message_id
```

Reads return dictionaries:

```python
rows = mnesia.read("messages", 1)
if rows:
    body = rows[0]["body"]
```

Deletes use the table and key:

```python
mnesia.delete("messages", 1)
```

## Safe Transactions

`safe_transaction` waits for tables before entering a transaction and exposes
transaction-bound table operations through the context object.

```python
with mnesia.safe_transaction(tables=["messages"], timeout=5000) as tx:
    tx.write("messages", {"id": 2, "body": "safe", "sender": erl.node()})
    row = tx.read("messages", 2)[0]
```

Use this shape for request handlers where a missing table should fail before
application logic starts.

## Table Events

Actors can subscribe to table events and handle write notifications in
`handle_info`.

```python
class TableSubscriber(erl.GenServer):
    def init(self):
        mnesia.table_events("messages")
        return self

    def handle_info(self, message):
        if message[0] == erl.atom("mnesia_table_event"):
            event = message[1]
            if event[0] == erl.atom("write"):
                record = event[1]
                handle_write(record)
        return erl.noreply()
```

Table events are VM notifications, so they arrive as tuple-shaped messages.

## Table Copies

With multiple connected nodes, add or remove table copies explicitly.

```python
remote = "worker@127.0.0.1"
erl.connect_node(remote)
mnesia.add_table_copy("messages", remote, "ram_copies")
mnesia.wait_for_tables(["messages"], timeout=5000)
mnesia.del_table_copy("messages", remote)
```

Supported storage names are `ram_copies`, `disc_copies`, and
`disc_only_copies`.

## Operational Notes

Mnesia is not just a library import. It owns schema files and participates in
the Erlang node. For tests and demos, set a dedicated Mnesia directory before
starting the runtime. For applications, choose table names, storage types, and
node topology deliberately.
