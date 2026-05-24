# Chat Demo

`examples/mnesia_sse_bus.py` is the end-to-end demo for the concurrency surface.
It combines:

- a Pyrunicorn WSGI application
- Mnesia tables for durable messages and counters
- a GenServer that keeps a recent-message cache
- a Mnesia table-event subscriber
- a supervisor that restarts the bus and subscriber actors

Run it from the repository root:

```bash
bin/pyrunicorn --path examples --bind 127.0.0.1:8000 mnesia_sse_bus:application
```

## Endpoints

Post a message:

```bash
curl -X POST --data 'hello from pyrlang' http://127.0.0.1:8000/messages
```

Read events after message id `0`:

```bash
curl http://127.0.0.1:8000/events?last=0
```

The response uses server-sent-event framing:

```text
id: 1
event: message
data: hello from pyrlang
```

## Setup

The demo's `setup()` function is idempotent. It creates runtime atoms, starts
Mnesia, creates the `messages` and `counters` tables, waits for them, and then
starts the supervisor if the bus is not registered.

    >>> import erlang as erl
    >>> BUS_NAME = "docs_chat_bus"
    >>> SUBSCRIBER_NAME = "docs_chat_subscriber"
    >>> MESSAGES = "messages"
    >>> COUNTERS = "counters"
    >>> class DemoMnesia:
    ...     def __init__(self):
    ...         self.schema = False
    ...         self.started = False
    ...         self.rows = {}
    ...         self.waited = []
    ...     def schema_exists(self):
    ...         return self.schema
    ...     def create_schema(self, nodes):
    ...         self.schema = True
    ...     def start(self):
    ...         self.started = True
    ...     def create_table(self, table, fields, type="set", ram_copies=None):
    ...         if table not in self.rows:
    ...             self.rows[table] = {}
    ...     def wait_for_tables(self, tables, timeout=5000):
    ...         self.waited = tables
    ...     def read(self, table, key):
    ...         try:
    ...             return [self.rows[table][key]]
    ...         except KeyError:
    ...             return []
    ...     def write(self, table, row):
    ...         if table not in self.rows:
    ...             self.rows[table] = {}
    ...         if "id" in row:
    ...             key = row["id"]
    ...         else:
    ...             key = row["name"]
    ...         self.rows[table][key] = row
    ...     def transaction(self, retries=0):
    ...         def decorate(fn):
    ...             return fn
    ...         return decorate
    ...     def table_events(self, table):
    ...         self.subscribed = table
    >>> mnesia = DemoMnesia()
    >>> setup_state = {"started": False}
    >>> def ensure_atom(name):
    ...     try:
    ...         return erl.atom(name)
    ...     except ValueError:
    ...         return erl.apply("erlang", "binary_to_atom", [name, erl.atom("utf8")])
    >>> def ensure_runtime_atoms():
    ...     ensure_atom(BUS_NAME)
    ...     ensure_atom(SUBSCRIBER_NAME)
    ...     ensure_atom("utf8")
    >>> def ensure_table(table, fields):
    ...     mnesia.create_table(table, fields=fields, type="ordered_set", ram_copies=[erl.node()])
    >>> def setup():
    ...     if setup_state["started"]:
    ...         return
    ...     ensure_runtime_atoms()
    ...     if not mnesia.schema_exists():
    ...         mnesia.create_schema([erl.node()])
    ...     mnesia.start()
    ...     ensure_table(MESSAGES, ["id", "body", "sender"])
    ...     ensure_table(COUNTERS, ["name", "value"])
    ...     mnesia.wait_for_tables([MESSAGES, COUNTERS], timeout=5000)
    ...     setup_state["started"] = True
    >>> setup()
    >>> mnesia.started and mnesia.waited == [MESSAGES, COUNTERS]
    True

The WSGI `application` calls `setup()` before routing a request.

## Saving Messages

`save_message` is a transaction. It reads the counter row, increments the
message id, writes the counter, writes the message row, and returns the id.

    >>> @mnesia.transaction(retries=5)
    ... def save_message(body):
    ...     rows = mnesia.read(COUNTERS, MESSAGES)
    ...     if len(rows) == 0:
    ...         next_id = 1
    ...     else:
    ...         next_id = rows[0]["value"] + 1
    ...     mnesia.write(COUNTERS, {"name": MESSAGES, "value": next_id})
    ...     mnesia.write(MESSAGES, {"id": next_id, "body": body, "sender": erl.node()})
    ...     return next_id
    >>> save_message("hello")
    1
    >>> mnesia.read(MESSAGES, 1)[0]["body"] == "hello"
    True

This is the core Mnesia lesson: keep multi-row updates inside one transaction.

## Broadcasting Recent Messages

The table subscriber listens for Mnesia write events and forwards message writes
to the local bus.

    >>> parent = erl.self()
    >>> class LocalBus(erl.GenServer):
    ...     def init(self):
    ...         return self
    ...     def handle_info(self, message):
    ...         parent.send(("bus-message", message))
    ...         return erl.noreply()
    >>> class TableSubscriber(erl.GenServer):
    ...     def init(self):
    ...         mnesia.table_events(MESSAGES)
    ...         return self
    ...     def handle_info(self, message):
    ...         if message[0] == erl.atom("mnesia_table_event"):
    ...             event = message[1]
    ...             if event[0] == erl.atom("write"):
    ...                 record = event[1]
    ...                 bus = erl.whereis(BUS_NAME)
    ...                 if bus is not None:
    ...                     bus.send(("message", record[1], record[2], record[3]))
    ...         return erl.noreply()
    >>> bus_pid = LocalBus.start(name=BUS_NAME)
    >>> subscriber_pid = TableSubscriber.start()
    >>> _ = subscriber_pid.send((erl.atom("mnesia_table_event"), (erl.atom("write"), (MESSAGES, 7, "event", erl.node()))))
    >>> forwarded = erl.receive(timeout=1000)
    >>> forwarded[0] == "bus-message" and forwarded[1][0] == "message" and forwarded[1][1] == 7
    True
    >>> _ = subscriber_pid.exit(erl.atom("normal"))
    >>> _ = bus_pid.exit(erl.atom("normal"))

The bus keeps the last 100 messages in actor-local state and answers
`("recent_after", last_id)` calls. It is deliberately local and small; Mnesia is
the durable source of truth.

## Supervision

The bus and table subscriber are children of one supervisor:

    >>> BUS_NAME = "docs_chat_supervised_bus"
    >>> SUBSCRIBER_NAME = "docs_chat_supervised_subscriber"
    >>> ensure_runtime_atoms()
    >>> bus = erl.child("bus", start=LocalBus.start_link, name=BUS_NAME)
    >>> subscriber = erl.child(
    ...     "subscriber",
    ...     start=TableSubscriber.start_link,
    ...     name=SUBSCRIBER_NAME,
    ...     restart="permanent",
    ... )
    >>> _SUPERVISOR = erl.supervise(
    ...     strategy="one_for_one",
    ...     max_restarts=3,
    ...     max_seconds=5,
    ...     children=[bus, subscriber],
    ... )
    >>> len(erl.which_children(_SUPERVISOR)) == 2
    True
    >>> _ = _SUPERVISOR.exit(erl.atom("normal"))

That keeps request handling simple. The WSGI layer saves and reads messages; the
supervisor owns process lifetime; the GenServers own actor-local state.

## Self Test

The demo includes `self_test()` for a quick runtime check. It starts the demo,
saves one message, reads it back through the replay path, and returns a boolean.

    >>> def replay_after(last_id, limit=100):
    ...     rows = []
    ...     current = last_id + 1
    ...     checked = 0
    ...     while checked < limit:
    ...         found = mnesia.read(MESSAGES, current)
    ...         if len(found) > 0:
    ...             rows.append(found[0])
    ...         current += 1
    ...         checked += 1
    ...     return rows
    >>> def self_test():
    ...     setup()
    ...     message_id = save_message("self-test")
    ...     rows = replay_after(message_id - 1, 1)
    ...     return len(rows) == 1 and rows[0]["id"] == message_id
    >>> self_test()
    True
