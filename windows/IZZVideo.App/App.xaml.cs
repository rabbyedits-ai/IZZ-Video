using System.ComponentModel;
using System.IO;
using System.IO.Pipes;
using System.Text;
using System.Windows;
using IZZVideo.App.Helpers;
using IZZVideo.Core.Models;
using IZZVideo.Core.Services;
using Microsoft.Win32;
using WinForms = System.Windows.Forms;

namespace IZZVideo.App;

public partial class App : System.Windows.Application
{
    private const string MutexName = "Local\\IZZVideo_Win_SingleInstance_Mutex";
    private const string PipeName = "IZZVideo_Win_SingleInstance_Pipe";

    private Mutex? _singleInstanceMutex;
    private CancellationTokenSource? _pipeCts;
    private WinForms.NotifyIcon? _trayIcon;
    private WinForms.ToolStripMenuItem? _trayStatusItem;
    private MainWindow? _mainWindow;
    private YTDLPService? _service;
    private bool _isExiting;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _singleInstanceMutex = new Mutex(true, MutexName, out var isFirstInstance);
        var incomingArg = e.Args.FirstOrDefault(a =>
            a.StartsWith("izzvideo://", StringComparison.OrdinalIgnoreCase) ||
            a.StartsWith("editsgrab://", StringComparison.OrdinalIgnoreCase));

        if (!isFirstInstance)
        {
            ForwardToPrimaryInstance(incomingArg ?? "ACTIVATE");
            Shutdown();
            return;
        }

        RegisterCustomUriSchemes();

        var platform = new WindowsPlatformServices(Dispatcher, RestoreAndActivateMainWindow);
        _service = new YTDLPService(platform: platform, startBrowserBridge: true);
        _service.PropertyChanged += OnServicePropertyChangedForTray;

        _mainWindow = new MainWindow(_service, onRequestMinimizeToTray: HideToTray, onRequestQuit: QuitApplication);
        MainWindow = _mainWindow;

        InitializeSystemTray();
        StartIpcPipeServer();

        if (!string.IsNullOrEmpty(incomingArg))
        {
            _service.HandleDeepLink(incomingArg);
        }

        if (_service.RunMode != AppRunMode.TrayOnly)
        {
            _mainWindow.Show();
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        _pipeCts?.Cancel();
        if (_service != null) _service.PropertyChanged -= OnServicePropertyChangedForTray;
        _trayIcon?.Dispose();
        _service?.Dispose();
        _singleInstanceMutex?.Dispose();
        base.OnExit(e);
    }

    private void OnServicePropertyChangedForTray(object? sender, PropertyChangedEventArgs e)
    {
        if (_service == null || _trayIcon == null) return;
        if (e.PropertyName is nameof(YTDLPService.Progress) or nameof(YTDLPService.Stage) or nameof(YTDLPService.IsBridgeListening))
        {
            Dispatcher.BeginInvoke(UpdateTrayStatusText);
        }
    }

    private void UpdateTrayStatusText()
    {
        if (_service == null || _trayIcon == null) return;

        string tip;
        string menuStatus;
        if (_service.Stage.IsActive)
        {
            var pct = _service.Progress.PercentText;
            var spd = _service.Progress.SpeedText;
            tip = spd == "--" ? $"IZZ Video — {pct}" : $"IZZ Video — {pct} • {spd}";
            menuStatus = $"Active: {_service.Progress.StageText} ({pct})";
        }
        else if (_service.IsBridgeListening)
        {
            tip = $"IZZ Video v2.0 — Bridge 127.0.0.1:{_service.BridgePort}";
            menuStatus = $"Connect Video Bridge: 127.0.0.1:{_service.BridgePort}";
        }
        else
        {
            tip = "IZZ Video v2.0 — Bridge Offline";
            menuStatus = "Bridge Offline";
        }

        _trayIcon.Text = tip.Length > 63 ? tip[..63] : tip;
        if (_trayStatusItem != null) _trayStatusItem.Text = menuStatus;
    }

    private void InitializeSystemTray()
    {
        try
        {
            var iconStream = GetResourceStream(new Uri("pack://application:,,,/Assets/AppIcon.ico"))?.Stream;
            var icon = iconStream != null ? new System.Drawing.Icon(iconStream) : System.Drawing.SystemIcons.Application;

            var menu = new WinForms.ContextMenuStrip();
            var showItem = new WinForms.ToolStripMenuItem("Open IZZ Video", null, (_, _) => RestoreAndActivateMainWindow());
            showItem.Font = new System.Drawing.Font(showItem.Font, System.Drawing.FontStyle.Bold);
            _trayStatusItem = new WinForms.ToolStripMenuItem("Connect Video Bridge Ready") { Enabled = false };
            var pasteItem = new WinForms.ToolStripMenuItem("Paste Link & Fetch Preview", null, (_, _) =>
            {
                RestoreAndActivateMainWindow();
                _service?.PasteFromClipboardAndFetch();
            });
            var foldersItem = new WinForms.ToolStripMenuItem("Smart Quality Folders...", null, (_, _) =>
            {
                RestoreAndActivateMainWindow();
                _mainWindow?.OpenFolderRoutingDialog();
            });
            var browserSetupItem = new WinForms.ToolStripMenuItem("Browser Extension (Connect Video)...", null, (_, _) =>
            {
                RestoreAndActivateMainWindow();
                _mainWindow?.OpenBrowserIntegrationDialog();
            });
            var openOutItem = new WinForms.ToolStripMenuItem("Open Active Folder", null, (_, _) => _service?.OpenOutputFolder());
            var quitItem = new WinForms.ToolStripMenuItem("Quit IZZ Video", null, (_, _) => QuitApplication());

            menu.Items.Add(showItem);
            menu.Items.Add(_trayStatusItem);
            menu.Items.Add(new WinForms.ToolStripSeparator());
            menu.Items.Add(pasteItem);
            menu.Items.Add(foldersItem);
            menu.Items.Add(browserSetupItem);
            menu.Items.Add(openOutItem);
            menu.Items.Add(new WinForms.ToolStripSeparator());
            menu.Items.Add(quitItem);

            _trayIcon = new WinForms.NotifyIcon
            {
                Icon = icon,
                Text = "IZZ Video — Connect Video Ready",
                Visible = true,
                ContextMenuStrip = menu
            };
            _trayIcon.Click += (_, ev) =>
            {
                if (ev is WinForms.MouseEventArgs me && me.Button == WinForms.MouseButtons.Left)
                    RestoreAndActivateMainWindow();
            };
            UpdateTrayStatusText();
        }
        catch { }
    }

    private void HideToTray()
    {
        if (_mainWindow == null) return;
        _mainWindow.Hide();
    }

    public void RestoreAndActivateMainWindow()
    {
        Dispatcher.BeginInvoke(() =>
        {
            if (_mainWindow == null) return;
            if (!_mainWindow.IsVisible) _mainWindow.Show();
            if (_mainWindow.WindowState == WindowState.Minimized) _mainWindow.WindowState = WindowState.Normal;
            _mainWindow.Activate();
            _mainWindow.Topmost = true;
            _mainWindow.Topmost = false;
        });
    }

    public void QuitApplication()
    {
        if (_isExiting) return;
        _isExiting = true;
        Dispatcher.BeginInvoke(() =>
        {
            _service?.CancelDownload();
            _service?.StopBrowserBridge();
            _trayIcon?.Dispose();
            _trayIcon = null;
            Shutdown();
        });
    }

    public bool IsExiting => _isExiting;

    private static void RegisterCustomUriSchemes()
    {
        RegisterProtocol("izzvideo", "URL:IZZ Video Protocol");
        RegisterProtocol("editsgrab", "URL:IZZ Video Legacy Protocol");
    }

    private static void RegisterProtocol(string scheme, string description)
    {
        try
        {
            var exePath = Environment.ProcessPath;
            if (string.IsNullOrEmpty(exePath)) return;

            using var key = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{scheme}");
            key.SetValue("", description);
            key.SetValue("URL Protocol", "");

            using var iconKey = key.CreateSubKey("DefaultIcon");
            iconKey.SetValue("", $"\"{exePath}\",0");

            using var cmdKey = key.CreateSubKey(@"shell\open\command");
            cmdKey.SetValue("", $"\"{exePath}\" \"%1\"");
        }
        catch { }
    }

    private static void ForwardToPrimaryInstance(string message)
    {
        try
        {
            using var client = new NamedPipeClientStream(".", PipeName, PipeDirection.Out);
            client.Connect(1500);
            var bytes = Encoding.UTF8.GetBytes(message);
            client.Write(bytes, 0, bytes.Length);
            client.Flush();
        }
        catch { }
    }

    private void StartIpcPipeServer()
    {
        _pipeCts = new CancellationTokenSource();
        var token = _pipeCts.Token;
        _ = Task.Run(async () =>
        {
            while (!token.IsCancellationRequested)
            {
                try
                {
                    await using var server = new NamedPipeServerStream(PipeName, PipeDirection.In, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous);
                    await server.WaitForConnectionAsync(token).ConfigureAwait(false);
                    using var reader = new StreamReader(server, Encoding.UTF8);
                    var msg = (await reader.ReadToEndAsync(token).ConfigureAwait(false)).Trim();

                    if (msg.StartsWith("izzvideo://", StringComparison.OrdinalIgnoreCase) ||
                        msg.StartsWith("editsgrab://", StringComparison.OrdinalIgnoreCase))
                    {
                        _ = Dispatcher.BeginInvoke(() =>
                        {
                            _service?.HandleDeepLink(msg);
                            if (_service?.AutoBringToFrontOnGrab == true)
                                RestoreAndActivateMainWindow();
                        });
                    }
                    else if (msg == "ACTIVATE")
                    {
                        RestoreAndActivateMainWindow();
                    }
                }
                catch (OperationCanceledException)
                {
                    break;
                }
                catch { }
            }
        }, token);
    }
}
