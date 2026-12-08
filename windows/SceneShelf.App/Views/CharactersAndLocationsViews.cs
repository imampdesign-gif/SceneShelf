using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.App.Dialogs;
using SceneShelf.App.Helpers;
using SceneShelf.Core.Models;
using SceneShelf.Core.Services;

namespace SceneShelf.App.Views;

public static class CharacterLocationWidgets
{
    public static Border CreateCharacterCard(AppController controller, StoryCharacter c, bool showProject, Window owner)
    {
        var assets = controller.Store.GetAssetsForCharacter(c.Id);
        var scenes = controller.Store.GetScenesForCharacter(c.Id);
        var snippet = !string.IsNullOrEmpty(c.Appearance) ? c.Appearance
            : !string.IsNullOrEmpty(c.Clothing) ? c.Clothing
            : !string.IsNullOrEmpty(c.Notes) ? c.Notes
            : "No appearance notes yet";

        var card = BuildElementCard(
            c.Id, c.Name,
            showProject ? controller.Store.GetProject(c.ProjectId)?.Name : null,
            assets.FirstOrDefault()?.LastKnownPath,
            snippet,
            $"{assets.Count} ref · {scenes.Count} sc",
            onOpen: () => controller.OpenCharacter(c.Id));

        var menu = new ContextMenu();
        var openItem = new MenuItem { Header = "Open Character" };
        openItem.Click += (_, _) => controller.OpenCharacter(c.Id);
        var editItem = new MenuItem { Header = "Edit Character…" };
        editItem.Click += (_, _) =>
        {
            var dlg = new CharacterEditorDialog(controller.Store, c.ProjectId, c) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var delItem = new MenuItem { Header = "Delete Character…" };
        delItem.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Character", $"Delete “{c.Name}”? Linked scenes and original files on disk are preserved."))
            {
                if (controller.SelectedCharacterId == c.Id) controller.SelectedCharacterId = null;
                controller.Store.DeleteCharacter(c.Id);
                controller.NotifyDataChanged();
            }
        };
        menu.Items.Add(openItem);
        menu.Items.Add(editItem);
        menu.Items.Add(new Separator());
        menu.Items.Add(delItem);
        card.ContextMenu = menu;
        return card;
    }

    public static Border CreateLocationCard(AppController controller, StoryLocation l, bool showProject, Window owner)
    {
        var assets = controller.Store.GetAssetsForLocation(l.Id);
        var scenes = controller.Store.GetScenesForLocation(l.Id);
        var snippet = !string.IsNullOrEmpty(l.Summary) ? l.Summary
            : !string.IsNullOrEmpty(l.Environment) ? l.Environment
            : !string.IsNullOrEmpty(l.Lighting) ? l.Lighting
            : "No environment notes yet";

        var card = BuildElementCard(
            l.Id, l.Name,
            showProject ? controller.Store.GetProject(l.ProjectId)?.Name : null,
            assets.FirstOrDefault()?.LastKnownPath,
            snippet,
            $"{assets.Count} ref · {scenes.Count} sc",
            onOpen: () => controller.OpenLocation(l.Id));

        var menu = new ContextMenu();
        var openItem = new MenuItem { Header = "Open Location" };
        openItem.Click += (_, _) => controller.OpenLocation(l.Id);
        var editItem = new MenuItem { Header = "Edit Location…" };
        editItem.Click += (_, _) =>
        {
            var dlg = new LocationEditorDialog(controller.Store, l.ProjectId, l) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var delItem = new MenuItem { Header = "Delete Location…" };
        delItem.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Location", $"Delete “{l.Name}”? Linked scenes keep existing data and original files on disk are untouched."))
            {
                if (controller.SelectedLocationId == l.Id) controller.SelectedLocationId = null;
                controller.Store.DeleteLocation(l.Id);
                controller.NotifyDataChanged();
            }
        };
        menu.Items.Add(openItem);
        menu.Items.Add(editItem);
        menu.Items.Add(new Separator());
        menu.Items.Add(delItem);
        card.ContextMenu = menu;
        return card;
    }

    private static Border BuildElementCard(Guid id, string name, string? projectTag, string? thumbPath, string snippet, string footer, Action onOpen)
    {
        var card = new Border
        {
            Style = UiHelpers.ResourceStyle("CardBorderStyle"),
            Width = 248,
            Margin = new Thickness(0, 0, 14, 14),
            ClipToBounds = true,
            Cursor = System.Windows.Input.Cursors.Hand
        };
        var stack = new StackPanel();
        var coverHost = new Grid();
        coverHost.Children.Add(CardBuilders.CreateCoverBox(id, name, thumbPath, 118));
        if (!string.IsNullOrEmpty(projectTag))
        {
            var badge = UiHelpers.CreateBadge(projectTag, UiHelpers.TintForId(id));
            badge.HorizontalAlignment = HorizontalAlignment.Left;
            badge.VerticalAlignment = VerticalAlignment.Top;
            badge.Margin = new Thickness(8);
            coverHost.Children.Add(badge);
        }
        stack.Children.Add(coverHost);
        stack.Children.Add(new Border { Height = 1, Background = UiHelpers.ResourceBrush("BorderBrushColor") });

        var body = new StackPanel { Margin = new Thickness(12) };
        body.Children.Add(new TextBlock { Text = name, FontSize = 14, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 0, 0, 4) });
        body.Children.Add(new TextBlock { Text = snippet, FontSize = 12, Height = 34, TextWrapping = TextWrapping.Wrap, TextTrimming = TextTrimming.CharacterEllipsis, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 6) });
        body.Children.Add(new TextBlock { Text = footer, FontSize = 11, Foreground = UiHelpers.ResourceBrush("TertiaryTextBrush") });
        stack.Children.Add(body);
        card.Child = stack;
        card.MouseLeftButtonUp += (_, _) => onOpen();
        return card;
    }

    public static Border CreateTextDetailCard(string title, string text, string emptyPlaceholder)
    {
        var card = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(14), Margin = new Thickness(0, 0, 0, 12) };
        var stack = new StackPanel();
        var top = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
        if (!string.IsNullOrEmpty(text))
        {
            var copyBtn = new Button { Content = "Copy", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(8, 3, 8, 3) };
            copyBtn.Click += (_, _) => { FileDialogs.CopyToClipboard(text); copyBtn.Content = "Copied"; };
            DockPanel.SetDock(copyBtn, Dock.Right);
            top.Children.Add(copyBtn);
        }
        top.Children.Add(new TextBlock { Text = title, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        stack.Children.Add(top);
        stack.Children.Add(new TextBlock
        {
            Text = string.IsNullOrEmpty(text) ? emptyPlaceholder : text,
            TextWrapping = TextWrapping.Wrap,
            Foreground = UiHelpers.ResourceBrush(string.IsNullOrEmpty(text) ? "TertiaryTextBrush" : "SecondaryTextBrush")
        });
        card.Child = stack;
        return card;
    }

    public static UIElement BuildLinkedScenesBlock(AppController controller, List<StoryScene> scenes, string emptyText)
    {
        var stack = new StackPanel { Margin = new Thickness(0, 8, 0, 12) };
        stack.Children.Add(UiHelpers.CreateSectionHeader("Linked Scenes", scenes.Count > 0 ? scenes.Count.ToString() : null));
        if (scenes.Count == 0)
        {
            stack.Children.Add(UiHelpers.CreateEmptyPanel("No Linked Scenes", emptyText));
            return stack;
        }
        var card = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle") };
        var list = new StackPanel();
        foreach (var s in scenes)
        {
            var btn = new Button
            {
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Background = Brushes.Transparent,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(12, 9, 12, 9),
                Cursor = System.Windows.Input.Cursors.Hand
            };
            var dp = new DockPanel();
            var badge = UiHelpers.CreateBadge(s.Status.ToTitle(), UiHelpers.SceneStatusColor(s.Status));
            DockPanel.SetDock(badge, Dock.Right);
            dp.Children.Add(badge);
            dp.Children.Add(new TextBlock { Text = $"Scene {s.SceneNumber}: {s.Title}", FontWeight = FontWeights.Medium, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
            btn.Content = dp;
            btn.Click += (_, _) => controller.OpenScene(s.Id);
            list.Children.Add(btn);
        }
        card.Child = list;
        stack.Children.Add(card);
        return stack;
    }
}

public sealed class CharactersView : DockPanel
{
    private readonly AppController _controller;
    private readonly Window _owner;
    private string _search = "";
    private Guid? _projectFilterId;
    private LibrarySortOrder _sortOrder = LibrarySortOrder.Name;
    private readonly WrapPanel _grid = new();

    public CharactersView(AppController controller, Window owner)
    {
        _controller = controller;
        _owner = owner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        if (controller.SelectedCharacterId is { } cid && controller.Store.GetCharacter(cid) is { } selected)
        {
            Children.Add(new CharacterDetailView(controller, selected, owner));
            return;
        }

        var projects = controller.Store.GetProjects();
        var bar = new DockPanel { Margin = new Thickness(28, 22, 28, 12) };
        var newBtn = new Button { Content = "+ New Character", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsEnabled = projects.Count > 0 };
        newBtn.Click += (_, _) =>
        {
            var dlg = new CharacterEditorDialog(controller.Store, _projectFilterId) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        DockPanel.SetDock(newBtn, Dock.Right);
        bar.Children.Add(newBtn);

        var filters = new StackPanel { Orientation = Orientation.Horizontal };
        var searchBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Width = 220, Margin = new Thickness(0, 0, 8, 0) };
        searchBox.TextChanged += (_, _) => { _search = searchBox.Text; Refresh(); };
        var projBox = new ComboBox { Width = 170, Margin = new Thickness(0, 0, 8, 0) };
        projBox.Items.Add(new ComboBoxItem { Content = "All Projects", Tag = null });
        foreach (var p in projects) projBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        projBox.SelectedIndex = 0;
        projBox.SelectionChanged += (_, _) => { _projectFilterId = (projBox.SelectedItem as ComboBoxItem)?.Tag as Guid?; Refresh(); };
        var sortBox = new ComboBox { Width = 140, Margin = new Thickness(0, 0, 12, 0) };
        sortBox.Items.Add(new ComboBoxItem { Content = "Name", Tag = LibrarySortOrder.Name });
        sortBox.Items.Add(new ComboBoxItem { Content = "Last Modified", Tag = LibrarySortOrder.LastModified });
        sortBox.Items.Add(new ComboBoxItem { Content = "Date Created", Tag = LibrarySortOrder.Created });
        sortBox.SelectedIndex = 0;
        sortBox.SelectionChanged += (_, _) => { _sortOrder = (sortBox.SelectedItem as ComboBoxItem)?.Tag as LibrarySortOrder? ?? LibrarySortOrder.Name; Refresh(); };
        filters.Children.Add(searchBox);
        filters.Children.Add(projBox);
        filters.Children.Add(sortBox);
        DockPanel.SetDock(filters, Dock.Right);
        bar.Children.Add(filters);

        bar.Children.Add(new TextBlock { Text = "Characters", FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        Children.Add(new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(28, 6, 28, 28), Content = _grid });
        Refresh();
    }

    private void Refresh()
    {
        _grid.Children.Clear();
        var projects = _controller.Store.GetProjects();
        if (projects.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("Create a Project First", "Characters belong to a project so appearances and reference images stay organized together.", "+ New Project", () =>
            {
                var dlg = new ProjectEditorDialog(_controller.Store) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }
        var all = _controller.Store.GetCharacters();
        if (all.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("No Characters Yet", "Define each character once and reuse them consistently across scenes.", "+ New Character", () =>
            {
                var dlg = new CharacterEditorDialog(_controller.Store, _projectFilterId) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }
        var visible = LibraryFilters.FilterCharacters(all, _search, _projectFilterId, _sortOrder);
        if (visible.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("No Matching Characters", "Try a different search term or project filter."));
            return;
        }
        foreach (var c in visible) _grid.Children.Add(CharacterLocationWidgets.CreateCharacterCard(_controller, c, showProject: true, _owner));
    }
}

public sealed class CharacterDetailView : DockPanel
{
    public CharacterDetailView(AppController controller, StoryCharacter c, Window owner)
    {
        Background = UiHelpers.ResourceBrush("WindowBgBrush");
        var bar = new DockPanel { Margin = new Thickness(24, 16, 24, 12) };
        var actions = new StackPanel { Orientation = Orientation.Horizontal };
        var editBtn = new Button { Content = "Edit…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        editBtn.Click += (_, _) =>
        {
            var dlg = new CharacterEditorDialog(controller.Store, c.ProjectId, c) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var delBtn = new Button { Content = "Delete…", Style = UiHelpers.ResourceStyle("DangerButtonStyle") };
        delBtn.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Character", $"Delete “{c.Name}”? Linked scenes and original files on disk remain intact."))
            {
                controller.SelectedCharacterId = null;
                controller.Store.DeleteCharacter(c.Id);
                controller.NotifyDataChanged();
            }
        };
        actions.Children.Add(editBtn);
        actions.Children.Add(delBtn);
        DockPanel.SetDock(actions, Dock.Right);
        bar.Children.Add(actions);

        var backBtn = new Button { Content = "← Characters", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 12, 0) };
        backBtn.Click += (_, _) => { controller.SelectedCharacterId = null; controller.NotifyDataChanged(); };
        DockPanel.SetDock(backBtn, Dock.Left);
        bar.Children.Add(backBtn);
        bar.Children.Add(new TextBlock { Text = c.Name, FontSize = 20, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var root = new StackPanel { Margin = new Thickness(24, 6, 24, 28), MaxWidth = 980 };
        var assets = controller.Store.GetAssetsForCharacter(c.Id);
        var scenes = controller.Store.GetScenesForCharacter(c.Id);

        var hero = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 18) };
        var hd = new DockPanel();
        var thumb = CardBuilders.CreateCoverBox(c.Id, c.Name, assets.FirstOrDefault()?.LastKnownPath, 130);
        thumb.Width = 130;
        thumb.CornerRadius = new CornerRadius(8);
        thumb.Margin = new Thickness(0, 0, 16, 0);
        DockPanel.SetDock(thumb, Dock.Left);
        hd.Children.Add(thumb);

        var info = new StackPanel();
        if (controller.Store.GetProject(c.ProjectId) is { } proj)
        {
            var projBtn = new Button { Content = $"Project: {proj.Name}", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Padding = new Thickness(8, 3, 8, 3), Margin = new Thickness(0, 0, 0, 6) };
            projBtn.Click += (_, _) => controller.OpenProject(proj.Id);
            info.Children.Add(projBtn);
        }
        info.Children.Add(new TextBlock { Text = c.Name, FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) });
        info.Children.Add(new TextBlock { Text = $"Created {c.CreatedAt.LocalDateTime:d} · Consistent across {scenes.Count} scene(s) · {assets.Count} reference image(s)", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        hd.Children.Add(info);
        hero.Child = hd;
        root.Children.Add(hero);

        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Physical Appearance", c.Appearance, "No physical appearance description added yet."));
        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Clothing Description", c.Clothing, "No clothing description added yet."));
        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Personality & Additional Notes", c.Notes, "No personality or additional notes added yet."));

        var addRefBtn = new Button { Content = "+ Add Reference Images…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        addRefBtn.Click += (_, _) =>
        {
            var paths = FileDialogs.PickImages();
            if (paths.Length > 0)
            {
                var imported = controller.Store.ImportMediaReferences(c.ProjectId, paths, AssetKind.Image);
                foreach (var a in imported) controller.Store.AttachAssetToCharacter(c.Id, a.Id);
                controller.NotifyDataChanged();
            }
        };
        root.Children.Add(UiHelpers.CreateSectionHeader("Reference Images", assets.Count > 0 ? assets.Count.ToString() : null, addRefBtn));
        if (assets.Count == 0)
        {
            root.Children.Add(UiHelpers.CreateEmptyPanel("No Reference Images", "Attach multiple reference stills while keeping original files in place."));
        }
        else
        {
            var wrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 12) };
            foreach (var a in assets)
            {
                wrap.Children.Add(AssetWidgets.CreateLinkedAssetTile(controller, a, onUnlink: () =>
                {
                    controller.Store.DetachAssetFromCharacter(c.Id, a.Id);
                    controller.NotifyDataChanged();
                }, owner));
            }
            root.Children.Add(wrap);
        }

        root.Children.Add(CharacterLocationWidgets.BuildLinkedScenesBlock(controller, scenes, "Not assigned to any scenes yet."));
        scroll.Content = root;
        Children.Add(scroll);
    }
}

public sealed class LocationsView : DockPanel
{
    private readonly AppController _controller;
    private readonly Window _owner;
    private string _search = "";
    private Guid? _projectFilterId;
    private LibrarySortOrder _sortOrder = LibrarySortOrder.Name;
    private readonly WrapPanel _grid = new();

    public LocationsView(AppController controller, Window owner)
    {
        _controller = controller;
        _owner = owner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        if (controller.SelectedLocationId is { } lid && controller.Store.GetLocation(lid) is { } selected)
        {
            Children.Add(new LocationDetailView(controller, selected, owner));
            return;
        }

        var projects = controller.Store.GetProjects();
        var bar = new DockPanel { Margin = new Thickness(28, 22, 28, 12) };
        var newBtn = new Button { Content = "+ New Location", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsEnabled = projects.Count > 0 };
        newBtn.Click += (_, _) =>
        {
            var dlg = new LocationEditorDialog(controller.Store, _projectFilterId) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        DockPanel.SetDock(newBtn, Dock.Right);
        bar.Children.Add(newBtn);

        var filters = new StackPanel { Orientation = Orientation.Horizontal };
        var searchBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Width = 220, Margin = new Thickness(0, 0, 8, 0) };
        searchBox.TextChanged += (_, _) => { _search = searchBox.Text; Refresh(); };
        var projBox = new ComboBox { Width = 170, Margin = new Thickness(0, 0, 8, 0) };
        projBox.Items.Add(new ComboBoxItem { Content = "All Projects", Tag = null });
        foreach (var p in projects) projBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        projBox.SelectedIndex = 0;
        projBox.SelectionChanged += (_, _) => { _projectFilterId = (projBox.SelectedItem as ComboBoxItem)?.Tag as Guid?; Refresh(); };
        var sortBox = new ComboBox { Width = 140, Margin = new Thickness(0, 0, 12, 0) };
        sortBox.Items.Add(new ComboBoxItem { Content = "Name", Tag = LibrarySortOrder.Name });
        sortBox.Items.Add(new ComboBoxItem { Content = "Last Modified", Tag = LibrarySortOrder.LastModified });
        sortBox.Items.Add(new ComboBoxItem { Content = "Date Created", Tag = LibrarySortOrder.Created });
        sortBox.SelectedIndex = 0;
        sortBox.SelectionChanged += (_, _) => { _sortOrder = (sortBox.SelectedItem as ComboBoxItem)?.Tag as LibrarySortOrder? ?? LibrarySortOrder.Name; Refresh(); };
        filters.Children.Add(searchBox);
        filters.Children.Add(projBox);
        filters.Children.Add(sortBox);
        DockPanel.SetDock(filters, Dock.Right);
        bar.Children.Add(filters);

        bar.Children.Add(new TextBlock { Text = "Locations", FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        Children.Add(new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(28, 6, 28, 28), Content = _grid });
        Refresh();
    }

    private void Refresh()
    {
        _grid.Children.Clear();
        var projects = _controller.Store.GetProjects();
        if (projects.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("Create a Project First", "Locations belong to a project and can be reused across multiple scenes.", "+ New Project", () =>
            {
                var dlg = new ProjectEditorDialog(_controller.Store) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }
        var all = _controller.Store.GetLocations();
        if (all.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("No Locations Yet", "Create reusable settings with environment details, lighting notes and reference images.", "+ New Location", () =>
            {
                var dlg = new LocationEditorDialog(_controller.Store, _projectFilterId) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }
        var visible = LibraryFilters.FilterLocations(all, _search, _projectFilterId, _sortOrder);
        if (visible.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("No Matching Locations", "Try a different search term or project filter."));
            return;
        }
        foreach (var l in visible) _grid.Children.Add(CharacterLocationWidgets.CreateLocationCard(_controller, l, showProject: true, _owner));
    }
}

public sealed class LocationDetailView : DockPanel
{
    public LocationDetailView(AppController controller, StoryLocation l, Window owner)
    {
        Background = UiHelpers.ResourceBrush("WindowBgBrush");
        var bar = new DockPanel { Margin = new Thickness(24, 16, 24, 12) };
        var actions = new StackPanel { Orientation = Orientation.Horizontal };
        var editBtn = new Button { Content = "Edit…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        editBtn.Click += (_, _) =>
        {
            var dlg = new LocationEditorDialog(controller.Store, l.ProjectId, l) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var delBtn = new Button { Content = "Delete…", Style = UiHelpers.ResourceStyle("DangerButtonStyle") };
        delBtn.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Location", $"Delete “{l.Name}”? Linked scenes and original files on disk remain intact."))
            {
                controller.SelectedLocationId = null;
                controller.Store.DeleteLocation(l.Id);
                controller.NotifyDataChanged();
            }
        };
        actions.Children.Add(editBtn);
        actions.Children.Add(delBtn);
        DockPanel.SetDock(actions, Dock.Right);
        bar.Children.Add(actions);

        var backBtn = new Button { Content = "← Locations", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 12, 0) };
        backBtn.Click += (_, _) => { controller.SelectedLocationId = null; controller.NotifyDataChanged(); };
        DockPanel.SetDock(backBtn, Dock.Left);
        bar.Children.Add(backBtn);
        bar.Children.Add(new TextBlock { Text = l.Name, FontSize = 20, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var root = new StackPanel { Margin = new Thickness(24, 6, 24, 28), MaxWidth = 980 };
        var assets = controller.Store.GetAssetsForLocation(l.Id);
        var scenes = controller.Store.GetScenesForLocation(l.Id);

        var hero = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 18) };
        var hd = new DockPanel();
        var thumb = CardBuilders.CreateCoverBox(l.Id, l.Name, assets.FirstOrDefault()?.LastKnownPath, 124);
        thumb.Width = 200;
        thumb.CornerRadius = new CornerRadius(8);
        thumb.Margin = new Thickness(0, 0, 16, 0);
        DockPanel.SetDock(thumb, Dock.Left);
        hd.Children.Add(thumb);

        var info = new StackPanel();
        if (controller.Store.GetProject(l.ProjectId) is { } proj)
        {
            var projBtn = new Button { Content = $"Project: {proj.Name}", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Left, Padding = new Thickness(8, 3, 8, 3), Margin = new Thickness(0, 0, 0, 6) };
            projBtn.Click += (_, _) => controller.OpenProject(proj.Id);
            info.Children.Add(projBtn);
        }
        info.Children.Add(new TextBlock { Text = l.Name, FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) });
        info.Children.Add(new TextBlock { Text = $"Created {l.CreatedAt.LocalDateTime:d} · Used in {scenes.Count} scene(s) · {assets.Count} reference image(s)", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        hd.Children.Add(info);
        hero.Child = hd;
        root.Children.Add(hero);

        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Description", l.Summary, "No location description added yet."));
        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Environment Details", l.Environment, "No environment details added yet."));
        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Lighting & Atmosphere", l.Lighting, "No lighting or atmosphere notes added yet."));

        var addRefBtn = new Button { Content = "+ Add Reference Images…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        addRefBtn.Click += (_, _) =>
        {
            var paths = FileDialogs.PickImages();
            if (paths.Length > 0)
            {
                var imported = controller.Store.ImportMediaReferences(l.ProjectId, paths, AssetKind.Image);
                foreach (var a in imported) controller.Store.AttachAssetToLocation(l.Id, a.Id);
                controller.NotifyDataChanged();
            }
        };
        root.Children.Add(UiHelpers.CreateSectionHeader("Reference Images", assets.Count > 0 ? assets.Count.ToString() : null, addRefBtn));
        if (assets.Count == 0)
        {
            root.Children.Add(UiHelpers.CreateEmptyPanel("No Reference Images", "Attach reference stills for this setting without moving original files."));
        }
        else
        {
            var wrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 12) };
            foreach (var a in assets)
            {
                wrap.Children.Add(AssetWidgets.CreateLinkedAssetTile(controller, a, onUnlink: () =>
                {
                    controller.Store.DetachAssetFromLocation(l.Id, a.Id);
                    controller.NotifyDataChanged();
                }, owner));
            }
            root.Children.Add(wrap);
        }

        root.Children.Add(CharacterLocationWidgets.BuildLinkedScenesBlock(controller, scenes, "Not assigned to any scenes yet."));
        scroll.Content = root;
        Children.Add(scroll);
    }
}
