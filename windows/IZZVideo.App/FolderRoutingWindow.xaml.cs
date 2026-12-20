using System.Windows;
using IZZVideo.Core.Models;
using IZZVideo.Core.Services;

namespace IZZVideo.App;

public partial class FolderRoutingWindow : Window
{
    private readonly YTDLPService _service;
    private bool _isInitializing;

    public FolderRoutingWindow(YTDLPService service)
    {
        InitializeComponent();
        _service = service;
        RefreshUi();
    }

    private void RefreshUi()
    {
        _isInitializing = true;
        var r = _service.FolderRouting;
        SmartRoutingCheckBox.IsChecked = r.SmartRoutingEnabled;
        DefaultFolderPathText.Text = YTDLPService.AbbreviatedPath(r.DefaultFolder);
        Path4KText.Text = string.IsNullOrWhiteSpace(r.Folder4K) ? "(Using Default Folder)" : YTDLPService.AbbreviatedPath(r.Folder4K);
        Path1080Text.Text = string.IsNullOrWhiteSpace(r.Folder1080p) ? "(Using Default Folder)" : YTDLPService.AbbreviatedPath(r.Folder1080p);
        PathVideoText.Text = string.IsNullOrWhiteSpace(r.FolderGeneralVideo) ? "(Using Default Folder)" : YTDLPService.AbbreviatedPath(r.FolderGeneralVideo);
        PathAudioText.Text = string.IsNullOrWhiteSpace(r.FolderAudio) ? "(Using Default Folder)" : YTDLPService.AbbreviatedPath(r.FolderAudio);
        PathThumbText.Text = string.IsNullOrWhiteSpace(r.FolderThumbnails) ? "(Saved beside video)" : YTDLPService.AbbreviatedPath(r.FolderThumbnails);
        _isInitializing = false;
    }

    private void OnSmartToggleChanged(object sender, RoutedEventArgs e)
    {
        if (_isInitializing) return;
        _service.FolderRouting.SmartRoutingEnabled = SmartRoutingCheckBox.IsChecked == true;
        _service.PersistFolderRoutingAndNotify();
        RefreshUi();
    }

    private void OnAutoCreateClick(object sender, RoutedEventArgs e)
    {
        _service.SetupOrganizedFolders();
        RefreshUi();
    }

    private void OnChooseDefaultClick(object sender, RoutedEventArgs e)
    {
        _service.ChooseOutputFolder();
        RefreshUi();
    }

    private void OnOpenDefaultClick(object sender, RoutedEventArgs e) => _service.OpenOutputFolder();

    private void OnChooseCategoryClick(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement el && el.Tag is string tag && Enum.TryParse<FolderRoutingCategory>(tag, out var cat))
        {
            _service.ChooseFolderForCategory(cat);
            RefreshUi();
        }
    }

    private void OnResetCategoryClick(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement el && el.Tag is string tag && Enum.TryParse<FolderRoutingCategory>(tag, out var cat))
        {
            _service.ResetFolderForCategory(cat);
            RefreshUi();
        }
    }

    private void OnOpenCategoryClick(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement el && el.Tag is string tag && Enum.TryParse<FolderRoutingCategory>(tag, out var cat))
            _service.OpenFolderForCategory(cat);
    }

    private void OnCloseClick(object sender, RoutedEventArgs e) => Close();
}
