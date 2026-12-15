// The TargetApi base URLs, from env var BASE_URL: one URL or a comma-separated list.
static class TargetUrls
{
    public static string[] Parse(string? value)
    {
        var urls = (value ?? "http://localhost:5000")
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(url => url.TrimEnd('/'))
            .ToArray();

        return urls.Length > 0 ? urls : ["http://localhost:5000"];
    }

    // the same VU always gets the same URL, and the VUs are spread evenly over the URLs
    public static string ForVu(string[] urls, int vuId) => urls[Math.Abs(vuId % urls.Length)];
}
