using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Threading;
using IZZVideo.Core.Services;
using Win32OpenFileDialog = Microsoft.Win32.OpenFileDialog;
using WinForms = System.Windows.Forms;

namespace IZZVideo.App.Helpers;

public sealed class WindowsPlatformServices : IPlatformServices
{
    private readonly Dispatcher _dispatcher;
    private readonly Action _activateWindowCallback;

    public WindowsPlatformServices(Dispatcher dispatcher, Action activateWindowCallback)
    {
        _dispatcher = dispatcher;
        _activateWindowCallback = activateWindowCallback;
    }

    public void RunOnMainThread(Action action)
    {
        if (_dispatcher.CheckAccess()) action();
        else _dispatcher.BeginInvoke(action);
    }

    public string? GetClipboardText()
    {
        string? result = null;
        RunSyncOnDispatcher(() =>
        {
            try
            {
                if (System.Windows.Clipboard.ContainsText())
                    result = System.Windows.Clipboard.GetText();
            }
            catch { }
        });
        return result;
    }

    public void SetClipboardText(string text)
    {
        RunSyncOnDispatcher(() =>
        {
            try { System.Windows.Clipboard.SetText(text ?? string.Empty); }
            catch { }
        });
    }

    public string? PickCookiesFile(string? initialPath)
    {
        string? picked = null;
        RunSyncOnDispatcher(() =>
        {
            var dlg = new Win32OpenFileDialog
            {
                Title = "Select Netscape cookies.txt",
                Filter = "Cookies file (*.txt)|*.txt|All files (*.*)|*.*",
                CheckFileExists = true
            };
            if (!string.IsNullOrWhiteSpace(initialPath) && Directory.Exists(Path.GetDirectoryName(initialPath)))
                dlg.InitialDirectory = Path.GetDirectoryName(initialPath)!;

            if (dlg.ShowDialog() == true) picked = dlg.FileName;
        });
        return picked;
    }

    public string? PickOutputFolder(string? initialPath, string? promptMessage = null)
    {
        string? picked = null;
        RunSyncOnDispatcher(() =>
        {
            using var dlg = new WinForms.FolderBrowserDialog
            {
                Description = promptMessage ?? "Choose where downloaded files will be saved.",
                UseDescriptionForTitle = true,
                ShowNewFolderButton = true
            };
            if (!string.IsNullOrWhiteSpace(initialPath) && Directory.Exists(initialPath))
                dlg.SelectedPath = initialPath;

            if (dlg.ShowDialog() == WinForms.DialogResult.OK) picked = dlg.SelectedPath;
        });
        return picked;
    }

    public void OpenUrl(string url)
    {
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
        catch { }
    }

    public void OpenFolderOrRevealFile(string folderPath, string? filePathToSelect = null)
    {
        try
        {
            if (!string.IsNullOrEmpty(filePathToSelect) && (File.Exists(filePathToSelect) || Directory.Exists(filePathToSelect)))
            {
                Process.Start(new ProcessStartInfo("explorer.exe", $"/select,\"{filePathToSelect}\"") { UseShellExecute = true });
                return;
            }
            if (Directory.Exists(folderPath))
            {
                Process.Start(new ProcessStartInfo("explorer.exe", $"\"{folderPath}\"") { UseShellExecute = true });
            }
        }
        catch { }
    }

    public void ActivateMainWindow() => RunOnMainThread(_activateWindowCallback);

    private void RunSyncOnDispatcher(Action action)
    {
        if (_dispatcher.CheckAccess()) action();
        else _dispatcher.Invoke(action);
    }
}
