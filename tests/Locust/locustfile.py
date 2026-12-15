import base64
import itertools
import json
import os
from locust import FastHttpUser, SequentialTaskSet, LoadTestShape, task

# the target: set with env var BASE_URL, default http://localhost:5000.
# Several TargetApi hosts: a comma-separated list, e.g. http://10.0.0.2:5000,http://10.0.0.3:5000
BASE_URLS = [
    url.strip().rstrip("/")
    for url in os.environ.get("BASE_URL", "http://localhost:5000").split(",")
    if url.strip()
]
USERS_PER_REQUEST = 20
# the number of virtual users: set with env var VUS, default 300
VUS = int(os.environ.get("VUS", "300"))
# users started per second: all VUS start at once (no ramp-up)
SPAWN_RATE = VUS
# the test duration in seconds: set with env var DURATION_SEC, default 3 min
DURATION = int(os.environ.get("DURATION_SEC", "180"))
# random bytes in the data field of each user (sent as base64): set with env var USER_DATA_SIZE, default 0
USER_DATA_SIZE = int(os.environ.get("USER_DATA_SIZE", "0"))

# the bytes are made once; they are encoded to base64 on every request (as NBomber and Gatling do)
USERS = [
    (i, f"User {i}", f"user{i}@example.com", os.urandom(USER_DATA_SIZE))
    for i in range(1, USERS_PER_REQUEST + 1)
]

def users_json():
    # compact separators: the same JSON bytes as the other tools (the default adds a space after ":" and ",")
    return json.dumps([
        {"id": id, "name": name, "email": email, "data": base64.b64encode(data).decode("ascii")}
        for id, name, email, data in USERS
    ], separators=(",", ":"))

# gzip is used only when TargetApi runs with --gzip=true; the response body is decompressed by the client
POST_HEADERS = {"Content-Type": "application/json", "Accept-Encoding": "gzip"}
GET_HEADERS = {"Accept-Encoding": "gzip"}

class UsersScenario(SequentialTaskSet):
    @task
    def post_users(self):
        self.client.post(
            "/api/users",
            data=users_json(),
            headers=POST_HEADERS,
        )

    @task
    def get_users(self):
        with self.client.get("/api/users", headers=GET_HEADERS, catch_response=True) as response:
            if response.status_code != 200:
                return  # Locust reports the failed request itself
            try:
                # deserializes the full response body and decodes the base64 data field
                users = [
                    (u["id"], u["name"], u["email"], base64.b64decode(u["data"]))
                    for u in response.json()
                ]
            except Exception as e:
                response.failure(f"invalid response body: {e}")
                return
            if len(users) != USERS_PER_REQUEST:
                response.failure("unexpected number of users")

# the number of the next user in this process
_user_numbers = itertools.count()

class UsersApiUser(FastHttpUser):
    tasks = [UsersScenario]
    host = BASE_URLS[0]

    def __init__(self, environment):
        # each user always sends to the same host: user number modulo the number of hosts.
        # With --processes, every worker counts its own users; the worker index shifts the start,
        # so the users of all workers together are spread evenly over the hosts.
        # (FastHttpUser.__init__ makes the client for self.host, so it is set first.)
        # Without env var BASE_URL, --host (or the default) is used as before.
        if "BASE_URL" in os.environ:
            worker_index = max(getattr(environment.runner, "worker_index", 0), 0)
            self.host = BASE_URLS[(worker_index + next(_user_numbers)) % len(BASE_URLS)]
        super().__init__(environment)

class StagesShape(LoadTestShape):
    # no warm-up and no ramp-up: VUS users for DURATION
    def tick(self):
        if self.get_run_time() < DURATION:
            return (VUS, SPAWN_RATE)
        return None
