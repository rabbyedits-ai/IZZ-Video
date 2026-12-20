using System.Diagnostics;
using System.Text;

namespace IZZVideo.Core.Services;

public sealed record BufferedProcessResult(int ExitCode, byte[] StdoutData, byte[] StderrData);

public sealed class ActiveProcessHandle
{
    private readonly object _lock = new();
    private Process? _process;
    private bool _cancelled;

    public bool IsCancelled
    {
        get { lock (_lock) return _cancelled; }
    }

    public void Attach(Process process)
    {
        bool cancelImmediately;
        lock (_lock)
        {
            _process = process;
            cancelImmediately = _cancelled;
        }
        if (cancelImmediately)
        {
            KillTree(process);
        }
    }

    public void Cancel()
    {
        Process? proc;
        lock (_lock)
        {
            _cancelled = true;
            proc = _process;
        }
        if (proc != null)
        {
            KillTree(proc);
        }
    }

    public void Clear()
    {
        lock (_lock) _process = null;
    }

    private static void KillTree(Process process)
    {
        try
        {
            if (!process.HasExited)
            {
                process.Kill(entireProcessTree: true);
            }
        }
        catch
        {
            // Process may already have exited
        }
    }
}

public static class ProcessRunner
{
    public static async Task<BufferedProcessResult> runBufferedAsync(
        string executable,
        IEnumerable<string> arguments,
        IDictionary<string, string>? environment = null,
        ActiveProcessHandle? handle = null,
        CancellationToken cancellationToken = default)
    {
        var psi = CreateStartInfo(executable, arguments, environment);
        using var process = new Process { StartInfo = psi };
        if (!process.Start())
            throw new InvalidOperationException($"Failed to launch {executable}");

        handle?.Attach(process);

        using var reg = cancellationToken.Register(() => handle?.Cancel());
        using var outMs = new MemoryStream();
        using var errMs = new MemoryStream();

        var outTask = process.StandardOutput.BaseStream.CopyToAsync(outMs, cancellationToken);
        var errTask = process.StandardError.BaseStream.CopyToAsync(errMs, cancellationToken);

        await Task.WhenAll(outTask, errTask, process.WaitForExitAsync(cancellationToken)).ConfigureAwait(false);
        handle?.Clear();

        return new BufferedProcessResult(process.ExitCode, outMs.ToArray(), errMs.ToArray());
    }

    public static async Task<int> RunStreamingAsync(
        string executable,
        IEnumerable<string> arguments,
        IDictionary<string, string>? environment,
        ActiveProcessHandle? handle,
        Action<string> onLine,
        CancellationToken cancellationToken = default)
    {
        var psi = CreateStartInfo(executable, arguments, environment);
        psi.StandardOutputEncoding = Encoding.UTF8;
        psi.StandardErrorEncoding = Encoding.UTF8;

        using var process = new Process { StartInfo = psi };
        if (!process.Start())
            throw new InvalidOperationException($"Failed to launch {executable}");

        handle?.Attach(process);
        using var reg = cancellationToken.Register(() => handle?.Cancel());

        var outTask = DrainReaderAsync(process.StandardOutput, onLine);
        var errTask = DrainReaderAsync(process.StandardError, onLine);

        await Task.WhenAll(outTask, errTask, process.WaitForExitAsync(cancellationToken)).ConfigureAwait(false);
        handle?.Clear();
        return process.ExitCode;
    }

    private static async Task DrainReaderAsync(StreamReader reader, Action<string> onLine)
    {
        while (await reader.ReadLineAsync().ConfigureAwait(false) is { } line)
        {
            onLine(line);
        }
    }

    private static ProcessStartInfo CreateStartInfo(
        string executable,
        IEnumerable<string> arguments,
        IDictionary<string, string>? environment)
    {
        var psi = new ProcessStartInfo
        {
            FileName = executable,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var arg in arguments)
        {
            psi.ArgumentList.Add(arg);
        }
        if (environment != null)
        {
            psi.Environment.Clear();
            foreach (var kv in environment)
            {
                psi.Environment[kv.Key] = kv.Value;
            }
        }
        return psi;
    }
}
