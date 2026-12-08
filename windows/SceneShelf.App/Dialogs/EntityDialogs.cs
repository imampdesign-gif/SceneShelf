using System.IO;
using System.Windows;
using System.Windows.Controls;
using SceneShelf.App.Helpers;
using SceneShelf.App.Services;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;

namespace SceneShelf.App.Dialogs;

public sealed class CharacterEditorDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly StoryCharacter? _editing;
    private readonly ComboBox _projectBox = new();
    private readonly TextBox _nameBox;
    private readonly TextBox _appearanceBox;
    private readonly TextBox _clothingBox;
    private readonly TextBox _notesBox;
    private readonly List<Asset> _existingAssets;
    private readonly HashSet<Guid> _removedAssetIds = [];
    private readonly List<string> _pendingPaths = [];
    private readonly StackPanel _imagesList = new();

    public StoryCharacter? SavedCharacter { get; private set; }

    public CharacterEditorDialog(SqliteLibraryStore store, Guid? preselectedProjectId, StoryCharacter? editing = null)
    {
        _store = store;
        _editing = editing;
        _existingAssets = editing != null ? store.GetAssetsForCharacter(editing.Id) : [];

        Title = editing == null ? "New Character" : "Edit Character";
        Width = 580;
        Height = 620;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var outer = new DockPanel { Margin = new Thickness(20) };
        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 14, 0, 0) };
        var cancelBtn = new Button { Content = "Cancel", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var saveBtn = new Button { Content = editing == null ? "Create Character" : "Save Changes", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        saveBtn.Click += (_, _) => Save();
        footer.Children.Add(cancelBtn);
        footer.Children.Add(saveBtn);
        DockPanel.SetDock(footer, Dock.Bottom);
        outer.Children.Add(footer);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var stack = new StackPanel();
        stack.Children.Add(new TextBlock { Text = Title, FontSize = 18, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) });
        stack.Children.Add(new TextBlock { Text = "Character details stay consistent across every linked scene.", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 14) });

        if (editing == null)
        {
            stack.Children.Add(Label("Project *"));
            var projects = store.GetProjects();
            foreach (var p in projects) _projectBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
            int idx = preselectedProjectId.HasValue ? projects.FindIndex(p => p.Id == preselectedProjectId.Value) : 0;
            _projectBox.SelectedIndex = Math.Max(0, idx);
            _projectBox.Margin = new Thickness(0, 0, 0, 12);
            stack.Children.Add(_projectBox);
        }

        stack.Children.Add(Label("Character Name *"));
        _nameBox = MultiBox(editing?.Name ?? "", 32);
        stack.Children.Add(_nameBox);

        stack.Children.Add(Label("Physical Appearance"));
        _appearanceBox = MultiBox(editing?.Appearance ?? "", 74);
        stack.Children.Add(_appearanceBox);

        stack.Children.Add(Label("Clothing Description"));
        _clothingBox = MultiBox(editing?.Clothing ?? "", 66);
        stack.Children.Add(_clothingBox);

        stack.Children.Add(Label("Personality & Additional Notes"));
        _notesBox = MultiBox(editing?.Notes ?? "", 66);
        stack.Children.Add(_notesBox);

        stack.Children.Add(Label("Reference Images (referenced in place)"));
        stack.Children.Add(_imagesList);
        var addImgBtn = new Button { Content = "+ Add Reference Images…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 0) };
        addImgBtn.Click += (_, _) =>
        {
            foreach (var p in FileDialogs.PickImages())
            {
                if (!_pendingPaths.Contains(p, StringComparer.OrdinalIgnoreCase)) _pendingPaths.Add(p);
            }
            RebuildImagesList();
        };
        stack.Children.Add(addImgBtn);

        scroll.Content = stack;
        outer.Children.Add(scroll);
        Content = outer;
        RebuildImagesList();
        Loaded += (_, _) => _nameBox.Focus();
    }

    private void RebuildImagesList()
    {
        _imagesList.Children.Clear();
        foreach (var asset in _existingAssets.Where(a => !_removedAssetIds.Contains(a.Id)))
        {
            _imagesList.Children.Add(FileChip(asset.FileName, () => { _removedAssetIds.Add(asset.Id); RebuildImagesList(); }));
        }
        foreach (var path in _pendingPaths.ToList())
        {
            _imagesList.Children.Add(FileChip(Path.GetFileName(path) + " (new)", () => { _pendingPaths.Remove(path); RebuildImagesList(); }));
        }
    }

    private void Save()
    {
        try
        {
            var projectId = _editing?.ProjectId ?? ((_projectBox.SelectedItem as ComboBoxItem)?.Tag as Guid?
                ?? throw new ValidationException("Please create a project first."));
            var imported = _pendingPaths.Count > 0 ? _store.ImportMediaReferences(projectId, _pendingPaths, AssetKind.Image) : [];

            if (_editing == null)
            {
                SavedCharacter = _store.CreateCharacter(projectId, _nameBox.Text, _appearanceBox.Text, _clothingBox.Text, _notesBox.Text, imported.Select(a => a.Id));
            }
            else
            {
                SavedCharacter = _store.UpdateCharacter(_editing.Id, _nameBox.Text, _appearanceBox.Text, _clothingBox.Text, _notesBox.Text);
                foreach (var rid in _removedAssetIds) _store.DetachAssetFromCharacter(_editing.Id, rid);
                foreach (var a in imported) _store.AttachAssetToCharacter(_editing.Id, a.Id);
            }
            DialogResult = true;
        }
        catch (Exception ex) { UiHelpers.ShowError("Couldn't Save Character", ex); }
    }

    private static UIElement FileChip(string text, Action onRemove)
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
    private static TextBox MultiBox(string text, double height) => new()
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

public sealed class LocationEditorDialog : Window
{
    private readonly SqliteLibraryStore _store;
    private readonly StoryLocation? _editing;
    private readonly ComboBox _projectBox = new();
    private readonly TextBox _nameBox;
    private readonly TextBox _summaryBox;
    private readonly TextBox _envBox;
    private readonly TextBox _lightBox;
    private readonly List<Asset> _existingAssets;
    private readonly HashSet<Guid> _removedAssetIds = [];
    private readonly List<string> _pendingPaths = [];
    private readonly StackPanel _imagesList = new();

    public StoryLocation? SavedLocation { get; private set; }

    public LocationEditorDialog(SqliteLibraryStore store, Guid? preselectedProjectId, StoryLocation? editing = null)
    {
        _store = store;
        _editing = editing;
        _existingAssets = editing != null ? store.GetAssetsForLocation(editing.Id) : [];

        Title = editing == null ? "New Location" : "Edit Location";
        Width = 580;
        Height = 620;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var outer = new DockPanel { Margin = new Thickness(20) };
        var footer = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 14, 0, 0) };
        var cancelBtn = new Button { Content = "Cancel", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
        var saveBtn = new Button { Content = editing == null ? "Create Location" : "Save Changes", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsDefault = true };
        saveBtn.Click += (_, _) => Save();
        footer.Children.Add(cancelBtn);
        footer.Children.Add(saveBtn);
        DockPanel.SetDock(footer, Dock.Bottom);
        outer.Children.Add(footer);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var stack = new StackPanel();
        stack.Children.Add(new TextBlock { Text = Title, FontSize = 18, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 12) });

        if (editing == null)
        {
            stack.Children.Add(Label("Project *"));
            var projects = store.GetProjects();
            foreach (var p in projects) _projectBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
            int idx = preselectedProjectId.HasValue ? projects.FindIndex(p => p.Id == preselectedProjectId.Value) : 0;
            _projectBox.SelectedIndex = Math.Max(0, idx);
            _projectBox.Margin = new Thickness(0, 0, 0, 12);
            stack.Children.Add(_projectBox);
        }

        stack.Children.Add(Label("Location Name *"));
        _nameBox = Box(editing?.Name ?? "", 32);
        stack.Children.Add(_nameBox);
        stack.Children.Add(Label("Description"));
        _summaryBox = Box(editing?.Summary ?? "", 74);
        stack.Children.Add(_summaryBox);
        stack.Children.Add(Label("Environment Details"));
        _envBox = Box(editing?.Environment ?? "", 66);
        stack.Children.Add(_envBox);
        stack.Children.Add(Label("Lighting & Atmosphere"));
        _lightBox = Box(editing?.Lighting ?? "", 66);
        stack.Children.Add(_lightBox);

        stack.Children.Add(Label("Reference Images (referenced in place)"));
        stack.Children.Add(_imagesList);
        var addImgBtn = new Button { Content = "+ Add Reference Images…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 0) };
        addImgBtn.Click += (_, _) =>
        {
            foreach (var p in FileDialogs.PickImages())
            {
                if (!_pendingPaths.Contains(p, StringComparer.OrdinalIgnoreCase)) _pendingPaths.Add(p);
            }
            RebuildImagesList();
        };
        stack.Children.Add(addImgBtn);

        scroll.Content = stack;
        outer.Children.Add(scroll);
        Content = outer;
        RebuildImagesList();
        Loaded += (_, _) => _nameBox.Focus();
    }

    private void RebuildImagesList()
    {
        _imagesList.Children.Clear();
        foreach (var asset in _existingAssets.Where(a => !_removedAssetIds.Contains(a.Id)))
        {
            _imagesList.Children.Add(Row(asset.FileName, () => { _removedAssetIds.Add(asset.Id); RebuildImagesList(); }));
        }
        foreach (var path in _pendingPaths.ToList())
        {
            _imagesList.Children.Add(Row(Path.GetFileName(path) + " (new)", () => { _pendingPaths.Remove(path); RebuildImagesList(); }));
        }
    }

    private void Save()
    {
        try
        {
            var projectId = _editing?.ProjectId ?? ((_projectBox.SelectedItem as ComboBoxItem)?.Tag as Guid?
                ?? throw new ValidationException("Please create a project first."));
            var imported = _pendingPaths.Count > 0 ? _store.ImportMediaReferences(projectId, _pendingPaths, AssetKind.Image) : [];

            if (_editing == null)
            {
                SavedLocation = _store.CreateLocation(projectId, _nameBox.Text, _summaryBox.Text, _envBox.Text, _lightBox.Text, imported.Select(a => a.Id));
            }
            else
            {
                SavedLocation = _store.UpdateLocation(_editing.Id, _nameBox.Text, _summaryBox.Text, _envBox.Text, _lightBox.Text);
                foreach (var rid in _removedAssetIds) _store.DetachAssetFromLocation(_editing.Id, rid);
                foreach (var a in imported) _store.AttachAssetToLocation(_editing.Id, a.Id);
            }
            DialogResult = true;
        }
        catch (Exception ex) { UiHelpers.ShowError("Couldn't Save Location", ex); }
    }

    private static UIElement Row(string text, Action onRemove)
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
