using System.Globalization;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.App.Helpers;
using SceneShelf.App.Services;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;

namespace SceneShelf.App.Dialogs;

public sealed class SceneEditorDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly StoryScene? _editing;
    private readonly ComboBox _projectBox = new();
    private readonly TextBox _titleBox;
    private readonly ComboBox _statusBox = new();
    private readonly TextBox _durationBox;
    private readonly TextBox _summaryBox;
    private readonly TextBox _actionBox;
    private readonly ComboBox _locationBox = new();
    private readonly StackPanel _charactersPanel = new();
    private readonly Dictionary<Guid, CheckBox> _charChecks = new();

    private readonly TextBox _imagePromptBox;
    private readonly TextBox _videoPromptBox;
    private readonly TextBox _negativePromptBox;
    private readonly TextBox _voiceoverPromptBox;

    private readonly List<Asset> _existingRef;
    private readonly List<Asset> _existingGen;
    private readonly HashSet<Guid> _removedRef = [];
    private readonly HashSet<Guid> _removedGen = [];
    private readonly List<string> _pendingRefPaths = [];
    private readonly List<string> _pendingGenPaths = [];
    private readonly StackPanel _refList = new();
    private readonly StackPanel _genList = new();

    public StoryScene? SavedScene { get; private set; }

    public SceneEditorDialog(SqliteLibraryStore store, Guid? preselectedProjectId, StoryScene? editing = null)
    {
        _store = store;
        _editing = editing;
        _existingRef = editing != null ? store.GetAssetsForScene(editing.Id, SceneAssetRole.Reference) : [];
        _existingGen = editing != null ? store.GetAssetsForScene(editing.Id, SceneAssetRole.Generated) : [];

        Title = editing == null ? "New Scene" : $"Edit Scene {editing.SceneNumber}";
        Width = 650;
        Height = 680;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var outer = new DockPanel { Margin = new Thickness(20) };
        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 14, 0, 0) };
        var cancelBtn = new Button { Content = "Cancel", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var saveBtn = new Button { Content = editing == null ? "Create Scene" : "Save Changes", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        saveBtn.Click += (_, _) => Save();
        footer.Children.Add(cancelBtn);
        footer.Children.Add(saveBtn);
        DockPanel.SetDock(footer, Dock.Bottom);
        outer.Children.Add(footer);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var stack = new StackPanel();
        stack.Children.Add(new TextBlock { Text = Title, FontSize = 18, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 12) });

        var projects = store.GetProjects();
        if (editing == null)
        {
            stack.Children.Add(Label("Project *"));
            foreach (var p in projects) _projectBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
            int idx = preselectedProjectId.HasValue ? projects.FindIndex(p => p.Id == preselectedProjectId.Value) : 0;
            _projectBox.SelectedIndex = Math.Max(0, idx);
            _projectBox.Margin = new Thickness(0, 0, 0, 10);
            _projectBox.SelectionChanged += (_, _) => PopulateProjectCastAndLocations();
            stack.Children.Add(_projectBox);
        }

        stack.Children.Add(Label("Scene Title *"));
        _titleBox = Box(editing?.Title ?? "", 32);
        stack.Children.Add(_titleBox);

        var row = new Grid { Margin = new Thickness(0, 0, 0, 10) };
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        var leftCol = new StackPanel();
        leftCol.Children.Add(Label("Status"));
        foreach (SceneStatus s in Enum.GetValues<SceneStatus>()) _statusBox.Items.Add(new ComboBoxItem { Content = s.ToTitle(), Tag = s });
        _statusBox.SelectedIndex = (int)(editing?.Status ?? SceneStatus.Draft);
        leftCol.Children.Add(_statusBox);
        Grid.SetColumn(leftCol, 0);
        row.Children.Add(leftCol);

        var rightCol = new StackPanel();
        rightCol.Children.Add(Label("Duration (seconds)"));
        _durationBox = Box(editing is { DurationSeconds: > 0 } ? editing.DurationSeconds.ToString("G", CultureInfo.InvariantCulture) : "", 30);
        _durationBox.Margin = new Thickness(0);
        rightCol.Children.Add(_durationBox);
        Grid.SetColumn(rightCol, 2);
        row.Children.Add(rightCol);
        stack.Children.Add(row);

        stack.Children.Add(Label("Scene Description"));
        _summaryBox = Box(editing?.Summary ?? "", 64);
        stack.Children.Add(_summaryBox);

        stack.Children.Add(Label("Action / Movement"));
        _actionBox = Box(editing?.Action ?? "", 60);
        stack.Children.Add(_actionBox);

        stack.Children.Add(Label("Assigned Location"));
        _locationBox.Margin = new Thickness(0, 0, 0, 10);
        stack.Children.Add(_locationBox);

        stack.Children.Add(Label("Assigned Characters"));
        var charCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(10), Margin = new Thickness(0, 0, 0, 12), Child = _charactersPanel };
        stack.Children.Add(charCard);

        var existingPrompts = editing != null ? store.GetPrompts(editing.ProjectId, editing.Id) : [];
        string PromptText(PromptType t) => existingPrompts.Where(p => p.Type == t).OrderByDescending(p => p.ModifiedAt).FirstOrDefault()?.Text ?? "";

        stack.Children.Add(Label("Image Prompt"));
        _imagePromptBox = Box(PromptText(PromptType.Image), 60);
        stack.Children.Add(_imagePromptBox);

        stack.Children.Add(Label("Video Prompt"));
        _videoPromptBox = Box(PromptText(PromptType.Video), 60);
        stack.Children.Add(_videoPromptBox);

        stack.Children.Add(Label("Negative Prompt"));
        _negativePromptBox = Box(PromptText(PromptType.Negative), 52);
        stack.Children.Add(_negativePromptBox);

        stack.Children.Add(Label("Voiceover / Narration"));
        _voiceoverPromptBox = Box(PromptText(PromptType.Voiceover), 56);
        stack.Children.Add(_voiceoverPromptBox);

        stack.Children.Add(Label("Reference Assets"));
        stack.Children.Add(_refList);
        var addRefBtn = new Button { Content = "+ Add Reference Files…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 10) };
        addRefBtn.Click += (_, _) => { AddPending(_pendingRefPaths); RebuildAssetLists(); };
        stack.Children.Add(addRefBtn);

        stack.Children.Add(Label("Generated Assets"));
        stack.Children.Add(_genList);
        var addGenBtn = new Button { Content = "+ Add Generated Files…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 0) };
        addGenBtn.Click += (_, _) => { AddPending(_pendingGenPaths); RebuildAssetLists(); };
        stack.Children.Add(addGenBtn);

        scroll.Content = stack;
        outer.Children.Add(scroll);
        Content = outer;

        PopulateProjectCastAndLocations();
        RebuildAssetLists();
        Loaded += (_, _) => _titleBox.Focus();
    }

    private Guid? CurrentProjectId =>
        _editing?.ProjectId ?? (_projectBox.SelectedItem as ComboBoxItem)?.Tag as Guid?;

    private void PopulateProjectCastAndLocations()
    {
        _locationBox.Items.Clear();
        _charactersPanel.Children.Clear();
        _charChecks.Clear();

        _locationBox.Items.Add(new ComboBoxItem { Content = "No Location", Tag = null });
        if (CurrentProjectId is not { } pid)
        {
            _locationBox.SelectedIndex = 0;
            return;
        }

        var locations = _store.GetLocations(pid);
        foreach (var loc in locations) _locationBox.Items.Add(new ComboBoxItem { Content = loc.Name, Tag = loc.Id });
        int locIdx = _editing?.LocationId is { } lid ? locations.FindIndex(l => l.Id == lid) + 1 : 0;
        _locationBox.SelectedIndex = Math.Max(0, locIdx);

        var assignedCharIds = _editing != null
            ? _store.GetCharactersForScene(_editing.Id).Select(c => c.Id).ToHashSet()
            : new HashSet<Guid>();

        var chars = _store.GetCharacters(pid);
        if (chars.Count == 0)
        {
            _charactersPanel.Children.Add(new TextBlock { Text = "No characters in this project yet.", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
            return;
        }
        foreach (var c in chars)
        {
            var cb = new CheckBox
            {
                Content = string.IsNullOrEmpty(c.Appearance) ? c.Name : $"{c.Name} — {c.Appearance}",
                IsChecked = assignedCharIds.Contains(c.Id),
                Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
                Margin = new Thickness(0, 2, 0, 2)
            };
            _charChecks[c.Id] = cb;
            _charactersPanel.Children.Add(cb);
        }
    }

    private void RebuildAssetLists()
    {
        RebuildList(_refList, _existingRef, _removedRef, _pendingRefPaths);
        RebuildList(_genList, _existingGen, _removedGen, _pendingGenPaths);
    }

    private void RebuildList(StackPanel panel, List<Asset> existing, HashSet<Guid> removed, List<string> pending)
    {
        panel.Children.Clear();
        foreach (var a in existing.Where(x => !removed.Contains(x.Id)))
        {
            panel.Children.Add(AssetRow(a.FileName, () => { removed.Add(a.Id); RebuildAssetLists(); }));
        }
        foreach (var p in pending.ToList())
        {
            panel.Children.Add(AssetRow(Path.GetFileName(p) + " (new)", () => { pending.Remove(p); RebuildAssetLists(); }));
        }
    }

    private static void AddPending(List<string> target)
    {
        foreach (var p in FileDialogs.PickMediaFiles())
        {
            if (!target.Contains(p, StringComparer.OrdinalIgnoreCase)) target.Add(p);
        }
    }

    private void Save()
    {
        try
        {
            var pid = CurrentProjectId ?? throw new ValidationException("Please create a project first.");
            double duration = 0;
            var durText = _durationBox.Text.Trim().Replace(',', '.');
            if (!string.IsNullOrEmpty(durText) &&
                (!double.TryParse(durText, NumberStyles.Float, CultureInfo.InvariantCulture, out duration) || duration < 0))
            {
                throw new ValidationException("Duration must be a non-negative number of seconds.");
            }

            var status = (_statusBox.SelectedItem as ComboBoxItem)?.Tag as SceneStatus? ?? SceneStatus.Draft;
            var locationId = (_locationBox.SelectedItem as ComboBoxItem)?.Tag as Guid?;
            var charIds = _charChecks.Where(kv => kv.Value.IsChecked == true).Select(kv => kv.Key).ToList();

            var prompts = new Dictionary<PromptType, string>
            {
                [PromptType.Image] = _imagePromptBox.Text,
                [PromptType.Video] = _videoPromptBox.Text,
                [PromptType.Negative] = _negativePromptBox.Text,
                [PromptType.Voiceover] = _voiceoverPromptBox.Text
            };

            var newRef = _pendingRefPaths.Count > 0 ? _store.ImportMediaReferences(pid, _pendingRefPaths) : [];
            var newGen = _pendingGenPaths.Count > 0 ? _store.ImportMediaReferences(pid, _pendingGenPaths) : [];

            if (_editing == null)
            {
                SavedScene = _store.CreateScene(
                    pid, _titleBox.Text, _summaryBox.Text, _actionBox.Text, duration, status,
                    charIds, locationId, prompts, newRef.Select(a => a.Id), newGen.Select(a => a.Id));
            }
            else
            {
                SavedScene = _store.UpdateScene(
                    _editing.Id, _titleBox.Text, _summaryBox.Text, _actionBox.Text, duration, status,
                    charIds, locationId, prompts);
                foreach (var aid in _removedRef) _store.DetachAssetFromScene(_editing.Id, aid, SceneAssetRole.Reference);
                foreach (var aid in _removedGen) _store.DetachAssetFromScene(_editing.Id, aid, SceneAssetRole.Generated);
                foreach (var a in newRef) _store.AttachAssetToScene(_editing.Id, a.Id, SceneAssetRole.Reference);
                foreach (var a in newGen) _store.AttachAssetToScene(_editing.Id, a.Id, SceneAssetRole.Generated);
            }
            DialogResult = true;
        }
        catch (Exception ex) { UiHelpers.ShowError("Couldn't Save Scene", ex); }
    }

    private static UIElement AssetRow(string text, Action onRemove)
    {
        var row = new DockPanel { Margin = new Thickness(0, 0, 0, 4) };
        var btn = new Button { Content = "Remove", Style = UiHelpers.ResourceStyle("DangerButtonStyle"), Padding = new Thickness(8, 2, 8, 2) };
        btn.Click += (_, _) => onRemove();
        DockPanel.SetDock(btn, Dock.Right);
        row.Children.Add(btn);
        row.Children.Add(new TextBlock { Text = text, VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
        return row;
    }

    private static TextBlock Label(string t) => new() { Text = t, FontSize = 12, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) };
    private static TextBox Box(string text, double height) => new()
    {
        Style = UiHelpers.ResourceStyle("InputBoxStyle"),
        Text = text,
        Height = height,
        AcceptsReturn = height > 40,
        TextWrapping = TextWrapping.Wrap,
        VerticalScrollBarVisibility = height > 40 ? ScrollBarVisibility.Auto : ScrollBarVisibility.Hidden,
        Margin = new Thickness(0, 0, 0, 10)
    };
}

public sealed class NewPromptDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly ComboBox _projectBox = new();
    private readonly ComboBox _sceneBox = new();
    private readonly ComboBox _typeBox = new();
    private readonly TextBox _titleBox;
    private readonly TextBox _textBox;

    public Prompt? CreatedPrompt { get; private set; }

    public NewPromptDialog(SqliteLibraryStore store, Guid? preselectedProjectId = null, PromptType defaultType = PromptType.Image)
    {
        _store = store;
        Title = "New Prompt";
        Width = 560;
        Height = 520;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var outer = new DockPanel { Margin = new Thickness(20) };
        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 14, 0, 0) };
        var cancelBtn = new Button { Content = "Cancel", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var saveBtn = new Button { Content = "Create Prompt", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        saveBtn.Click += (_, _) => Create();
        footer.Children.Add(cancelBtn);
        footer.Children.Add(saveBtn);
        DockPanel.SetDock(footer, Dock.Bottom);
        outer.Children.Add(footer);

        var stack = new StackPanel();
        stack.Children.Add(new TextBlock { Text = "New Prompt", FontSize = 18, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 12) });

        var projects = store.GetProjects();
        stack.Children.Add(Label("Project *"));
        foreach (var p in projects) _projectBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        int idx = preselectedProjectId.HasValue ? projects.FindIndex(p => p.Id == preselectedProjectId.Value) : 0;
        _projectBox.SelectedIndex = Math.Max(0, idx);
        _projectBox.Margin = new Thickness(0, 0, 0, 10);
        _projectBox.SelectionChanged += (_, _) => PopulateScenes();
        stack.Children.Add(_projectBox);

        stack.Children.Add(Label("Scene (Optional)"));
        _sceneBox.Margin = new Thickness(0, 0, 0, 10);
        stack.Children.Add(_sceneBox);

        stack.Children.Add(Label("Prompt Type"));
        foreach (PromptType t in Enum.GetValues<PromptType>()) _typeBox.Items.Add(new ComboBoxItem { Content = t.ToTitle(), Tag = t });
        _typeBox.SelectedIndex = (int)defaultType;
        _typeBox.Margin = new Thickness(0, 0, 0, 10);
        stack.Children.Add(_typeBox);

        stack.Children.Add(Label("Title *"));
        _titleBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Margin = new Thickness(0, 0, 0, 10) };
        stack.Children.Add(_titleBox);

        stack.Children.Add(Label("Prompt Text"));
        _textBox = new TextBox
        {
            Style = UiHelpers.ResourceStyle("InputBoxStyle"),
            Height = 155,
            AcceptsReturn = true,
            TextWrapping = TextWrapping.Wrap,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto
        };
        stack.Children.Add(_textBox);

        outer.Children.Add(stack);
        Content = outer;
        PopulateScenes();
        Loaded += (_, _) => _titleBox.Focus();
    }

    private void PopulateScenes()
    {
        _sceneBox.Items.Clear();
        _sceneBox.Items.Add(new ComboBoxItem { Content = "Project-wide (No Scene)", Tag = null });
        if ((_projectBox.SelectedItem as ComboBoxItem)?.Tag is Guid pid)
        {
            foreach (var s in _store.GetScenes(pid))
            {
                _sceneBox.Items.Add(new ComboBoxItem { Content = $"Scene {s.SceneNumber}: {s.Title}", Tag = s.Id });
            }
        }
        _sceneBox.SelectedIndex = 0;
    }

    private void Create()
    {
        try
        {
            var pid = (_projectBox.SelectedItem as ComboBoxItem)?.Tag as Guid?
                ?? throw new ValidationException("Please create a project first.");
            var sid = (_sceneBox.SelectedItem as ComboBoxItem)?.Tag as Guid?;
            var type = (_typeBox.SelectedItem as ComboBoxItem)?.Tag as PromptType? ?? PromptType.Image;
            CreatedPrompt = _store.CreatePrompt(pid, sid, _titleBox.Text, type, _textBox.Text);
            DialogResult = true;
        }
        catch (Exception ex) { UiHelpers.ShowError("Couldn't Create Prompt", ex); }
    }

    private static TextBlock Label(string t) => new() { Text = t, FontSize = 12, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) };
}

public sealed class AssetImportDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly ComboBox _projectBox = new();
    private readonly List<string> _paths = [];
    private readonly StackPanel _filesPanel = new();

    public List<Asset> ImportedAssets { get; private set; } = [];

    public AssetImportDialog(SqliteLibraryStore store, Guid? preselectedProjectId = null)
    {
        _store = store;
        Title = "Import Media References";
        Width = 520;
        Height = 440;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var outer = new DockPanel { Margin = new Thickness(20) };
        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 14, 0, 0) };
        var cancelBtn = new Button { Content = "Cancel", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var importBtn = new Button { Content = "Import References", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        importBtn.Click += (_, _) => Import();
        footer.Children.Add(cancelBtn);
        footer.Children.Add(importBtn);
        DockPanel.SetDock(footer, Dock.Bottom);
        outer.Children.Add(footer);

        var stack = new StackPanel();
        stack.Children.Add(new TextBlock { Text = "Import Media References", FontSize = 18, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) });
        stack.Children.Add(new TextBlock { Text = "Original images, videos and audio stay in place and are never moved or copied.", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 14) });

        var projects = store.GetProjects();
        stack.Children.Add(new TextBlock { Text = "Project *", FontSize = 12, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) });
        foreach (var p in projects) _projectBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        int idx = preselectedProjectId.HasValue ? projects.FindIndex(p => p.Id == preselectedProjectId.Value) : 0;
        _projectBox.SelectedIndex = Math.Max(0, idx);
        _projectBox.Margin = new Thickness(0, 0, 0, 12);
        stack.Children.Add(_projectBox);

        var chooseBtn = new Button { Content = "Choose Files…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 0, 0, 10) };
        chooseBtn.Click += (_, _) =>
        {
            foreach (var p in FileDialogs.PickMediaFiles())
            {
                if (!_paths.Contains(p, StringComparer.OrdinalIgnoreCase)) _paths.Add(p);
            }
            Rebuild();
        };
        stack.Children.Add(chooseBtn);

        var scroll = new ScrollViewer { Height = 160, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = _filesPanel };
        stack.Children.Add(new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(10), Child = scroll });

        outer.Children.Add(stack);
        Content = outer;
        Rebuild();
    }

    private void Rebuild()
    {
        _filesPanel.Children.Clear();
        if (_paths.Count == 0)
        {
            _filesPanel.Children.Add(new TextBlock { Text = "No files selected yet.", Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
            return;
        }
        foreach (var p in _paths.ToList())
        {
            var row = new DockPanel { Margin = new Thickness(0, 0, 0, 4) };
            var rm = new Button { Content = "Remove", Style = UiHelpers.ResourceStyle("DangerButtonStyle"), Padding = new Thickness(8, 2, 8, 2) };
            rm.Click += (_, _) => { _paths.Remove(p); Rebuild(); };
            DockPanel.SetDock(rm, Dock.Right);
            row.Children.Add(rm);
            row.Children.Add(new TextBlock { Text = $"{Path.GetFileName(p)} ({SqliteLibraryStore.DetectAssetKind(p)})", VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
            _filesPanel.Children.Add(row);
        }
    }

    private void Import()
    {
        try
        {
            if (_paths.Count == 0) throw new ValidationException("Please choose at least one media file.");
            var pid = (_projectBox.SelectedItem as ComboBoxItem)?.Tag as Guid?
                ?? throw new ValidationException("Please select a project.");
            ImportedAssets = _store.ImportMediaReferences(pid, _paths);
            DialogResult = true;
        }
        catch (Exception ex) { UiHelpers.ShowError("Import Failed", ex); }
    }
}

public sealed class MediaPreviewDialog : Window
{
    private MediaElement? _mediaElement;

    public MediaPreviewDialog(Asset asset)
    {
        Title = asset.FileName;
        Width = 820;
        Height = 620;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var root = new DockPanel { Margin = new Thickness(16) };

        var header = new DockPanel { Margin = new Thickness(0, 0, 0, 12) };
        var closeBtn = new Button { Content = "Done", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true };
        DockPanel.SetDock(closeBtn, Dock.Right);
        header.Children.Add(closeBtn);
        var titleStack = new StackPanel();
        titleStack.Children.Add(new TextBlock { Text = asset.FileName, FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
        titleStack.Children.Add(new TextBlock { Text = asset.LastKnownPath, FontSize = 11, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis });
        header.Children.Add(titleStack);
        DockPanel.SetDock(header, Dock.Top);
        root.Children.Add(header);

        var body = new Border
        {
            Style = UiHelpers.ResourceStyle("CardBorderStyle"),
            Padding = new Thickness(12),
            Child = BuildPreviewContent(asset)
        };
        root.Children.Add(body);
        Content = root;

        Closed += (_, _) =>
        {
            _mediaElement?.Stop();
            _mediaElement?.Close();
        };
    }

    private UIElement BuildPreviewContent(Asset asset)
    {
        if (asset.IsMissing || !File.Exists(asset.LastKnownPath))
        {
            return new TextBlock
            {
                Text = "Original file unavailable at:\n" + asset.LastKnownPath,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
                TextAlignment = TextAlignment.Center,
                Foreground = UiHelpers.ResourceBrush("WarningBrush")
            };
        }

        if (asset.Kind == AssetKind.Image)
        {
            return new Image
            {
                Source = ThumbnailCacheService.LoadFullImage(asset.LastKnownPath),
                Stretch = Stretch.Uniform
            };
        }

        var panel = new DockPanel();
        var controls = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 10, 0, 0) };
        _mediaElement = new MediaElement
        {
            Source = new Uri(asset.LastKnownPath, UriKind.Absolute),
            LoadedBehavior = MediaState.Manual,
            UnloadedBehavior = MediaState.Stop,
            Stretch = Stretch.Uniform
        };
        var playBtn = new Button { Content = "Play", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        playBtn.Click += (_, _) => _mediaElement.Play();
        var pauseBtn = new Button { Content = "Pause", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        pauseBtn.Click += (_, _) => _mediaElement.Pause();
        var stopBtn = new Button { Content = "Stop", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        stopBtn.Click += (_, _) => _mediaElement.Stop();
        controls.Children.Add(playBtn);
        controls.Children.Add(pauseBtn);
        controls.Children.Add(stopBtn);

        DockPanel.SetDock(controls, Dock.Bottom);
        panel.Children.Add(controls);
        panel.Children.Add(_mediaElement);
        _mediaElement.Play();
        return panel;
    }
}
