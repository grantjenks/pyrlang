import erlang as erl
from erlang import mnesia


BUS_NAME = "sse_bus"
SUBSCRIBER_NAME = "sse_table_subscriber"
MESSAGES = "messages"
COUNTERS = "counters"

_STARTED = False
_SUPERVISOR = None


def ensure_atom(name):
    try:
        return erl.atom(name)
    except ValueError:
        return erl.apply("erlang", "binary_to_atom", [name, erl.atom("utf8")])


def ensure_runtime_atoms():
    ensure_atom(BUS_NAME)
    ensure_atom(SUBSCRIBER_NAME)
    ensure_atom("utf8")


def ensure_table(table, fields):
    try:
        mnesia.create_table(
            table,
            fields=fields,
            type="ordered_set",
            ram_copies=[erl.node()],
        )
    except RuntimeError:
        pass


class LocalBus(erl.GenServer):
    def init(self):
        self.recent = []
        return self

    def handle_info(self, message):
        if message[0] == "message":
            self.recent.append(message)
            while len(self.recent) > 100:
                self.recent.pop(0)
        return erl.noreply()

    def handle_call(self, request, from_):
        if request[0] == "recent_after":
            last_id = request[1]
            rows = []
            for message in self.recent:
                if message[1] > last_id:
                    rows.append({
                        "id": message[1],
                        "body": message[2],
                        "sender": message[3],
                    })
            return erl.reply(rows)
        return erl.reply([])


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


def replay_after(last_id, limit=100):
    rows = []
    current = last_id + 1
    checked = 0
    while checked < limit:
        found = mnesia.read(MESSAGES, current)
        if len(found) > 0:
            rows.append(found[0])
        current += 1
        checked += 1
    return rows


def parse_int(value, default=0):
    try:
        return int(value)
    except ValueError:
        return default


def query_value(environ, key, default=""):
    query = environ.get("QUERY_STRING", "")
    if query == "":
        return default
    parts = query.split("&")
    for part in parts:
        pair = part.split("=")
        if len(pair) > 0 and pair[0] == key:
            if len(pair) > 1:
                return pair[1]
            return ""
    return default


def sse_row(row):
    return (
        "id: "
        + str(row["id"])
        + "\nevent: message\ndata: "
        + str(row["body"])
        + "\n\n"
    )


def setup():
    global _STARTED, _SUPERVISOR

    if _STARTED:
        return

    ensure_runtime_atoms()
    if not mnesia.schema_exists():
        mnesia.create_schema([erl.node()])
    mnesia.start()
    ensure_table(MESSAGES, ["id", "body", "sender"])
    ensure_table(COUNTERS, ["name", "value"])
    mnesia.wait_for_tables([MESSAGES, COUNTERS], timeout=5000)

    if erl.whereis(BUS_NAME) is None:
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

    _STARTED = True


def post_message(environ, start_response):
    body = environ["wsgi.input"].read()
    message_id = save_message(body)
    start_response(
        "201 Created",
        [["content-type", "text/plain"], ["cache-control", "no-store"]],
    )
    return [str(message_id), "\n"]


def event_stream(environ, start_response):
    header_id = environ.get("HTTP_LAST_EVENT_ID", "")
    if header_id == "":
        header_id = query_value(environ, "last", "0")
    last_id = parse_int(header_id, 0)
    rows = replay_after(last_id, 100)
    seen = {}
    for row in rows:
        seen[row["id"]] = True

    bus = erl.whereis(BUS_NAME)
    if bus is not None:
        recent = erl.call(bus, ("recent_after", last_id), timeout=1000)
        for row in recent:
            if row["id"] not in seen:
                rows.append(row)
                seen[row["id"]] = True

    start_response(
        "200 OK",
        [
            ["content-type", "text/event-stream"],
            ["cache-control", "no-cache"],
            ["x-accel-buffering", "no"],
        ],
    )
    chunks = []
    for row in rows:
        chunks.append(sse_row(row))
    return chunks


def application(environ, start_response):
    setup()
    method = environ.get("REQUEST_METHOD", "GET")
    path = environ.get("PATH_INFO", "/")

    if method == "POST" and path == "/messages":
        return post_message(environ, start_response)
    if method == "GET" and path == "/events":
        return event_stream(environ, start_response)

    start_response("404 Not Found", [["content-type", "text/plain"]])
    return ["not found\n"]


def self_test():
    setup()
    message_id = save_message("self-test")
    rows = replay_after(message_id - 1, 1)
    return len(rows) == 1 and rows[0]["id"] == message_id
