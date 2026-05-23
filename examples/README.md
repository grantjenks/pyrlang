# Pyrlang Examples

## Mnesia SSE Bus

`mnesia_sse_bus.py` is a compact teaching demo for the concurrency surface:

- `erl.GenServer` keeps a local in-memory bus of recent message events.
- `erlang.mnesia` persists messages and a counter table.
- A subscriber GenServer listens to Mnesia table events and forwards writes to
  the local bus.
- An `erl.supervise(...)` tree restarts the bus/subscriber actors.
- The WSGI app accepts `POST /messages` and replays SSE-formatted events from
  `GET /events`, honoring `Last-Event-ID` or `?last=...`.

Run it with Pyrunicorn:

```bash
bin/pyrunicorn --path examples --bind 127.0.0.1:8000 mnesia_sse_bus:application
```

Then:

```bash
curl -X POST --data 'hello from pyrlang' http://127.0.0.1:8000/messages
curl -H 'Last-Event-ID: 0' http://127.0.0.1:8000/events
```

The current Pyrunicorn response path buffers each WSGI response, so this first
version demonstrates durable replay and local table-event fanout rather than an
infinite streaming socket.
