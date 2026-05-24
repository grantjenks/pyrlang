# Pyrunicorn

`pyrunicorn` is the Pyrlang WSGI runner. It lets a Python-style WSGI
application run inside the Pyrlang runtime, which means request handling can
talk directly to actors, GenServers, supervisors, and Mnesia.

The shape is the ordinary WSGI callable:

    >>> def application(environ, start_response):
    ...     start_response("200 OK", [["content-type", "text/plain"]])
    ...     return ["hello\n"]
    >>> responses = []
    >>> def start_response(status, headers):
    ...     responses.append((status, headers))
    >>> application({}, start_response) == ["hello\n"] and responses[0][0] == "200 OK"
    True

Run an application with:

```bash
bin/pyrunicorn --path examples --bind 127.0.0.1:8000 module:application
```

## Runtime Boundary

The WSGI application is regular Pyrlang code. It can import the proxy module,
call a GenServer, write a Mnesia record, or send a message to a background
actor.

    >>> import erlang as erl
    >>> class WebCounter(erl.GenServer):
    ...     def init(self):
    ...         self.value = 0
    ...         return self
    ...     def handle_call(self, request, from_):
    ...         if request == "inc":
    ...             self.value += 1
    ...         return erl.reply(self.value)
    >>> _ = erl.apply("erlang", "binary_to_atom", ["docs_web_counter", erl.atom("utf8")])
    >>> counter_pid = WebCounter.start(name="docs_web_counter")
    >>> def application(environ, start_response):
    ...     counter = erl.whereis("docs_web_counter")
    ...     value = erl.call(counter, "inc", timeout=1000)
    ...     start_response("200 OK", [["content-type", "text/plain"]])
    ...     return [str(value), "\n"]
    >>> responses = []
    >>> application({}, start_response) == ["1", "\n"] and responses[0][0] == "200 OK"
    True
    >>> _ = counter_pid.exit(erl.atom("normal"))

## Startup Pattern

Keep idempotent runtime setup in a function called by the application before
handling requests. That function can start Mnesia, create tables, and start a
supervisor if it is not already running.

    >>> state = {"started": False, "supervisor": None}
    >>> def setup():
    ...     if state["started"]:
    ...         return
    ...     state["supervisor"] = "started"
    ...     state["started"] = True
    >>> def application(environ, start_response):
    ...     setup()
    ...     start_response("200 OK", [])
    ...     return ["ready\n"]
    >>> responses = []
    >>> application({}, start_response) == ["ready\n"] and state["started"]
    True

This pattern keeps import-time side effects small while still making the first
request bring the service up.

## Response Values

Return a list of strings for simple responses. Request bodies come from
`environ["wsgi.input"]`.

    >>> class Input:
    ...     def read(self):
    ...         return "hello"
    >>> def post_message(environ, start_response):
    ...     body = environ["wsgi.input"].read()
    ...     start_response("201 Created", [["content-type", "text/plain"]])
    ...     return [body, "\n"]
    >>> responses = []
    >>> post_message({"wsgi.input": Input()}, start_response) == ["hello", "\n"]
    True

For streaming-style demos, return the chunks that are available for the current
request. The current teaching demo uses server-sent-event formatting for replay
and recent messages, but it does not keep an infinite request open.
