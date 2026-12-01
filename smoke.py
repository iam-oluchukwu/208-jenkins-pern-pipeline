"""Exercise CRUD through the web container's reverse proxy."""
import json
import sys
import time
from urllib.error import URLError
from urllib.request import Request, urlopen
from uuid import uuid4

base = sys.argv[1].rstrip("/")


def call(path, method="GET", data=None):
    headers = {"Content-Type": "application/json"} if data is not None else {}
    body = json.dumps(data).encode() if data is not None else None
    with urlopen(Request(base + path, data=body, headers=headers, method=method), timeout=5) as response:
        return json.load(response)


for attempt in range(30):
    try:
        call("/health")
        break
    except URLError:
        if attempt == 29:
            raise
        time.sleep(2)

description = "CI smoke test " + uuid4().hex
todo = call("/todos", "POST", {"description": description})
path = "/todos/" + str(todo["todo_id"])
try:
    updated = description + " updated"
    call(path, "PUT", {"description": updated})
    assert any(row["todo_id"] == todo["todo_id"] and row["description"] == updated for row in call("/todos"))
finally:
    call(path, "DELETE")
assert all(row["todo_id"] != todo["todo_id"] for row in call("/todos"))
print("Todo API CRUD smoke test passed")
