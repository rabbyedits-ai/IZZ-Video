using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using IZZVideo.Core.Models;

namespace IZZVideo.Core.Services;

public sealed record BridgeHttpRequest(
    string Method,
    string Path,
    Dictionary<string, string> Headers,
    byte[] Body
);

public sealed class LocalBridgeException : Exception
{
    public bool IsPayloadTooLarge { get; }

    public LocalBridgeException(string message, bool isPayloadTooLarge = false) : base(message)
    {
        IsPayloadTooLarge = isPayloadTooLarge;
    }
}

/// <summary>
/// Loopback-only raw TCP HTTP/1.1 bridge on 127.0.0.1:47921.
/// Uses TcpListener instead of HttpListener so zero Administrator/URLACL privileges are required on Windows.
/// </summary>
public sealed class LocalBridgeServer : IDisposable
{
    public const int DefaultPort = 47921;
    public const int MaxRequestBytes = 2 * 1024 * 1024;
    private static readonly byte[] HeaderDelimiter = "\r\n\r\n"u8.ToArray();

    private readonly int _requestedPort;
    private readonly Func<Task<BridgeHealthResponse>> _healthProvider;
    private readonly Func<BrowserGrabRequest, Task<BridgeGrabResponse>> _grabHandler;

    private readonly object _lock = new();
    private TcpListener? _listener;
    private CancellationTokenSource? _cts;
    private int _activePort;
    private bool _listening;

    public LocalBridgeServer(
        int port,
        Func<Task<BridgeHealthResponse>> healthProvider,
        Func<BrowserGrabRequest, Task<BridgeGrabResponse>> grabHandler)
    {
        _requestedPort = port;
        _healthProvider = healthProvider;
        _grabHandler = grabHandler;
    }

    public int CurrentPort { get { lock (_lock) return _activePort; } }
    public bool IsListening { get { lock (_lock) return _listening; } }

    public int Start()
    {
        Stop();

        var listener = new TcpListener(IPAddress.Loopback, _requestedPort);
        listener.Server.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
        listener.Start();

        var boundPort = ((IPEndPoint)listener.LocalEndpoint).Port;
        var cts = new CancellationTokenSource();

        lock (_lock)
        {
            _listener = listener;
            _cts = cts;
            _activePort = boundPort;
            _listening = true;
        }

        _ = Task.Run(() => AcceptLoopAsync(listener, cts.Token));
        return boundPort;
    }

    public void Stop()
    {
        TcpListener? listener;
        CancellationTokenSource? cts;
        lock (_lock)
        {
            listener = _listener;
            cts = _cts;
            _listener = null;
            _cts = null;
            _activePort = 0;
            _listening = false;
        }

        try { cts?.Cancel(); } catch { }
        try { listener?.Stop(); } catch { }
        cts?.Dispose();
    }

    public void Dispose() => Stop();

    private async Task AcceptLoopAsync(TcpListener listener, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            TcpClient? client = null;
            try
            {
                client = await listener.AcceptTcpClientAsync(ct).ConfigureAwait(false);
                _ = Task.Run(() => HandleClientAsync(client, ct), ct);
            }
            catch (OperationCanceledException)
            {
                client?.Dispose();
                break;
            }
            catch (ObjectDisposedException)
            {
                client?.Dispose();
                break;
            }
            catch
            {
                client?.Dispose();
            }
        }
    }

    public static BridgeHttpRequest? TryExtractRequest(byte[] buffer, int length)
    {
        if (length > MaxRequestBytes)
            throw new LocalBridgeException("Request payload exceeds 2 MB safety limit.", isPayloadTooLarge: true);

        var span = buffer.AsSpan(0, length);
        var headerEnd = span.IndexOf(HeaderDelimiter);
        if (headerEnd < 0) return null;

        string headString;
        try
        {
            headString = Encoding.UTF8.GetString(span[..headerEnd]);
        }
        catch
        {
            throw new LocalBridgeException("Invalid UTF-8 HTTP header.");
        }

        var lines = headString.Split("\r\n");
        if (lines.Length == 0 || string.IsNullOrWhiteSpace(lines[0]))
            throw new LocalBridgeException("Empty HTTP request line.");

        var parts = lines[0].Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length < 2)
            throw new LocalBridgeException("Malformed HTTP request line.");

        var method = parts[0].ToUpperInvariant();
        var rawTarget = parts[1];
        var qIdx = rawTarget.IndexOf('?');
        var path = qIdx >= 0 ? rawTarget[..qIdx] : rawTarget;

        var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        for (var i = 1; i < lines.Length; i++)
        {
            var colon = lines[i].IndexOf(':');
            if (colon <= 0) continue;
            var key = lines[i][..colon].Trim().ToLowerInvariant();
            var value = lines[i][(colon + 1)..].Trim();
            headers[key] = value;
        }

        var contentLength = 0;
        if (headers.TryGetValue("content-length", out var clRaw) && int.TryParse(clRaw, out var parsedLen))
        {
            contentLength = parsedLen;
        }
        if (contentLength < 0 || contentLength > MaxRequestBytes)
            throw new LocalBridgeException("Request payload exceeds 2 MB safety limit.", isPayloadTooLarge: true);

        var bodyStart = headerEnd + HeaderDelimiter.Length;
        var needed = bodyStart + contentLength;
        if (length < needed) return null;

        var body = contentLength > 0 ? buffer[bodyStart..needed] : Array.Empty<byte>();
        return new BridgeHttpRequest(method, path, headers, body);
    }

    private async Task HandleClientAsync(TcpClient client, CancellationToken ct)
    {
        using (client)
        {
            client.ReceiveTimeout = 10000;
            client.SendTimeout = 10000;
            await using var stream = client.GetStream();

            var buffer = new byte[65536];
            var totalRead = 0;

            try
            {
                while (!ct.IsCancellationRequested)
                {
                    if (totalRead == buffer.Length)
                    {
                        if (buffer.Length >= MaxRequestBytes)
                        {
                            await SendErrorAsync(stream, 413, "Payload Too Large", "Request payload exceeds 2 MB safety limit.", null).ConfigureAwait(false);
                            return;
                        }
                        Array.Resize(ref buffer, Math.Min(MaxRequestBytes, buffer.Length * 2));
                    }

                    var read = await stream.ReadAsync(buffer.AsMemory(totalRead, buffer.Length - totalRead), ct).ConfigureAwait(false);
                    if (read == 0)
                    {
                        await SendErrorAsync(stream, 400, "Bad Request", "Incomplete HTTP request.", null).ConfigureAwait(false);
                        return;
                    }
                    totalRead += read;

                    BridgeHttpRequest? req;
                    try
                    {
                        req = TryExtractRequest(buffer, totalRead);
                    }
                    catch (LocalBridgeException ex)
                    {
                        await SendErrorAsync(
                            stream,
                            ex.IsPayloadTooLarge ? 413 : 400,
                            ex.IsPayloadTooLarge ? "Payload Too Large" : "Bad Request",
                            ex.Message,
                            null
                        ).ConfigureAwait(false);
                        return;
                    }

                    if (req != null)
                    {
                        await RouteRequestAsync(req, stream).ConfigureAwait(false);
                        return;
                    }
                }
            }
            catch
            {
                // Ignore closed/timed-out sockets cleanly
            }
        }
    }

    private async Task RouteRequestAsync(BridgeHttpRequest req, NetworkStream stream)
    {
        req.Headers.TryGetValue("origin", out var origin);
        if (!LocalBridgeOriginPolicy.IsAllowedOrigin(origin))
        {
            await SendErrorAsync(stream, 403, "Forbidden", "Origin is not permitted to access IZZ Video local bridge.", null).ConfigureAwait(false);
            return;
        }

        if (req.Method == "OPTIONS")
        {
            await SendResponseAsync(stream, 204, "No Content", Array.Empty<byte>(), origin).ConfigureAwait(false);
            return;
        }

        if (req.Method == "GET" && req.Path == "/health")
        {
            var payload = await _healthProvider().ConfigureAwait(false);
            var json = JsonSerializer.SerializeToUtf8Bytes(payload);
            await SendResponseAsync(stream, 200, "OK", json, origin).ConfigureAwait(false);
            return;
        }

        if (req.Method == "POST" && req.Path == "/grab")
        {
            BrowserGrabRequest? decoded;
            try
            {
                decoded = JsonSerializer.Deserialize<BrowserGrabRequest>(req.Body);
            }
            catch
            {
                await SendErrorAsync(stream, 400, "Bad Request", "Invalid JSON request body.", origin).ConfigureAwait(false);
                return;
            }

            if (decoded == null)
            {
                await SendErrorAsync(stream, 400, "Bad Request", "Invalid JSON request body.", origin).ConfigureAwait(false);
                return;
            }

            var normalizedUrl = YTDLPParser.NormalizedUrlString(decoded.Url);
            if (!YTDLPParser.IsValidSupportedUrl(normalizedUrl))
            {
                await SendErrorAsync(stream, 400, "Bad Request", "Unsupported or invalid HTTP/HTTPS URL.", origin).ConfigureAwait(false);
                return;
            }

            decoded.Url = normalizedUrl;
            var result = await _grabHandler(decoded).ConfigureAwait(false);
            var json = JsonSerializer.SerializeToUtf8Bytes(result);
            await SendResponseAsync(stream, 200, "OK", json, origin).ConfigureAwait(false);
            return;
        }

        await SendErrorAsync(stream, 404, "Not Found", "Route not found on IZZ Video local bridge.", origin).ConfigureAwait(false);
    }

    private static async Task SendErrorAsync(NetworkStream stream, int status, string reason, string message, string? origin)
    {
        var json = JsonSerializer.SerializeToUtf8Bytes(new { ok = false, error = message });
        await SendResponseAsync(stream, status, reason, json, origin).ConfigureAwait(false);
    }

    private static async Task SendResponseAsync(NetworkStream stream, int status, string reason, byte[] body, string? origin)
    {
        var sb = new StringBuilder();
        sb.Append($"HTTP/1.1 {status} {reason}\r\n");
        sb.Append("Content-Type: application/json; charset=utf-8\r\n");
        sb.Append($"Content-Length: {body.Length}\r\n");
        sb.Append("Cache-Control: no-store\r\n");
        sb.Append("Connection: close\r\n");
        if (!string.IsNullOrWhiteSpace(origin) && LocalBridgeOriginPolicy.IsAllowedOrigin(origin))
        {
            sb.Append($"Access-Control-Allow-Origin: {origin}\r\n");
            sb.Append("Vary: Origin\r\n");
            sb.Append("Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n");
            sb.Append("Access-Control-Allow-Headers: Content-Type\r\n");
        }
        sb.Append("\r\n");

        var headerBytes = Encoding.ASCII.GetBytes(sb.ToString());
        await stream.WriteAsync(headerBytes).ConfigureAwait(false);
        if (body.Length > 0)
        {
            await stream.WriteAsync(body).ConfigureAwait(false);
        }
        await stream.FlushAsync().ConfigureAwait(false);
    }
}
