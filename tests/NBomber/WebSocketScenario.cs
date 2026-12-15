using System.Collections.Concurrent;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using NBomber.CSharp;
using NBomber.WebSockets;
using WebSocket = NBomber.WebSockets.WebSocket;

public class WebSocketScenario
{
    // the target: set with env var BASE_URL (http://host:port), default http://localhost:5000.
    // Several TargetApi hosts: a comma-separated list, e.g. http://10.0.0.2:5000,http://10.0.0.3:5000
    static readonly string[] WS_URLS = TargetUrls.Parse(Environment.GetEnvironmentVariable("BASE_URL"))
        .Select(url => url.Replace("http", "ws") + "/ws")
        .ToArray();
    const int USERS_PER_REQUEST = 20;
    // the number of virtual users: set with env var VUS, default 300
    static readonly int VUs = int.Parse(Environment.GetEnvironmentVariable("VUS") ?? "300");
    // the test duration: set with env var DURATION_SEC, default 3 min
    static readonly TimeSpan DURATION = TimeSpan.FromSeconds(int.Parse(Environment.GetEnvironmentVariable("DURATION_SEC") ?? "180"));

    public void Run()
    {
        var users = Enumerable.Range(1, USERS_PER_REQUEST)
            .Select(i => new { Id = i, Name = $"User {i}", Email = $"user{i}@example.com" })
            .ToArray();

        // one persistent WebSocket per VU — connect once, then reuse for every iteration
        var sockets = new ConcurrentDictionary<int, WebSocket>();

        var scenario = Scenario.Create("ws_echo_scenario", async ctx =>
        {
            var id = ctx.ScenarioInfo.InstanceNumber;
            // each VU always connects to the same host: VU number modulo the number of hosts
            var wsUrl = TargetUrls.ForVu(WS_URLS, id);
            var ws = sockets.GetOrAdd(id, _ => new WebSocket(new WebSocketConfig()));

            if (ws.Client.State != WebSocketState.Open)
            {
                await Step.Run("connect", ctx, async () =>
                {
                    // a closed/errored WebSocket cancels its internal token and can't be reused —
                    // dispose it and start a fresh instance before reconnecting
                    if (ws.Client.State != WebSocketState.None)
                    {
                        ws.Dispose();
                        ws = new WebSocket(new WebSocketConfig());
                        sockets[id] = ws;
                    }

                    await ws.Connect(wsUrl);
                    return Response.Ok();
                });
            }

            await Step.Run("ping", ctx, async () =>
            {
                var usersJson = JsonSerializer.Serialize(users);
                await ws.Send(usersJson);
                return Response.Ok(sizeBytes: Encoding.UTF8.GetByteCount(usersJson));
            });

            await Step.Run("pong", ctx, async () =>
            {
                using var response = await ws.Receive(ctx.ScenarioCancellationToken);
                return Response.Ok(sizeBytes: response.Data.Length);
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
