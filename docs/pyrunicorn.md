# Pyrunicorn

`pyrunicorn` is the Pyrlang WSGI runner. It lets a Python-style WSGI
application run inside the Pyrlang runtime, which means request handling can
talk directly to actors, GenServers, supervisors, and Mnesia.

The shape is the ordinary WSGI callable:

```python
def application(environ, start_response):
    start_response("200 OK", [["content-type", "text/plain"]])
    return ["hello\n"]
```

Run an application with:

```bash
bin/pyrunicorn --path examples --bind 127.0.0.1:8000 module:application
```

## Runtime Boundary

The WSGI application is regular Pyrlang code. It can import the proxy module,
call a GenServer, write a Mnesia record, or send a message to a background
actor.

```python
import erlang as erl

def application(environ, start_response):
    counter = erl.whereis("counter")
    value = erl.call(counter, "inc", timeout=1000)
    start_response("200 OK", [["content-type", "text/plain"]])
    return [str(value), "\n"]
```

## Startup Pattern

Keep idempotent runtime setup in a function called by the application before
handling requests. That function can start Mnesia, create tables, and start a
supervisor if it is not already running.

```python
_STARTED = False
_SUPERVISOR = None

def setup():
    global _STARTED, _SUPERVISOR
    if _STARTED:
        return
    # Start Mnesia, create tables, start supervised actors.
    _STARTED = True

def application(environ, start_response):
    setup()
    ...
```

This pattern keeps import-time side effects small while still making the first
request bring the service up.

## Response Values

Return a list of strings for simple responses. Request bodies come from
`environ["wsgi.input"]`.

```python
def post_message(environ, start_response):
    body = environ["wsgi.input"].read()
    start_response("201 Created", [["content-type", "text/plain"]])
    return [body, "\n"]
```

For streaming-style demos, return the chunks that are available for the current
request. The current teaching demo uses server-sent-event formatting for replay
and recent messages, but it does not keep an infinite request open.
