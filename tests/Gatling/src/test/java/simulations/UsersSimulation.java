package simulations;

import com.fasterxml.jackson.databind.ObjectMapper;
import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.time.Duration;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.ThreadLocalRandom;
import java.util.stream.IntStream;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

public class UsersSimulation extends Simulation {

    // the target: set with env var BASE_URL, default http://localhost:5000.
    // Several TargetApi hosts: a comma-separated list, e.g. http://10.0.0.2:5000,http://10.0.0.3:5000
    private static final List<String> BASE_URLS =
        Arrays.stream(System.getenv().getOrDefault("BASE_URL", "http://localhost:5000").split(","))
            .map(String::trim)
            .filter(url -> !url.isEmpty())
            .map(url -> url.replaceAll("/+$", ""))
            .toList();

    private static final int USERS_PER_REQUEST = 20;
    // the number of virtual users: set with env var VUS, default 300
    private static final int VUs = Integer.parseInt(System.getenv().getOrDefault("VUS", "300"));
    // the test duration: set with env var DURATION_SEC, default 3 min
    private static final Duration DURATION =
        Duration.ofSeconds(Integer.parseInt(System.getenv().getOrDefault("DURATION_SEC", "180")));
    private static final ObjectMapper objectMapper = new ObjectMapper();
    // random bytes in the data field of each user (sent as base64): set with env var USER_DATA_SIZE, default 0
    private static final int USER_DATA_SIZE =
        Integer.parseInt(System.getenv().getOrDefault("USER_DATA_SIZE", "0"));

    // Jackson serializes byte[] as a base64 string
    record User(int id, String name, String email, byte[] data) {}

    // the bytes are made once; Jackson encodes them to base64 on every request
    private static final List<User> USERS = IntStream.rangeClosed(1, USERS_PER_REQUEST)
        .mapToObj(i -> new User(i, "User " + i, "user" + i + "@example.com", randomBytes(USER_DATA_SIZE)))
        .toList();

    private static byte[] randomBytes(int size) {
        byte[] bytes = new byte[size];
        ThreadLocalRandom.current().nextBytes(bytes);
        return bytes;
    }

    // deserializes the full response body; Jackson decodes the base64 data field to byte[]
    private static User[] parseUsers(byte[] body) {
        try {
            return objectMapper.readValue(body, User[].class);
        } catch (java.io.IOException e) {
            throw new RuntimeException(e);
        }
    }

    HttpProtocolBuilder httpProtocol = http
        // each VU picks one URL when it starts (round-robin over the VUs) and keeps it for the whole test
        .baseUrls(BASE_URLS)
        .acceptHeader("application/json")
        // gzip is used only when TargetApi runs with --gzip=true; Gatling decompresses the response body
        .acceptEncodingHeader("gzip")
        .contentTypeHeader("application/json");

    // the time when all virtual users stop: set when the simulation starts (monotonic clock)
    private volatile long testEndNanos;

    @Override
    public void before() {
        testEndNanos = System.nanoTime() + DURATION.toNanos();
    }

    // each virtual user loops until the test ends, like a k6/Locust/NBomber VU:
    // it keeps its own keep-alive connection for the full test.
    // (A user that runs the scenario once and terminates closes its connection,
    // so the next user must open a new connection for every iteration.)
    // All users stop at the same time, so there is no ramp-down at the end.
    ScenarioBuilder usersScenario = scenario("users_scenario")
        .asLongAs(session -> System.nanoTime() < testEndNanos).on(
            exec(
                http("post_users")
                    .post("/api/users")
                    .body(StringBody(session -> {
                        try {
                            return objectMapper.writeValueAsString(USERS);
                        } catch (com.fasterxml.jackson.core.JsonProcessingException e) {
                            throw new RuntimeException(e);
                        }
                    }))
                    .check(status().is(200))
            )
            .exec(
                http("get_users")
                    .get("/api/users")
                    .check(status().is(200))
                    .check(bodyBytes().transform(body -> parseUsers(body).length).is(USERS_PER_REQUEST))
            )
        );

    {
        setUp(
            // no warm-up and no ramp-up: all VUs start at once
            usersScenario.injectOpen(atOnceUsers(VUs))
        ).protocols(httpProtocol);
    }
}
