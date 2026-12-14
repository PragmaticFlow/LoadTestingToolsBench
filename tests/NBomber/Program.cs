// run the HTTP scenario with:            dotnet run
// run the WebSocket echo scenario with:  dotnet run -- ws
if (args.Contains("ws"))
    new WebSocketScenario().Run();
else
    new HttpScenario().Run();
