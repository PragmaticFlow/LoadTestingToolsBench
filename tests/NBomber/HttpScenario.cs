using System.Collections.Concurrent;
using System.Net;
using System.Security.Cryptography;
using NBomber.CSharp;
using NBomber.Http;
using NBomber.Http.CSharp;

public class HttpScenario
{
    // the target: set with env var BASE_URL, default http://localhost:5000.
    // Several TargetApi hosts: a comma-separated list, e.g. http://10.0.0.2:5000,http://10.0.0.3:5000
    static readonly string[] BASE_URLS = TargetUrls.Parse(Environment.GetEnvironmentVariable("BASE_URL"));
    const int USERS_PER_REQUEST = 20;
    // the number of virtual users: set with env var VUS, default 300
    static readonly int VUs = int.Parse(Environment.GetEnvironmentVariable("VUS") ?? "300");

    // the test duration: set with env var DURATION_SEC, default 3 min
    static readonly TimeSpan DURATION = TimeSpan.FromSeconds(int.Parse(Environment.GetEnvironmentVariable("DURATION_SEC") ?? "180"));

    public void Run()
    {
        // random bytes in the Data field of each user (sent as base64): set with env var USER_DATA_SIZE, default 0
        int USER_DATA_SIZE = int.Parse(Environment.GetEnvironmentVariable("USER_DATA_SIZE") ?? "0");

        // the bytes are made once; WithJsonBody serializes them to base64 on every request
        var users = Enumerable.Range(1, USERS_PER_REQUEST)
            .Select(i => new User(i, $"User {i}", $"user{i}@example.com", RandomNumberGenerator.GetBytes(USER_DATA_SIZE)))
            .ToArray();

        // one HttpClient per VU, like a k6/Locust/Gatling VU;
        // created once per VU and reused across iterations
        var perVuClients = new ConcurrentDictionary<int, HttpClient>();
        HttpClient GetClient(int vuId) => perVuClients.GetOrAdd(vuId, _ =>
            Http.CreateDefaultClient(
                pooledConnectionLifetime: Timeout.InfiniteTimeSpan,
                httpVersion: "1.1",
                // sends "Accept-Encoding: gzip" and decompresses the response body;
                // gzip is used only when TargetApi runs with --gzip=true
                automaticDecompression: DecompressionMethods.GZip));

        var scenario = Scenario.Create("users_scenario", async context =>
        {
            var vuId = context.ScenarioInfo.InstanceNumber;
            var httpClient = GetClient(vuId);
            // each VU always sends to the same host: VU number modulo the number of hosts
            var baseUrl = TargetUrls.ForVu(BASE_URLS, vuId);

            await Step.Run("post_users", context, async () =>
            {
                var request = Http.CreateRequest("POST", $"{baseUrl}/api/users")
                    .WithJsonBody(users);

                return await httpClient.SendRequest(request);
            });

            await Step.Run("get_users", context, async () =>
            {
                var request = Http.CreateRequest("GET", $"{baseUrl}/api/users");

                // deserializes the full response body; the base64 Data field is decoded to byte[]
                var response = await httpClient.SendRequest<User[]>(request);

                if (!response.IsError && response.Payload.Value.Data?.Length != USERS_PER_REQUEST)
                    return Response.Fail<HttpResponse<User[]>>(message: "unexpected number of users");

                return response;
            });

            return Response.Ok();
        })
        // no warm-up and no ramp-up: all VUs start at once
        .WithoutWarmUp()
        .WithLoadSimulations(
            Simulation.ConstantVUs(VUs, duration: DURATION)
        );

        NBomberRunner
            .RegisterScenarios(scenario)
            .Run();
    }
}

// Data is serialized as a base64 string in JSON
record User(int Id, string Name, string Email, byte[] Data);
