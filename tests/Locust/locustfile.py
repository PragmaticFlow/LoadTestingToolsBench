import base64
import json
import os
from locust import FastHttpUser, SequentialTaskSet, LoadTestShape, task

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

class UsersApiUser(FastHttpUser):
    tasks = [UsersScenario]

class StagesShape(LoadTestShape):
    # no warm-up and no ramp-up: VUS users for DURATION
    def tick(self):
        if self.get_run_time() < DURATION:
            return (VUS, SPAWN_RATE)
        return None
