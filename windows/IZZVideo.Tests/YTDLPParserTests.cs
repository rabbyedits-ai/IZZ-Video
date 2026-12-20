using System.Text;
using IZZVideo.Core.Models;
using IZZVideo.Core.Services;
using Xunit;

namespace IZZVideo.Tests;

public sealed class YTDLPParserTests
{
    [Theory]
    [InlineData("https://youtube.com/watch?v=dQw4w9WgXcQ", true)]
    [InlineData("https://www.instagram.com/izzedits.ai/", true)]
    [InlineData("http://example.com/video/stream.m3u8", true)]
    [InlineData("file:///C:/test.mp4", false)]
    [InlineData("not a url", false)]
    [InlineData("https://localhost/test", false)]
    public void UrlValidationMatchesSupportedRules(string url, bool expected)
    {
        Assert.Equal(expected, YTDLPParser.IsValidSupportedUrl(url));
    }

    [Fact]
    public void SanitizedOutputFilenameStripsWindowsReservedChars()
    {
        var raw = "  My <Cool>: Video? \"4K\" | Demo / Test\\File\r\n\t*  ";
        var safe = YTDLPParser.SanitizedOutputFilename(raw);
        Assert.Equal("My Cool Video 4K Demo Test File", safe);
    }

    [Fact]
    public void BuildDownloadArgumentsAppliesTrimSponsorBlockSubtitlesAndFragments()
    {
        var cust = new DownloadCustomization
        {
            TrimEnabled = true,
            TrimStart = "1:15",
            TrimEnd = "02:30",
            ForceKeyframeCut = true,
            SponsorBlock = SponsorBlockMode.RemoveSponsors,
            Subtitles = SubtitleMode.EmbedSRT,
            EmbedChapters = true,
            EmbedMetadata = true,
            AlsoSaveThumbnail = true,
            ConcurrentFragments = 8,
            FilenameTemplatePreset = FilenameTemplatePreset.ChannelTitle
        };

        var args = YTDLPParser.BuildDownloadArguments(
            url: "https://youtube.com/watch?v=jNQXAC9IVRw",
            preset: FormatPreset.Hd1080,
            cookies: CookieBrowser.None,
            cookiesFilePath: null,
            outputDirectory: @"C:\Users\Rabby\1080p",
            ffmpegLocation: @"C:\Tools\ffmpeg.exe",
            customization: cust
        );

        Assert.Contains("-N", args);
        Assert.Contains("8", args);
        Assert.Contains("--download-sections", args);
        Assert.Contains("*00:01:15-00:02:30", args);
        Assert.Contains("--force-keyframes-at-cuts", args);
        Assert.Contains("--sponsorblock-remove", args);
        Assert.Contains("--embed-subs", args);
        Assert.Contains("--embed-chapters", args);
        Assert.Contains("--write-thumbnail", args);
    }

    [Fact]
    public void FolderRoutingConfigRoutesByQualityAndFormat()
    {
        var cfg = new FolderRoutingConfig
        {
            SmartRoutingEnabled = true,
            DefaultFolder = @"C:\Downloads",
            Folder4K = @"D:\4K",
            Folder1080p = @"D:\1080p",
            FolderGeneralVideo = @"D:\Video",
            FolderAudio = @"D:\Audio",
            FolderThumbnails = @"D:\Thumbs"
        };

        var meta4k = new VideoMetadata("1", "Test", 30, "0:30", null, "IZZ", "YouTube", "4K (2160p)", "https://youtube.com/watch?v=1", false, MaxHeight: 2160);
        Assert.Equal((FolderRoutingCategory.Video4K, @"D:\4K", true), cfg.ResolveDestination(FormatPreset.MaxQuality, meta4k));
        Assert.Equal((FolderRoutingCategory.Video1080p, @"D:\1080p", true), cfg.ResolveDestination(FormatPreset.Hd1080, meta4k));
        Assert.Equal((FolderRoutingCategory.Audio, @"D:\Audio", true), cfg.ResolveDestination(FormatPreset.AudioWAV, meta4k));
        Assert.Equal(@"D:\Thumbs", cfg.ResolveThumbnailDirectory());
    }

    [Fact]
    public void ParseMetadataResolvesCodecsFpsChaptersAnd4KLabel()
    {
        const string json = """
        {
          "id": "abc123",
          "title": "IZZ Video Demo",
          "duration": 125.0,
          "uploader": "IZZ Edits",
          "extractor_key": "Youtube",
          "chapters": [{"title": "Intro"}, {"title": "Body"}],
          "webpage_url": "https://www.youtube.com/watch?v=abc123",
          "formats": [
            { "height": 1080, "fps": 60, "vcodec": "avc1" },
            { "height": 2160, "fps": 60, "vcodec": "vp9" },
            { "height": null, "vcodec": "none" }
          ]
        }
        """;

        var meta = YTDLPParser.ParseMetadata(Encoding.UTF8.GetBytes(json));
        Assert.Equal("IZZ Video Demo", meta.Title);
        Assert.Equal("YouTube", meta.Platform);
        Assert.Equal("2:05", meta.DurationDisplay);
        Assert.Equal("4K (2160p)", meta.ResolutionLabel);
        Assert.Equal(2160, meta.MaxHeight);
        Assert.Equal(60, meta.Fps);
        Assert.Equal("VP9", meta.VideoCodec);
        Assert.Equal(2, meta.ChapterCount);
    }

    [Fact]
    public void DrmAndDpapiErrorDetectionReturnsFriendlyHints()
    {
        var drmMsg = YTDLPParser.FriendlyErrorMessage(
            new[] { "ERROR: [generic] This video is DRM protected (Widevine)" },
            exitCode: 1
        );
        Assert.Contains("DRM", drmMsg, StringComparison.OrdinalIgnoreCase);

        var dpapiLines = new[] { "ERROR: Could not decrypt Chrome App-Bound Encryption DPAPI cookie" };
        Assert.True(YTDLPParser.IsLocalCookieAccessError(dpapiLines));
        var dpapiMsg = YTDLPParser.FriendlyErrorMessage(dpapiLines, 1, "Chrome");
        Assert.Contains("Connect Video", dpapiMsg, StringComparison.OrdinalIgnoreCase);
    }
}
