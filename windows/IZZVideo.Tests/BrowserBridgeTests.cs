using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using IZZVideo.Core.Models;
using IZZVideo.Core.Services;
using Xunit;

namespace IZZVideo.Tests;

public sealed class BrowserBridgeTests
{
    [Fact]
    public void DeepLinkParsesNewAndLegacySchemesCleanly()
    {
        var req = IZZDeepLink.Parse("izzvideo://grab?url=https%3A%2F%2Fvimeo.com%2F12345&preset=1080p&autostart=0&title=Test%20Clip");
        Assert.NotNull(req);
        Assert.Equal("https://vimeo.com/12345", req!.Url);
        Assert.Equal(FormatPreset.Hd1080, req.Preset);
        Assert.False(req.AutoStart);
        Assert.Equal("Test Clip", req.PageTitle);

        var legacy = IZZDeepLink.Parse("editsgrab://grab?url=https%3A%2F%2Fyoutube.com%2Fwatch%3Fv%3D123&preset=prores");
        Assert.NotNull(legacy);
        Assert.Equal(FormatPreset.ProResMOV, legacy!.Preset);
    }

    [Fact]
    public void NetscapeCookieWriterSanitizesTabsAndNewlines()
    {
        var (content, count) = NetscapeCookieWriter.Format(new[]
        {
            new BrowserCookieItem
            {
                Domain = ".instagram.com\r\n",
                Path = "/\t",
                Secure = true,
                ExpirationDate = 1893456000,
                Name = "sessionid\n",
                Value = "secret\tval\r",
                HttpOnly = true
            }
        });

        Assert.Equal(1, count);
        Assert.Contains("#HttpOnly_.instagram.com\tTRUE\t/\tTRUE\t1893456000\tsessionid\tsecretval", content);
    }

    [Theory]
    [InlineData(null, true)]
    [InlineData("chrome-extension://abcdefghijklmnop", true)]
    [InlineData("moz-extension://1234-5678", true)]
    [InlineData("http://127.0.0.1:8080", true)]
    [InlineData("https://evil.example.com", false)]
    public void OriginPolicyRestrictsExternalOrigins(string? origin, bool expected)
    {
        Assert.Equal(expected, LocalBridgeOriginPolicy.IsAllowedOrigin(origin));
    }

    [Fact]
    public void ServiceRunsSilentConnectVideoByDefaultAndPointsToIzzInstagram()
    {
        var tempSettings = Path.Combine(Path.GetTempPath(), $"izzvideo-test-{Guid.NewGuid():N}.json");
        try
        {
            using var svc = new YTDLPService(
                new ToolPaths("nonexistent-ytdlp", "nonexistent-ffmpeg"),
                new HeadlessPlatformServices(),
                settingsFilePath: tempSettings,
                startBrowserBridge: false);

            Assert.False(svc.AutoBringToFrontOnGrab);
            Assert.Equal("https://www.instagram.com/izzedits.ai/", YTDLPService.CreatorInstagramUrl);

            var resp = svc.HandleIncomingBrowserGrab(new BrowserGrabRequest
            {
                Url = "https://youtube.com/watch?v=jNQXAC9IVRw",
                PresetRaw = "hd1080",
                AutoStart = false,
                BrowserName = "Chrome Extension"
            });

            Assert.True(resp.Ok);
            Assert.Equal(FormatPreset.Hd1080, svc.SelectedPreset);
        }
        finally
        {
            try { File.Delete(tempSettings); } catch { }
        }
    }

    [Fact]
    public async Task LocalBridgeServerHandlesHealthGrabAndBlocksEvilOrigin()
    {
        using var server = new LocalBridgeServer(
            port: 0,
            healthProvider: () => Task.FromResult(new BridgeHealthResponse
            {
                Ok = true,
                App = "IZZ Video",
                Version = "2.0.0",
                Port = 47921,
                Stage = "idle",
                YtDlpAvailable = true,
                FfmpegAvailable = true
            }),
            grabHandler: req => Task.FromResult(new BridgeGrabResponse
            {
                Ok = true,
                Accepted = true,
                Queued = false,
                Url = req.Url,
                Preset = (req.Preset ?? FormatPreset.BestMP4).WireValue(),
                CookiesSynced = req.Cookies?.Count ?? 0,
                Message = "Started"
            })
        );

        var port = server.Start();
        Assert.True(port > 0);
        Assert.True(server.IsListening);

        using var client = new HttpClient();

        using var healthReq = new HttpRequestMessage(HttpMethod.Get, $"http://127.0.0.1:{port}/health");
        healthReq.Headers.Add("Origin", "chrome-extension://testext123");
        using var healthResp = await client.SendAsync(healthReq);
        Assert.Equal(HttpStatusCode.OK, healthResp.StatusCode);
        var healthJson = await healthResp.Content.ReadAsStringAsync();
        Assert.Contains("\"version\":\"2.0.0\"", healthJson);
        Assert.Equal("chrome-extension://testext123", healthResp.Headers.GetValues("Access-Control-Allow-Origin").First());

        using var evilReq = new HttpRequestMessage(HttpMethod.Get, $"http://127.0.0.1:{port}/health");
        evilReq.Headers.Add("Origin", "https://attacker.example.com");
        using var evilResp = await client.SendAsync(evilReq);
        Assert.Equal(HttpStatusCode.Forbidden, evilResp.StatusCode);

        var payload = JsonSerializer.Serialize(new
        {
            url = "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            preset = "hd1080",
            autoStart = true,
            pageTitle = "Sample Title"
        });
        using var grabReq = new HttpRequestMessage(HttpMethod.Post, $"http://127.0.0.1:{port}/grab")
        {
            Content = new StringContent(payload, Encoding.UTF8, "application/json")
        };
        grabReq.Headers.Add("Origin", "chrome-extension://testext123");
        using var grabResp = await client.SendAsync(grabReq);
        Assert.Equal(HttpStatusCode.OK, grabResp.StatusCode);
        var grabBody = await grabResp.Content.ReadAsStringAsync();
        Assert.Contains("\"accepted\":true", grabBody);
    }
}
