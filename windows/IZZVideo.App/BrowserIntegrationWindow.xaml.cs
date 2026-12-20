using System.Windows;
using IZZVideo.Core.Services;
using WpfBrush = System.Windows.Media.Brush;

namespace IZZVideo.App;

public partial class BrowserIntegrationWindow : Window
{
    private readonly YTDLPService _service;
    private readonly bool _initializing;

    public BrowserIntegrationWindow(YTDLPService service)
    {
        InitializeComponent();
        _service = service;
        _initializing = true;
        KeepInTrayCheckBox.IsChecked = _service.KeepRunningInTray;
        BringToFrontCheckBox.IsChecked = _service.AutoBringToFrontOnGrab;
        _initializing = false;
        SyncBridgeStatus();
    }

    private void SyncBridgeStatus()
    {
        var green = (WpfBrush)FindResource("SuccessGreen");
        var warn = (WpfBrush)FindResource("WarningAmber");
        BridgeStatusDot.Fill = _service.IsBridgeListening ? green : warn;
        BridgeStatusLabel.Text = _service.IsBridgeListening
            ? $"Local Bridge Listening • 127.0.0.1:{_service.BridgePort}"
            : (_service.BridgeErrorMessage ?? "Bridge Starting...");
        RestartBridgeBtn.Visibility = _service.IsBridgeListening ? Visibility.Collapsed : Visibility.Visible;
    }

    private void OnToggleChanged(object sender, RoutedEventArgs e)
    {
        if (_initializing) return;
        _service.KeepRunningInTray = KeepInTrayCheckBox.IsChecked == true;
        _service.AutoBringToFrontOnGrab = BringToFrontCheckBox.IsChecked == true;
    }

    private void OnRestartBridgeClick(object sender, RoutedEventArgs e)
    {
        _service.StartBrowserBridge();
        SyncBridgeStatus();
    }

    private void OnRevealExtensionClick(object sender, RoutedEventArgs e)
    {
        if (_service.InstallAndRevealBrowserExtension() is { } path)
        {
            RevealedPathText.Text = path;
            RevealedPathBox.Visibility = Visibility.Visible;
            RevealBtn.Content = "Revealed & Path Copied!";
        }
    }

    private void OnCopyBookmarkletClick(object sender, RoutedEventArgs e)
    {
        _service.CopyBookmarkletToClipboard();
        BookmarkletBtn.Content = "Copied!";
    }

    private void OnCloseClick(object sender, RoutedEventArgs e) => Close();
}
