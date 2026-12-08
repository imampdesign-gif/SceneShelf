using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.App.Dialogs;
using SceneShelf.App.Helpers;
using SceneShelf.App.Services;
using SceneShelf.App.Themes;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;
using SceneShelf.Core.Services;

namespace SceneShelf.App.Views;

public static class AssetWidgets
{
    public static Border CreateAssetCard(AppController controller, Asset asset, bool showProject, Window owner)
    {
        var card = new Border
        {
            Style = UiHelpers.ResourceStyle("CardBorderStyle"),
            Width = 236,
            Margin = new Thickness(0, 0, 14, 14),
            ClipToBounds = true,
            Cursor = System.Windows.Input.Cursors.Hand
        };
        var root = new StackPanel();
        var top = new Grid { Height = 124, Background = UiHelpers.ResourceBrush("SubtleSurfaceBrush") };

        if (asset.Kind == AssetKind.Image && !asset.IsMissing && File.Exists(asset.LastKnownPath))
        {
            var bmp = ThumbnailCacheService.LoadImageThumbnail(asset.LastKnownPath, 420);
            if (bmp != null) top.Children.Add(new Image { Source = bmp, Stretch = Stretch.UniformToFill });
        }
        else
        {
            top.Children.Add(new TextBlock
            {
                Text = asset.IsMissing ? "MISSING" : asset.Kind.ToTitle().ToUpperInvariant(),
                FontWeight = FontWeights.SemiBold,
                Foreground = UiHelpers.ResourceBrush(asset.IsMissing ? "WarningBrush" : "SecondaryTextBrush"),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            });
        }

        var kindBadge = UiHelpers.CreateBadge(asset.Kind.ToTitle(), UiHelpers.TintForId(asset.Id));
        kindBadge.HorizontalAlignment = HorizontalAlignment.Left;
        kindBadge.VerticalAlignment = VerticalAlignment.Top;
        kindBadge.Margin = new Thickness(8);
        top.Children.Add(kindBadge);

        if (asset.IsMissing)
        {
            var missBadge = UiHelpers.CreateBadge("Missing", Color.FromRgb(234, 88, 12));
            missBadge.HorizontalAlignment = HorizontalAlignment.Right;
            missBadge.VerticalAlignment = VerticalAlignment.Top;
            missBadge.Margin = new Thickness(8);
            top.Children.Add(missBadge);
        }
        else if (showProject && controller.Store.GetProject(asset.ProjectId) is { } proj)
        {
            var pBadge = UiHelpers.CreateBadge(proj.Name, Colors.SlateGray);
            pBadge.HorizontalAlignment = HorizontalAlignment.Right;
            pBadge.VerticalAlignment = VerticalAlignment.Top;
            pBadge.Margin = new Thickness(8);
            top.Children.Add(pBadge);
        }

        root.Children.Add(top);
        root.Children.Add(new Border { Height = 1, Background = UiHelpers.ResourceBrush("BorderBrushColor") });

        var body = new StackPanel { Margin = new Thickness(11) };
        body.Children.Add(new TextBlock { Text = asset.FileName, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 0, 0, 3) });
        var statusLine = asset.IsMissing
            ? "Missing file"
            : $"{DisplayHelpers.FormatFileSize(asset.FileSize)} · {asset.FileExtension.ToUpperInvariant()}";
        body.Children.Add(new TextBlock { Text = statusLine, FontSize = 11, Foreground = UiHelpers.ResourceBrush(asset.IsMissing ? "WarningBrush" : "SecondaryTextBrush") });
        root.Children.Add(body);
        card.Child = root;
        card.MouseLeftButtonUp += (_, _) => controller.OpenAsset(asset.Id);

        var menu = new ContextMenu();
        var openItem = new MenuItem { Header = "Open & Preview" };
        openItem.Click += (_, _) => controller.OpenAsset(asset.Id);
        var relinkItem = new MenuItem { Header = asset.IsMissing ? "Relink Missing File…" : "Relink File…" };
        relinkItem.Click += (_, _) =>
        {
            var picked = FileDialogs.PickMediaFiles($"Relink “{asset.FileName}”", allowMultiple: false).FirstOrDefault();
            if (picked != null) { controller.Store.RelinkAsset(asset.Id, picked); controller.NotifyDataChanged(); }
        };
        var delItem = new MenuItem { Header = "Remove Reference…" };
        delItem.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Remove Reference", $"Remove reference to “{asset.FileName}”? The original file on disk will NOT be deleted."))
            {
                if (controller.SelectedAssetId == asset.Id) controller.SelectedAssetId = null;
                controller.Store.DeleteAssetReference(asset.Id);
                controller.NotifyDataChanged();
            }
        };
        menu.Items.Add(openItem);
        menu.Items.Add(relinkItem);
        menu.Items.Add(new Separator());
        menu.Items.Add(delItem);
        card.ContextMenu = menu;
        return card;
    }

    public static Border CreateLinkedAssetTile(AppController controller, Asset asset, Action onUnlink, Window owner)
    {
        var card = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Width = 196, Margin = new Thickness(0, 0, 12, 12), ClipToBounds = true };
        var root = new StackPanel();
        var thumb = new Grid { Height = 104, Background = UiHelpers.ResourceBrush("SubtleSurfaceBrush"), Cursor = System.Windows.Input.Cursors.Hand };
        if (asset.Kind == AssetKind.Image && !asset.IsMissing && File.Exists(asset.LastKnownPath))
        {
            var bmp = ThumbnailCacheService.LoadImageThumbnail(asset.LastKnownPath, 360);
            if (bmp != null) thumb.Children.Add(new Image { Source = bmp, Stretch = Stretch.UniformToFill });
        }
        else
        {
            thumb.Children.Add(new TextBlock
            {
                Text = asset.IsMissing ? "MISSING" : asset.Kind.ToTitle().ToUpperInvariant(),
                FontWeight = FontWeights.SemiBold,
                Foreground = UiHelpers.ResourceBrush(asset.IsMissing ? "WarningBrush" : "SecondaryTextBrush"),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            });
        }
        thumb.MouseLeftButtonUp += (_, _) => new MediaPreviewDialog(asset) { Owner = owner }.ShowDialog();
        root.Children.Add(thumb);

        var body = new StackPanel { Margin = new Thickness(8) };
        body.Children.Add(new TextBlock { Text = asset.FileName, FontSize = 12, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 0, 0, 4) });
        var row = new DockPanel();
        var rm = new Button { Content = "Unlink", Style = UiHelpers.ResourceStyle("DangerButtonStyle"), Padding = new Thickness(6, 2, 6, 2), FontSize = 11 };
        rm.Click += (_, _) => onUnlink();
        DockPanel.SetDock(rm, Dock.Right);
        row.Children.Add(rm);
        if (asset.IsMissing)
        {
            var rl = new Button { Content = "Relink…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(6, 2, 6, 2), FontSize = 11 };
            rl.Click += (_, _) =>
            {
                var picked = FileDialogs.PickMediaFiles($"Relink “{asset.FileName}”", allowMultiple: false).FirstOrDefault();
                if (picked != null) { controller.Store.RelinkAsset(asset.Id, picked); controller.NotifyDataChanged(); }
            };
            row.Children.Add(rl);
        }
        else
        {
            row.Children.Add(new TextBlock { Text = DisplayHelpers.FormatFileSize(asset.FileSize), FontSize = 11, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        }
        body.Children.Add(row);
        root.Children.Add(body);
        card.Child = root;
        return card;
    }
}

public sealed class AssetsView : DockPanel
{
    private readonly AppController _controller;
    private readonly Window _owner;
    private string _search = "";
    private Guid? _projectFilterId;
    private AssetKind? _kindFilter;
    private AssetAvailabilityFilter _availFilter = AssetAvailabilityFilter.All;
    private AssetSortOrder _sortOrder = AssetSortOrder.Newest;
    private readonly StackPanel _host = new();

    public AssetsView(AppController controller, Window owner)
    {
        _controller = controller;
        _owner = owner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        if (controller.SelectedAssetId is { } aid && controller.Store.GetAsset(aid) is { } selected)
        {
            Children.Add(new AssetDetailView(controller, selected, owner));
            return;
        }

        var projects = controller.Store.GetProjects();
        var bar = new DockPanel { Margin = new Thickness(28, 22, 28, 12) };
        var rightBtns = new StackPanel { Orientation = Orientation.Horizontal };
        var verifyBtn = new Button { Content = "Verify Files", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        verifyBtn.Click += (_, _) => { controller.Store.VerifyAssets(_projectFilterId); controller.NotifyDataChanged(); };
        var importBtn = new Button { Content = "+ Import Files…", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsEnabled = projects.Count > 0 };
        importBtn.Click += (_, _) =>
        {
            var dlg = new AssetImportDialog(controller.Store, _projectFilterId) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        rightBtns.Children.Add(verifyBtn);
        rightBtns.Children.Add(importBtn);
        DockPanel.SetDock(rightBtns, Dock.Right);
        bar.Children.Add(rightBtns);

        var filters = new StackPanel { Orientation = Orientation.Horizontal };
        var searchBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Width = 190, Margin = new Thickness(0, 0, 8, 0) };
        searchBox.TextChanged += (_, _) => { _search = searchBox.Text; Refresh(); };
        var kindBox = new ComboBox { Width = 110, Margin = new Thickness(0, 0, 8, 0) };
        kindBox.Items.Add(new ComboBoxItem { Content = "All Types", Tag = null });
        foreach (AssetKind k in Enum.GetValues<AssetKind>()) kindBox.Items.Add(new ComboBoxItem { Content = k.ToTitle(), Tag = k });
        kindBox.SelectedIndex = 0;
        kindBox.SelectionChanged += (_, _) => { _kindFilter = (kindBox.SelectedItem as ComboBoxItem)?.Tag as AssetKind?; Refresh(); };
        var availBox = new ComboBox { Width = 110, Margin = new Thickness(0, 0, 8, 0) };
        availBox.Items.Add(new ComboBoxItem { Content = "All Files", Tag = AssetAvailabilityFilter.All });
        availBox.Items.Add(new ComboBoxItem { Content = "Available", Tag = AssetAvailabilityFilter.Available });
        availBox.Items.Add(new ComboBoxItem { Content = "Missing", Tag = AssetAvailabilityFilter.Missing });
        availBox.SelectedIndex = 0;
        availBox.SelectionChanged += (_, _) => { _availFilter = (availBox.SelectedItem as ComboBoxItem)?.Tag as AssetAvailabilityFilter? ?? AssetAvailabilityFilter.All; Refresh(); };
        var projBox = new ComboBox { Width = 140, Margin = new Thickness(0, 0, 12, 0) };
        projBox.Items.Add(new ComboBoxItem { Content = "All Projects", Tag = null });
        foreach (var p in projects) projBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        projBox.SelectedIndex = 0;
        projBox.SelectionChanged += (_, _) => { _projectFilterId = (projBox.SelectedItem as ComboBoxItem)?.Tag as Guid?; Refresh(); };
        filters.Children.Add(searchBox);
        filters.Children.Add(kindBox);
        filters.Children.Add(availBox);
        filters.Children.Add(projBox);
        DockPanel.SetDock(filters, Dock.Right);
        bar.Children.Add(filters);

        bar.Children.Add(new TextBlock { Text = "Assets", FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        Children.Add(new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(28, 6, 28, 28), Content = _host });
        Refresh();
    }

    private void Refresh()
    {
        _host.Children.Clear();
        var projects = _controller.Store.GetProjects();
        if (projects.Count == 0)
        {
            _host.Children.Add(UiHelpers.CreateEmptyPanel("Create a Project First", "Asset references belong to a project. Originals stay on disk untouched.", "+ New Project", () =>
            {
                var dlg = new ProjectEditorDialog(_controller.Store) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }
        var all = _controller.Store.GetAssets();
        if (all.Count == 0)
        {
            _host.Children.Add(UiHelpers.CreateEmptyPanel("No Linked Assets Yet", "Import references to images, videos or audio files without moving or copying originals.", "+ Import Files…", () =>
            {
                var dlg = new AssetImportDialog(_controller.Store, _projectFilterId) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }

        int missingCount = all.Count(a => a.IsMissing);
        if (missingCount > 0)
        {
            var banner = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(12), Margin = new Thickness(0, 0, 0, 16) };
            banner.Child = new TextBlock
            {
                Text = $"{missingCount} referenced file(s) are missing. Open or right-click an asset to relink without losing scene or character connections.",
                Foreground = UiHelpers.ResourceBrush("WarningBrush"),
                FontWeight = FontWeights.SemiBold
            };
            _host.Children.Add(banner);
        }

        var visible = LibraryFilters.FilterAssets(all, _search, _projectFilterId, _kindFilter, _availFilter, _sortOrder);
        if (visible.Count == 0)
        {
            _host.Children.Add(UiHelpers.CreateEmptyPanel("No Matching Assets", "Try adjusting your search or filters."));
            return;
        }

        var wrap = new WrapPanel();
        foreach (var a in visible) wrap.Children.Add(AssetWidgets.CreateAssetCard(_controller, a, _projectFilterId == null, _owner));
        _host.Children.Add(wrap);
    }
}

public sealed class AssetDetailView : DockPanel
{
    public AssetDetailView(AppController controller, Asset asset, Window owner)
    {
        Background = UiHelpers.ResourceBrush("WindowBgBrush");
        var bar = new DockPanel { Margin = new Thickness(24, 16, 24, 12) };
        var actions = new StackPanel { Orientation = Orientation.Horizontal };
        var previewBtn = new Button { Content = "Open Preview Window", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        previewBtn.Click += (_, _) => new MediaPreviewDialog(asset) { Owner = owner }.ShowDialog();
        var verifyBtn = new Button { Content = "Verify File", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        verifyBtn.Click += (_, _) => { controller.Store.VerifyAssets(asset.ProjectId); controller.NotifyDataChanged(); };
        var relinkBtn = new Button { Content = asset.IsMissing ? "Relink Missing File…" : "Relink…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        relinkBtn.Click += (_, _) =>
        {
            var picked = FileDialogs.PickMediaFiles($"Relink “{asset.FileName}”", allowMultiple: false).FirstOrDefault();
            if (picked != null) { controller.Store.RelinkAsset(asset.Id, picked); controller.NotifyDataChanged(); }
        };
        var delBtn = new Button { Content = "Remove Reference…", Style = UiHelpers.ResourceStyle("DangerButtonStyle") };
        delBtn.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Remove Reference", $"Remove reference to “{asset.FileName}”? The original file on disk will NOT be moved or deleted."))
            {
                controller.SelectedAssetId = null;
                controller.Store.DeleteAssetReference(asset.Id);
                controller.NotifyDataChanged();
            }
        };
        actions.Children.Add(previewBtn);
        actions.Children.Add(verifyBtn);
        actions.Children.Add(relinkBtn);
        actions.Children.Add(delBtn);
        DockPanel.SetDock(actions, Dock.Right);
        bar.Children.Add(actions);

        var backBtn = new Button { Content = "← Assets", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 12, 0) };
        backBtn.Click += (_, _) => { controller.SelectedAssetId = null; controller.NotifyDataChanged(); };
        DockPanel.SetDock(backBtn, Dock.Left);
        bar.Children.Add(backBtn);
        bar.Children.Add(new TextBlock { Text = asset.FileName, FontSize = 20, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var root = new StackPanel { Margin = new Thickness(24, 6, 24, 28), MaxWidth = 1040 };

        // Preview box
        var previewCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Height = 300, Padding = new Thickness(12), Margin = new Thickness(0, 0, 0, 18) };
        if (asset.IsMissing || !File.Exists(asset.LastKnownPath))
        {
            previewCard.Child = new TextBlock { Text = $"File missing at:\n{asset.LastKnownPath}", TextAlignment = TextAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("WarningBrush") };
        }
        else if (asset.Kind == AssetKind.Image)
        {
            previewCard.Child = new Image { Source = ThumbnailCacheService.LoadFullImage(asset.LastKnownPath), Stretch = Stretch.Uniform };
        }
        else
        {
            previewCard.Child = new TextBlock { Text = $"{asset.Kind.ToTitle()} file ready — click “Open Preview Window” above to play.", HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") };
        }
        root.Children.Add(previewCard);

        // Metadata
        root.Children.Add(UiHelpers.CreateSectionHeader("File Reference Metadata"));
        var metaCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(14), Margin = new Thickness(0, 0, 0, 18) };
        var metaStack = new StackPanel();
        metaStack.Children.Add(MetaRow("Filename", asset.FileName));
        metaStack.Children.Add(MetaRow("Type", $"{asset.Kind.ToTitle()} (.{asset.FileExtension.ToUpperInvariant()})"));
        metaStack.Children.Add(MetaRow("Size", DisplayHelpers.FormatFileSize(asset.FileSize)));
        metaStack.Children.Add(MetaRow("Status", asset.IsMissing ? "Missing — unavailable at original path" : "Available in place"));
        metaStack.Children.Add(MetaRow("Original Path", asset.LastKnownPath));
        if (!asset.IsMissing && File.Exists(asset.LastKnownPath))
        {
            var expBtn = new Button { Content = "Show in Explorer", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 8, 0, 0) };
            expBtn.Click += (_, _) => FileDialogs.RevealInExplorer(asset.LastKnownPath);
            metaStack.Children.Add(expBtn);
        }
        metaCard.Child = metaStack;
        root.Children.Add(metaCard);

        // Connections
        root.Children.Add(UiHelpers.CreateSectionHeader("Project Connections"));
        var conn = controller.Store.GetAssetConnections(asset.Id);
        var connCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(14) };
        var connStack = new StackPanel();

        var scenes = controller.Store.GetScenes(asset.ProjectId);
        AddLinkDropdown(connStack, "Link as Reference to Scene:", scenes.Select(s => (s.Id, $"Scene {s.SceneNumber}: {s.Title}")),
            id => { controller.Store.AttachAssetToScene(id, asset.Id, SceneAssetRole.Reference); controller.NotifyDataChanged(); });
        AddLinkDropdown(connStack, "Link as Generated Output to Scene:", scenes.Select(s => (s.Id, $"Scene {s.SceneNumber}: {s.Title}")),
            id => { controller.Store.AttachAssetToScene(id, asset.Id, SceneAssetRole.Generated); controller.NotifyDataChanged(); });

        if (asset.Kind == AssetKind.Image)
        {
            var chars = controller.Store.GetCharacters(asset.ProjectId);
            AddLinkDropdown(connStack, "Link as Reference Image to Character:", chars.Select(c => (c.Id, c.Name)),
                id => { controller.Store.AttachAssetToCharacter(id, asset.Id); controller.NotifyDataChanged(); });

            var locs = controller.Store.GetLocations(asset.ProjectId);
            AddLinkDropdown(connStack, "Link as Reference Image to Location:", locs.Select(l => (l.Id, l.Name)),
                id => { controller.Store.AttachAssetToLocation(id, asset.Id); controller.NotifyDataChanged(); });
        }

        connStack.Children.Add(new TextBlock
        {
            Text = $"Current links: {conn.ReferenceScenes.Count} ref scene(s), {conn.GeneratedScenes.Count} generated scene(s), {conn.Characters.Count} character(s), {conn.Locations.Count} location(s).",
            FontSize = 12,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            Margin = new Thickness(0, 8, 0, 0)
        });
        connCard.Child = connStack;
        root.Children.Add(connCard);

        scroll.Content = root;
        Children.Add(scroll);
    }

    private static UIElement MetaRow(string label, string value)
    {
        var dp = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
        var l = new TextBlock { Text = label, Width = 130, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), FontWeight = FontWeights.SemiBold };
        DockPanel.SetDock(l, Dock.Left);
        dp.Children.Add(l);
        dp.Children.Add(new TextBlock { Text = value, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextWrapping = TextWrapping.Wrap });
        return dp;
    }

    private static void AddLinkDropdown(StackPanel host, string prompt, IEnumerable<(Guid Id, string Label)> options, Action<Guid> onLink)
    {
        var list = options.ToList();
        if (list.Count == 0) return;
        var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 8) };
        row.Children.Add(new TextBlock { Text = prompt, Width = 230, VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
        var combo = new ComboBox { Width = 220, Margin = new Thickness(0, 0, 8, 0) };
        foreach (var (id, lbl) in list) combo.Items.Add(new ComboBoxItem { Content = lbl, Tag = id });
        combo.SelectedIndex = 0;
        var btn = new Button { Content = "Link", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(10, 3, 10, 3) };
        btn.Click += (_, _) => { if ((combo.SelectedItem as ComboBoxItem)?.Tag is Guid id) onLink(id); };
        row.Children.Add(combo);
        row.Children.Add(btn);
        host.Children.Add(row);
    }
}

public sealed class SettingsView : ScrollViewer
{
    public SettingsView(AppController controller)
    {
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var root = new StackPanel { Margin = new Thickness(32, 28, 32, 32), MaxWidth = 740 };
        root.Children.Add(new TextBlock { Text = "Settings", FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 20) });

        // Appearance
        var themeCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 16) };
        var themeStack = new StackPanel();
        themeStack.Children.Add(new TextBlock { Text = "Appearance", FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 10) });
        var pref = ThemeManager.LoadPreference();
        var themeBox = new ComboBox { Width = 200, HorizontalAlignment = HorizontalAlignment.Left };
        foreach (ThemePreference tp in Enum.GetValues<ThemePreference>()) themeBox.Items.Add(new ComboBoxItem { Content = tp.ToString(), Tag = tp });
        themeBox.SelectedIndex = (int)pref;
        themeBox.SelectionChanged += (_, _) =>
        {
            if ((themeBox.SelectedItem as ComboBoxItem)?.Tag is ThemePreference selected)
            {
                ThemeManager.SaveAndApply(selected);
                controller.NotifyDataChanged();
            }
        };
        themeStack.Children.Add(themeBox);
        themeCard.Child = themeStack;
        root.Children.Add(themeCard);

        // Library
        var libCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 16) };
        var libStack = new StackPanel();
        libStack.Children.Add(new TextBlock { Text = "Local Library", FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 8) });
        libStack.Children.Add(new TextBlock { Text = SqliteLibraryStore.DefaultDatabasePath, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 0, 10) });
        var expBtn = new Button { Content = "Show in Explorer", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 0, 0, 8) };
        expBtn.Click += (_, _) => FileDialogs.RevealInExplorer(SqliteLibraryStore.DefaultDatabasePath);
        libStack.Children.Add(expBtn);
        libStack.Children.Add(new TextBlock { Text = "Project data is stored locally in SQLite. Media files remain in their original folders and are never moved, renamed or copied.", FontSize = 12, TextWrapping = TextWrapping.Wrap, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        libCard.Child = libStack;
        root.Children.Add(libCard);

        // Cache
        var cacheCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 16) };
        var cacheStack = new StackPanel();
        cacheStack.Children.Add(new TextBlock { Text = "Thumbnail Cache", FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 8) });
        var sizeText = new TextBlock { Text = $"Cached thumbnails: {DisplayHelpers.FormatFileSize(ThumbnailCacheService.GetDiskCacheSizeBytes())}", Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 10) };
        var clearBtn = new Button { Content = "Clear Thumbnail Cache", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left };
        clearBtn.Click += (_, _) =>
        {
            ThumbnailCacheService.ClearCache();
            sizeText.Text = "Cached thumbnails: Empty";
        };
        cacheStack.Children.Add(sizeText);
        cacheStack.Children.Add(clearBtn);
        cacheCard.Child = cacheStack;
        root.Children.Add(cacheCard);

        // About
        var aboutCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16) };
        var aboutStack = new StackPanel();
        aboutStack.Children.Add(new TextBlock { Text = "SceneShelf for Windows — 1.0.0", FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
        aboutStack.Children.Add(new TextBlock { Text = "Creative production, organized.", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        aboutCard.Child = aboutStack;
        root.Children.Add(aboutCard);

        Content = root;
    }
}
