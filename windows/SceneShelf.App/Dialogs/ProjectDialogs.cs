using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.App.Helpers;
using SceneShelf.App.Services;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;
using SceneShelf.Core.Services;

namespace SceneShelf.App.Dialogs;

public sealed class ProjectEditorDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly Project? _editing;
    private readonly TextBox _nameBox;
    private readonly TextBox _summaryBox;
    private readonly ComboBox _statusBox;
    private string? _coverPath;
    private readonly TextBlock _coverStatusText;
    private readonly Image _coverPreview;
    private readonly Button _removeCoverBtn;

    public Project? SavedProject { get; private set; }

    public ProjectEditorDialog(SqliteLibraryStore store, Project? editing = null)
    {
        _store = store;
        _editing = editing;
        _coverPath = editing?.CoverImagePath;

        Title = editing == null ? "New Project" : "Edit Project";
        Width = 520;
        SizeToContent = SizeToContent.Height;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ResizeMode = ResizeMode.NoResize;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var root = new StackPanel { Margin = new Thickness(20) };
        root.Children.Add(new TextBlock
        {
            Text = editing == null ? "New Project" : "Edit Project",
            FontSize = 18,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
            Margin = new Thickness(0, 0, 0, 4)
        });
        root.Children.Add(new TextBlock
        {
            Text = "Organize your production characters, locations, scenes, prompts and assets.",
            FontSize = 12,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            Margin = new Thickness(0, 0, 0, 14)
        });

        root.Children.Add(FieldLabel("Project Name *"));
        _nameBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Text = editing?.Name ?? "", Margin = new Thickness(0, 0, 0, 12) };
        root.Children.Add(_nameBox);

        root.Children.Add(FieldLabel("Description"));
        _summaryBox = new TextBox
        {
            Style = UiHelpers.ResourceStyle("InputBoxStyle"),
            Text = editing?.Summary ?? "",
            AcceptsReturn = true,
            TextWrapping = TextWrapping.Wrap,
            Height = 76,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            Margin = new Thickness(0, 0, 0, 12)
        };
        root.Children.Add(_summaryBox);

        root.Children.Add(FieldLabel("Status"));
        _statusBox = new ComboBox { Margin = new Thickness(0, 0, 0, 14), Padding = new Thickness(8, 5, 8, 5) };
        foreach (ProjectStatus s in Enum.GetValues<ProjectStatus>())
        {
            _statusBox.Items.Add(new ComboBoxItem { Content = s.ToTitle(), Tag = s });
        }
        _statusBox.SelectedIndex = (int)(editing?.Status ?? ProjectStatus.Planning);
        root.Children.Add(_statusBox);

        root.Children.Add(FieldLabel("Cover Image (referenced in place)"));
        var coverRow = new DockPanel { Margin = new Thickness(0, 0, 0, 18) };
        _coverPreview = new Image { Width = 96, Height = 54, Stretch = Stretch.UniformToFill };
        var previewBorder = new Border
        {
            Width = 96,
            Height = 54,
            CornerRadius = new CornerRadius(6),
            BorderBrush = UiHelpers.ResourceBrush("BorderBrushColor"),
            BorderThickness = new Thickness(1),
            Background = UiHelpers.ResourceBrush("SubtleSurfaceBrush"),
            ClipToBounds = true,
            Margin = new Thickness(0, 0, 12, 0),
            Child = _coverPreview
        };
        DockPanel.SetDock(previewBorder, Dock.Left);
        coverRow.Children.Add(previewBorder);

        var coverControls = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        _coverStatusText = new TextBlock
        {
            FontSize = 12,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            TextTrimming = TextTrimming.CharacterEllipsis,
            Margin = new Thickness(0, 0, 0, 6)
        };
        coverControls.Children.Add(_coverStatusText);

        var coverBtns = new StackPanel { Orientation = Orientation.Horizontal };
        var chooseBtn = new Button { Content = "Choose Image…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        chooseBtn.Click += (_, _) =>
        {
            var path = FileDialogs.PickSingleImage("Choose Project Cover Image");
            if (path != null) { _coverPath = path; RefreshCoverPreview(); }
        };
        _removeCoverBtn = new Button { Content = "Remove", Style = UiHelpers.ResourceStyle("DangerButtonStyle") };
        _removeCoverBtn.Click += (_, _) => { _coverPath = null; RefreshCoverPreview(); };
        coverBtns.Children.Add(chooseBtn);
        coverBtns.Children.Add(_removeCoverBtn);
        coverControls.Children.Add(coverBtns);
        coverRow.Children.Add(coverControls);
        root.Children.Add(coverRow);

        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var cancelBtn = new Button { Content = "Cancel", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var saveBtn = new Button { Content = editing == null ? "Create Project" : "Save Changes", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        saveBtn.Click += (_, _) => Save();
        footer.Children.Add(cancelBtn);
        footer.Children.Add(saveBtn);
        root.Children.Add(footer);

        Content = root;
        RefreshCoverPreview();
        Loaded += (_, _) => _nameBox.Focus();
    }

    private void RefreshCoverPreview()
    {
        if (string.IsNullOrWhiteSpace(_coverPath))
        {
            _coverPreview.Source = null;
            _coverStatusText.Text = "No cover image selected";
            _coverStatusText.Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush");
            _removeCoverBtn.Visibility = Visibility.Collapsed;
        }
        else if (File.Exists(_coverPath))
        {
            _coverPreview.Source = ThumbnailCacheService.LoadImageThumbnail(_coverPath, 240);
            _coverStatusText.Text = Path.GetFileName(_coverPath);
            _coverStatusText.Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush");
            _removeCoverBtn.Visibility = Visibility.Visible;
        }
        else
        {
            _coverPreview.Source = null;
            _coverStatusText.Text = $"Missing: {Path.GetFileName(_coverPath)}";
            _coverStatusText.Foreground = UiHelpers.ResourceBrush("WarningBrush");
            _removeCoverBtn.Visibility = Visibility.Visible;
        }
    }

    private void Save()
    {
        try
        {
            var status = (_statusBox.SelectedItem as ComboBoxItem)?.Tag as ProjectStatus? ?? ProjectStatus.Planning;
            SavedProject = _editing == null
                ? _store.CreateProject(_nameBox.Text, _summaryBox.Text, status, _coverPath)
                : _store.UpdateProject(_editing.Id, _nameBox.Text, _summaryBox.Text, status, _coverPath);
            DialogResult = true;
        }
        catch (Exception ex)
        {
            UiHelpers.ShowError("Couldn't Save Project", ex);
        }
    }

    private static TextBlock FieldLabel(string text) => new()
    {
        Text = text,
        FontSize = 12,
        FontWeight = FontWeights.SemiBold,
        Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
        Margin = new Thickness(0, 0, 0, 4)
    };
}

public sealed class ExportProjectDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly Project _project;
    private readonly RadioButton _zipRadio;
    private readonly RadioButton _jsonRadio;
    private readonly RadioButton _mdRadio;
    private readonly TextBlock _statusBanner;
    private readonly TextBlock _exportedFileText;
    private readonly Button _revealBtn;
    private string? _lastExportPath;

    public ExportProjectDialog(SqliteLibraryStore store, Project project)
    {
        _store = store;
        _project = project;

        Title = $"Export “{project.Name}”";
        Width = 540;
        SizeToContent = SizeToContent.Height;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ResizeMode = ResizeMode.NoResize;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var service = new ExportService(store);
        var payload = service.BuildPayload(project.Id);

        var root = new StackPanel { Margin = new Thickness(20) };
        root.Children.Add(new TextBlock
        {
            Text = $"Export “{project.Name}”",
            FontSize = 18,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
            Margin = new Thickness(0, 0, 0, 4)
        });
        root.Children.Add(new TextBlock
        {
            Text = $"{payload.Scenes.Count} scenes · {payload.Characters.Count} characters · {payload.Locations.Count} locations · {payload.Prompts.Count} prompts · {payload.Assets.Count} asset references",
            FontSize = 12,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            Margin = new Thickness(0, 0, 0, 14)
        });

        var formatCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(14), Margin = new Thickness(0, 0, 0, 12) };
        var formatStack = new StackPanel();
        formatStack.Children.Add(new TextBlock { Text = "Export Format", FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 8) });
        _zipRadio = new RadioButton { Content = "ZIP Package (.zip) — project.json, project.md & asset-references-report.md", IsChecked = true, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 6) };
        _jsonRadio = new RadioButton { Content = "JSON (.json) — Structured relationships, scene order, prompts & metadata", Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 6) };
        _mdRadio = new RadioButton { Content = "Markdown (.md) — Human-readable production bible", Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") };
        formatStack.Children.Add(_zipRadio);
        formatStack.Children.Add(_jsonRadio);
        formatStack.Children.Add(_mdRadio);
        formatCard.Child = formatStack;
        root.Children.Add(formatCard);

        var noticeCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(14), Margin = new Thickness(0, 0, 0, 14) };
        var noticeStack = new StackPanel();
        _statusBanner = new TextBlock
        {
            FontWeight = FontWeights.SemiBold,
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 6)
        };
        if (payload.MissingSummary.MissingCount == 0 && !payload.MissingSummary.CoverImageMissing)
        {
            _statusBanner.Text = payload.MissingSummary.TotalAssetReferences == 0
                ? "No asset references to verify."
                : $"All {payload.MissingSummary.TotalAssetReferences} referenced media files are available.";
            _statusBanner.Foreground = UiHelpers.ResourceBrush("SuccessBrush");
        }
        else
        {
            _statusBanner.Text = $"{payload.MissingSummary.MissingCount} missing asset(s){(payload.MissingSummary.CoverImageMissing ? " + missing cover" : "")} detected — they will be flagged clearly in the export.";
            _statusBanner.Foreground = UiHelpers.ResourceBrush("WarningBrush");
        }
        noticeStack.Children.Add(_statusBanner);
        noticeStack.Children.Add(new TextBlock
        {
            Text = ExportService.MediaStorageNotice,
            FontSize = 12,
            TextWrapping = TextWrapping.Wrap,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush")
        });
        noticeCard.Child = noticeStack;
        root.Children.Add(noticeCard);

        var resultRow = new DockPanel { Margin = new Thickness(0, 0, 0, 14) };
        _revealBtn = new Button { Content = "Show in Explorer", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Visibility = Visibility.Collapsed };
        _revealBtn.Click += (_, _) => { if (_lastExportPath != null) FileDialogs.RevealInExplorer(_lastExportPath); };
        DockPanel.SetDock(_revealBtn, Dock.Right);
        resultRow.Children.Add(_revealBtn);
        _exportedFileText = new TextBlock { VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("SuccessBrush"), TextTrimming = TextTrimming.CharacterEllipsis };
        resultRow.Children.Add(_exportedFileText);
        root.Children.Add(resultRow);

        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var closeBtn = new Button { Content = "Close", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var exportBtn = new Button { Content = "Export…", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        exportBtn.Click += (_, _) => RunExport();
        footer.Children.Add(closeBtn);
        footer.Children.Add(exportBtn);
        root.Children.Add(footer);

        Content = root;
    }

    private void RunExport()
    {
        var format = _jsonRadio.IsChecked == true ? ExportFormat.Json
            : _mdRadio.IsChecked == true ? ExportFormat.Markdown
            : ExportFormat.Zip;

        var dest = FileDialogs.PickExportDestination(format, _project.Name);
        if (dest == null) return;

        try
        {
            new ExportService(_store).ExportProject(_project.Id, format, dest);
            _lastExportPath = dest;
            _exportedFileText.Text = $"Exported: {Path.GetFileName(dest)}";
            _revealBtn.Visibility = Visibility.Visible;
        }
        catch (Exception ex)
        {
            UiHelpers.ShowError("Export Failed", ex);
        }
    }
}
