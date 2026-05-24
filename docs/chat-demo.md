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

```python
def setup():
    ensure_runtime_atoms()
    if not mnesia.schema_exists():
        mnesia.create_schema([erl.node()])
    mnesia.start()
    ensure_table(MESSAGES, ["id", "body", "sender"])
    ensure_table(COUNTERS, ["name", "value"])
    mnesia.wait_for_tables([MESSAGES, COUNTERS], timeout=5000)
```

The WSGI `application` calls `setup()` before routing a request.

## Saving Messages

`save_message` is a transaction. It reads the counter row, increments the
message id, writes the counter, writes the message row, and returns the id.

```python
@mnesia.transaction(retries=5)
def save_message(body):
    rows = mnesia.read(COUNTERS, MESSAGES)
    if len(rows) == 0:
        next_id = 1
    else:
        next_id = rows[0]["value"] + 1
    mnesia.write(COUNTERS, {"name": MESSAGES, "value": next_id})
    mnesia.write(MESSAGES, {"id": next_id, "body": body, "sender": erl.node()})
    return next_id
```

This is the core Mnesia lesson: keep multi-row updates inside one transaction.

## Broadcasting Recent Messages

The table subscriber listens for Mnesia write events and forwards message writes
to the local bus.

```python
class TableSubscriber(erl.GenServer):
    def init(self):
        mnesia.table_events(MESSAGES)
        return self

    def handle_info(self, message):
        if message[0] == erl.atom("mnesia_table_event"):
            event = message[1]
            if event[0] == erl.atom("write"):
                record = event[1]
                bus = erl.whereis(BUS_NAME)
                if bus is not None:
                    bus.send(("message", record[1], record[2], record[3]))
        return erl.noreply()
```

The bus keeps the last 100 messages in actor-local state and answers
`("recent_after", last_id)` calls. It is deliberately local and small; Mnesia is
the durable source of truth.

## Supervision

The bus and table subscriber are children of one supervisor:

```python
bus = erl.child("bus", start=LocalBus.start_link, name=BUS_NAME)
subscriber = erl.child(
    "subscriber",
    start=TableSubscriber.start_link,
    name=SUBSCRIBER_NAME,
    restart="permanent",
)
_SUPERVISOR = erl.supervise(
    strategy="one_for_one",
    max_restarts=3,
    max_seconds=5,
    children=[bus, subscriber],
)
```

That keeps request handling simple. The WSGI layer saves and reads messages; the
supervisor owns process lifetime; the GenServers own actor-local state.

## Self Test

The demo includes `self_test()` for a quick runtime check. It starts the demo,
saves one message, reads it back through the replay path, and returns a boolean.

```python
def self_test():
    setup()
    message_id = save_message("self-test")
    rows = replay_after(message_id - 1, 1)
    return len(rows) == 1 and rows[0]["id"] == message_id
```
