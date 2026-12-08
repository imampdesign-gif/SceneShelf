using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.App.Dialogs;
using SceneShelf.App.Helpers;
using SceneShelf.Core.Models;
using SceneShelf.Core.Services;

namespace SceneShelf.App.Views;

public enum SceneViewMode
{
    Storyboard,
    List
}

public static class SceneWidgets
{
    public static UIElement BuildSceneCollection(
        AppController controller,
        List<StoryScene> scenes,
        SceneViewMode mode,
        bool canReorder,
        Window owner)
    {
        if (mode == SceneViewMode.Storyboard)
        {
            var wrap = new WrapPanel();
            for (int i = 0; i < scenes.Count; i++)
            {
                wrap.Children.Add(CreateStoryboardCard(controller, scenes[i], canReorder, i == 0, i == scenes.Count - 1, owner));
            }
            return wrap;
        }

        var list = new StackPanel();
        for (int i = 0; i < scenes.Count; i++)
        {
            list.Children.Add(CreateListRow(controller, scenes[i], canReorder, i == 0, i == scenes.Count - 1, owner));
        }
        return list;
    }

    private static string? BestThumbnailPath(AppController controller, StoryScene scene)
    {
        var gen = controller.Store.GetAssetsForScene(scene.Id, SceneAssetRole.Generated).FirstOrDefault(a => a.Kind == AssetKind.Image && !a.IsMissing);
        if (gen != null) return gen.LastKnownPath;
        var rf = controller.Store.GetAssetsForScene(scene.Id, SceneAssetRole.Reference).FirstOrDefault(a => a.Kind == AssetKind.Image && !a.IsMissing);
        if (rf != null) return rf.LastKnownPath;
        if (scene.LocationId is { } lid)
        {
            var locImg = controller.Store.GetAssetsForLocation(lid).FirstOrDefault(a => a.Kind == AssetKind.Image && !a.IsMissing);
            if (locImg != null) return locImg.LastKnownPath;
        }
        return null;
    }

    private static Border CreateStoryboardCard(AppController controller, StoryScene scene, bool canReorder, bool isFirst, bool isLast, Window owner)
    {
        var card = new Border
        {
            Style = UiHelpers.ResourceStyle("CardBorderStyle"),
            Width = 264,
            Margin = new Thickness(0, 0, 14, 14),
            ClipToBounds = true,
            Cursor = System.Windows.Input.Cursors.Hand
        };
        var root = new StackPanel();
        var top = new Grid();
        top.Children.Add(CardBuilders.CreateCoverBox(scene.Id, $"#{scene.SceneNumber}", BestThumbnailPath(controller, scene), 124));

        var numBadge = UiHelpers.CreateBadge($"Scene {scene.SceneNumber}", UiHelpers.TintForId(scene.Id));
        numBadge.HorizontalAlignment = HorizontalAlignment.Left;
        numBadge.VerticalAlignment = VerticalAlignment.Top;
        numBadge.Margin = new Thickness(8);
        top.Children.Add(numBadge);

        var stBadge = UiHelpers.CreateBadge(scene.Status.ToTitle(), UiHelpers.SceneStatusColor(scene.Status));
        stBadge.HorizontalAlignment = HorizontalAlignment.Right;
        stBadge.VerticalAlignment = VerticalAlignment.Top;
        stBadge.Margin = new Thickness(8);
        top.Children.Add(stBadge);

        if (scene.DurationSeconds > 0)
        {
            var durBadge = UiHelpers.CreateBadge(DisplayHelpers.FormatDuration(scene.DurationSeconds), Colors.SlateGray);
            durBadge.HorizontalAlignment = HorizontalAlignment.Right;
            durBadge.VerticalAlignment = VerticalAlignment.Bottom;
            durBadge.Margin = new Thickness(8);
            top.Children.Add(durBadge);
        }

        root.Children.Add(top);
        root.Children.Add(new Border { Height = 1, Background = UiHelpers.ResourceBrush("BorderBrushColor") });

        var chars = controller.Store.GetCharactersForScene(scene.Id);
        var loc = scene.LocationId is { } lid ? controller.Store.GetLocation(lid) : null;
        var prompts = controller.Store.GetPrompts(scene.ProjectId, scene.Id).Count(p => !string.IsNullOrEmpty(p.Text));
        var assetCount = controller.Store.GetAssetsForScene(scene.Id, SceneAssetRole.Reference).Count
            + controller.Store.GetAssetsForScene(scene.Id, SceneAssetRole.Generated).Count;

        var body = new StackPanel { Margin = new Thickness(12) };
        body.Children.Add(new TextBlock { Text = scene.Title, FontSize = 14, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 0, 0, 4) });
        var desc = !string.IsNullOrEmpty(scene.Summary) ? scene.Summary : !string.IsNullOrEmpty(scene.Action) ? scene.Action : "No scene description yet";
        body.Children.Add(new TextBlock { Text = desc, FontSize = 12, Height = 34, TextWrapping = TextWrapping.Wrap, TextTrimming = TextTrimming.CharacterEllipsis, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 6) });
        body.Children.Add(new TextBlock
        {
            Text = $"{(loc != null ? loc.Name + " · " : "")}{chars.Count} ch · {prompts} pr · {assetCount} as",
            FontSize = 11,
            Foreground = UiHelpers.ResourceBrush("TertiaryTextBrush"),
            TextTrimming = TextTrimming.CharacterEllipsis
        });
        root.Children.Add(body);
        card.Child = root;
        card.MouseLeftButtonUp += (_, _) => controller.OpenScene(scene.Id);
        card.ContextMenu = BuildContextMenu(controller, scene, canReorder, isFirst, isLast, owner);
        return card;
    }

    private static Border CreateListRow(AppController controller, StoryScene scene, bool canReorder, bool isFirst, bool isLast, Window owner)
    {
        var row = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(12, 9, 12, 9), Margin = new Thickness(0, 0, 0, 8), Cursor = System.Windows.Input.Cursors.Hand };
        var dp = new DockPanel();

        if (canReorder)
        {
            var arrows = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 10, 0) };
            var up = new Button { Content = "↑", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(7, 2, 7, 2), IsEnabled = !isFirst, Margin = new Thickness(0, 0, 4, 0) };
            up.Click += (_, e) => { e.Handled = true; controller.Store.MoveScene(scene.Id, -1); controller.NotifyDataChanged(); };
            var down = new Button { Content = "↓", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(7, 2, 7, 2), IsEnabled = !isLast };
            down.Click += (_, e) => { e.Handled = true; controller.Store.MoveScene(scene.Id, 1); controller.NotifyDataChanged(); };
            arrows.Children.Add(up);
            arrows.Children.Add(down);
            DockPanel.SetDock(arrows, Dock.Left);
            dp.Children.Add(arrows);
        }

        var right = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        if (scene.DurationSeconds > 0)
        {
            right.Children.Add(new TextBlock { Text = DisplayHelpers.FormatDuration(scene.DurationSeconds), FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 12, 0) });
        }
        right.Children.Add(UiHelpers.CreateBadge(scene.Status.ToTitle(), UiHelpers.SceneStatusColor(scene.Status)));
        DockPanel.SetDock(right, Dock.Right);
        dp.Children.Add(right);

        var num = new TextBlock { Text = $"#{scene.SceneNumber}", FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Width = 36, VerticalAlignment = VerticalAlignment.Center };
        DockPanel.SetDock(num, Dock.Left);
        dp.Children.Add(num);

        var thumb = CardBuilders.CreateCoverBox(scene.Id, $"#{scene.SceneNumber}", BestThumbnailPath(controller, scene), 42);
        thumb.Width = 74;
        thumb.CornerRadius = new CornerRadius(5);
        thumb.Margin = new Thickness(0, 0, 12, 0);
        DockPanel.SetDock(thumb, Dock.Left);
        dp.Children.Add(thumb);

        var info = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        info.Children.Add(new TextBlock { Text = scene.Title, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
        var sub = !string.IsNullOrEmpty(scene.Summary) ? scene.Summary : "No description";
        info.Children.Add(new TextBlock { Text = sub, FontSize = 11, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis });
        dp.Children.Add(info);

        row.Child = dp;
        row.MouseLeftButtonUp += (_, _) => controller.OpenScene(scene.Id);
        row.ContextMenu = BuildContextMenu(controller, scene, canReorder, isFirst, isLast, owner);
        return row;
    }

    private static ContextMenu BuildContextMenu(AppController controller, StoryScene scene, bool canReorder, bool isFirst, bool isLast, Window owner)
    {
        var menu = new ContextMenu();
        var openItem = new MenuItem { Header = "Open Scene" };
        openItem.Click += (_, _) => controller.OpenScene(scene.Id);
        var editItem = new MenuItem { Header = "Edit Scene…" };
        editItem.Click += (_, _) =>
        {
            var dlg = new SceneEditorDialog(controller.Store, scene.ProjectId, scene) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var dupItem = new MenuItem { Header = "Duplicate Scene" };
        dupItem.Click += (_, _) => { controller.Store.DuplicateScene(scene.Id); controller.NotifyDataChanged(); };
        menu.Items.Add(openItem);
        menu.Items.Add(editItem);
        menu.Items.Add(dupItem);

        if (canReorder)
        {
            menu.Items.Add(new Separator());
            var up = new MenuItem { Header = "Move Earlier", IsEnabled = !isFirst };
            up.Click += (_, _) => { controller.Store.MoveScene(scene.Id, -1); controller.NotifyDataChanged(); };
            var down = new MenuItem { Header = "Move Later", IsEnabled = !isLast };
            down.Click += (_, _) => { controller.Store.MoveScene(scene.Id, 1); controller.NotifyDataChanged(); };
            menu.Items.Add(up);
            menu.Items.Add(down);
        }

        menu.Items.Add(new Separator());
        var del = new MenuItem { Header = "Delete Scene…" };
        del.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Scene", $"Delete Scene {scene.SceneNumber} (“{scene.Title}”)? Remaining scenes will be renumbered. Prompts, characters, locations and original files remain intact."))
            {
                if (controller.SelectedSceneId == scene.Id) controller.SelectedSceneId = null;
                controller.Store.DeleteScene(scene.Id);
                controller.NotifyDataChanged();
            }
        };
        menu.Items.Add(del);
        return menu;
    }
}

public sealed class ScenesView : DockPanel
{
    private readonly AppController _controller;
    private readonly Window _owner;
    private string _search = "";
    private Guid? _projectFilterId;
    private SceneStatus? _statusFilter;
    private SceneViewMode _viewMode = SceneViewMode.Storyboard;
    private readonly StackPanel _host = new();

    public ScenesView(AppController controller, Window owner)
    {
        _controller = controller;
        _owner = owner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        if (controller.SelectedSceneId is { } sid && controller.Store.GetScene(sid) is { } selected)
        {
            Children.Add(new SceneDetailView(controller, selected, owner));
            return;
        }

        var projects = controller.Store.GetProjects();
        var bar = new DockPanel { Margin = new Thickness(28, 22, 28, 12) };
        var newBtn = new Button { Content = "+ New Scene", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsEnabled = projects.Count > 0 };
        newBtn.Click += (_, _) =>
        {
            var dlg = new SceneEditorDialog(controller.Store, _projectFilterId) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        DockPanel.SetDock(newBtn, Dock.Right);
        bar.Children.Add(newBtn);

        var controls = new StackPanel { Orientation = Orientation.Horizontal };
        var modeBtn = new Button { Content = "List View", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        modeBtn.Click += (_, _) =>
        {
            _viewMode = _viewMode == SceneViewMode.Storyboard ? SceneViewMode.List : SceneViewMode.Storyboard;
            modeBtn.Content = _viewMode == SceneViewMode.Storyboard ? "List View" : "Storyboard";
            Refresh();
        };
        var searchBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Width = 200, Margin = new Thickness(0, 0, 8, 0) };
        searchBox.TextChanged += (_, _) => { _search = searchBox.Text; Refresh(); };
        var projBox = new ComboBox { Width = 160, Margin = new Thickness(0, 0, 8, 0) };
        projBox.Items.Add(new ComboBoxItem { Content = "All Projects", Tag = null });
        foreach (var p in projects) projBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        projBox.SelectedIndex = 0;
        projBox.SelectionChanged += (_, _) => { _projectFilterId = (projBox.SelectedItem as ComboBoxItem)?.Tag as Guid?; Refresh(); };
        var stBox = new ComboBox { Width = 125, Margin = new Thickness(0, 0, 12, 0) };
        stBox.Items.Add(new ComboBoxItem { Content = "All Statuses", Tag = null });
        foreach (SceneStatus s in Enum.GetValues<SceneStatus>()) stBox.Items.Add(new ComboBoxItem { Content = s.ToTitle(), Tag = s });
        stBox.SelectedIndex = 0;
        stBox.SelectionChanged += (_, _) => { _statusFilter = (stBox.SelectedItem as ComboBoxItem)?.Tag as SceneStatus?; Refresh(); };

        controls.Children.Add(modeBtn);
        controls.Children.Add(searchBox);
        controls.Children.Add(projBox);
        controls.Children.Add(stBox);
        DockPanel.SetDock(controls, Dock.Right);
        bar.Children.Add(controls);

        bar.Children.Add(new TextBlock { Text = "Scenes", FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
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
            _host.Children.Add(UiHelpers.CreateEmptyPanel("Create a Project First", "Scenes belong to a project and organize your storyboard, cast, locations and prompts.", "+ New Project", () =>
            {
                var dlg = new ProjectEditorDialog(_controller.Store) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }

        var allScenes = _controller.Store.GetScenes();
        if (allScenes.Count == 0)
        {
            _host.Children.Add(UiHelpers.CreateEmptyPanel("No Scenes Yet", "Create your first scene to build an ordered storyboard.", "+ New Scene", () =>
            {
                var dlg = new SceneEditorDialog(_controller.Store, _projectFilterId) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }

        bool isFiltering = !string.IsNullOrWhiteSpace(_search) || _statusFilter != null;
        var projectsToShow = _projectFilterId.HasValue
            ? projects.Where(p => p.Id == _projectFilterId.Value).ToList()
            : projects.OrderBy(p => p.Name, StringComparer.OrdinalIgnoreCase).ToList();

        int renderedCount = 0;
        foreach (var p in projectsToShow)
        {
            var scenes = _controller.Store.GetScenes(p.Id).Where(s =>
            {
                if (_statusFilter != null && s.Status != _statusFilter) return false;
                if (string.IsNullOrWhiteSpace(_search)) return true;
                var q = _search.Trim();
                return s.Title.Contains(q, StringComparison.OrdinalIgnoreCase)
                    || s.Summary.Contains(q, StringComparison.OrdinalIgnoreCase)
                    || s.Action.Contains(q, StringComparison.OrdinalIgnoreCase);
            }).ToList();

            if (scenes.Count == 0) continue;
            renderedCount += scenes.Count;

            if (!_projectFilterId.HasValue)
            {
                _host.Children.Add(UiHelpers.CreateSectionHeader(p.Name, $"{scenes.Count} scene(s)"));
            }
            var collection = SceneWidgets.BuildSceneCollection(_controller, scenes, _viewMode, canReorder: !isFiltering, _owner);
            if (collection is FrameworkElement fe) fe.Margin = new Thickness(0, 0, 0, 22);
            _host.Children.Add(collection);
        }

        if (renderedCount == 0)
        {
            _host.Children.Add(UiHelpers.CreateEmptyPanel("No Matching Scenes", "Try clearing your search or status filter."));
        }
    }
}

public sealed class SceneDetailView : DockPanel
{
    public SceneDetailView(AppController controller, StoryScene scene, Window owner)
    {
        Background = UiHelpers.ResourceBrush("WindowBgBrush");
        var ordered = controller.Store.GetScenes(scene.ProjectId);
        int idx = ordered.FindIndex(s => s.Id == scene.Id);

        var bar = new DockPanel { Margin = new Thickness(24, 16, 24, 12) };
        var actions = new StackPanel { Orientation = Orientation.Horizontal };
        var upBtn = new Button { Content = "↑ Move Earlier", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsEnabled = idx > 0, Margin = new Thickness(0, 0, 6, 0) };
        upBtn.Click += (_, _) => { controller.Store.MoveScene(scene.Id, -1); controller.NotifyDataChanged(); };
        var downBtn = new Button { Content = "↓ Move Later", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), IsEnabled = idx >= 0 && idx < ordered.Count - 1, Margin = new Thickness(0, 0, 6, 0) };
        downBtn.Click += (_, _) => { controller.Store.MoveScene(scene.Id, 1); controller.NotifyDataChanged(); };
        var dupBtn = new Button { Content = "Duplicate", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 6, 0) };
        dupBtn.Click += (_, _) => { var copy = controller.Store.DuplicateScene(scene.Id); controller.OpenScene(copy.Id); };
        var editBtn = new Button { Content = "Edit…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 6, 0) };
        editBtn.Click += (_, _) =>
        {
            var dlg = new SceneEditorDialog(controller.Store, scene.ProjectId, scene) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var delBtn = new Button { Content = "Delete…", Style = UiHelpers.ResourceStyle("DangerButtonStyle") };
        delBtn.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Scene", $"Delete Scene {scene.SceneNumber} (“{scene.Title}”)?"))
            {
                controller.SelectedSceneId = null;
                controller.Store.DeleteScene(scene.Id);
                controller.NotifyDataChanged();
            }
        };
        actions.Children.Add(upBtn);
        actions.Children.Add(downBtn);
        actions.Children.Add(dupBtn);
        actions.Children.Add(editBtn);
        actions.Children.Add(delBtn);
        DockPanel.SetDock(actions, Dock.Right);
        bar.Children.Add(actions);

        var backBtn = new Button { Content = "← Scenes", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 12, 0) };
        backBtn.Click += (_, _) => { controller.SelectedSceneId = null; controller.NotifyDataChanged(); };
        DockPanel.SetDock(backBtn, Dock.Left);
        bar.Children.Add(backBtn);
        bar.Children.Add(new TextBlock { Text = $"Scene {scene.SceneNumber}: {scene.Title}", FontSize = 20, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var root = new StackPanel { Margin = new Thickness(24, 6, 24, 28), MaxWidth = 1040 };

        // Header card
        var hero = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 18) };
        var info = new StackPanel();
        var badges = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 8) };
        badges.Children.Add(UiHelpers.CreateBadge($"Scene {scene.SceneNumber}", UiHelpers.TintForId(scene.Id)));
        var spacer = new FrameworkElement { Width = 8 };
        badges.Children.Add(spacer);
        badges.Children.Add(UiHelpers.CreateBadge(scene.Status.ToTitle(), UiHelpers.SceneStatusColor(scene.Status)));
        if (scene.DurationSeconds > 0)
        {
            badges.Children.Add(new TextBlock { Text = $"   Duration: {DisplayHelpers.FormatDuration(scene.DurationSeconds)}", VerticalAlignment = VerticalAlignment.Center, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        }
        info.Children.Add(badges);
        info.Children.Add(new TextBlock { Text = scene.Title, FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
        hero.Child = info;
        root.Children.Add(hero);

        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Scene Description", scene.Summary, "No scene description added yet."));
        root.Children.Add(CharacterLocationWidgets.CreateTextDetailCard("Action / Movement", scene.Action, "No action or camera movement notes added yet."));

        // Cast & Location
        root.Children.Add(UiHelpers.CreateSectionHeader("Cast & Location"));
        if (scene.LocationId is { } lid && controller.Store.GetLocation(lid) is { } loc)
        {
            var locCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(12), Margin = new Thickness(0, 0, 0, 10) };
            var ld = new DockPanel();
            var openLoc = new Button { Content = "Open Location", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
            openLoc.Click += (_, _) => controller.OpenLocation(loc.Id);
            DockPanel.SetDock(openLoc, Dock.Right);
            ld.Children.Add(openLoc);
            var ls = new StackPanel();
            ls.Children.Add(new TextBlock { Text = $"Location: {loc.Name}", FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
            if (!string.IsNullOrEmpty(loc.Lighting) || !string.IsNullOrEmpty(loc.Environment))
                ls.Children.Add(new TextBlock { Text = string.Join(" · ", new[] { loc.Environment, loc.Lighting }.Where(x => !string.IsNullOrEmpty(x))), FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
            ld.Children.Add(ls);
            locCard.Child = ld;
            root.Children.Add(locCard);
        }

        var chars = controller.Store.GetCharactersForScene(scene.Id);
        if (chars.Count > 0)
        {
            var cWrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 14) };
            foreach (var c in chars) cWrap.Children.Add(CharacterLocationWidgets.CreateCharacterCard(controller, c, showProject: false, owner));
            root.Children.Add(cWrap);
        }

        // Prompts
        root.Children.Add(UiHelpers.CreateSectionHeader("Prompts", "Linked to this scene"));
        var scenePrompts = controller.Store.GetPrompts(scene.ProjectId, scene.Id);
        foreach (PromptType t in Enum.GetValues<PromptType>())
        {
            var match = scenePrompts.Where(p => p.Type == t).OrderByDescending(p => p.ModifiedAt).FirstOrDefault();
            var card = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(12), Margin = new Thickness(0, 0, 0, 10) };
            var st = new StackPanel();
            var top = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
            var btns = new StackPanel { Orientation = Orientation.Horizontal };
            if (match != null && !string.IsNullOrEmpty(match.Text))
            {
                var cp = new Button { Content = "Copy", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(8, 2, 8, 2), Margin = new Thickness(0, 0, 6, 0) };
                cp.Click += (_, _) => { FileDialogs.CopyToClipboard(match.Text); cp.Content = "Copied"; };
                btns.Children.Add(cp);
            }
            var openPm = new Button { Content = "Edit in Prompt Manager", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(8, 2, 8, 2) };
            openPm.Click += (_, _) =>
            {
                var target = match ?? controller.Store.CreatePrompt(scene.ProjectId, scene.Id, $"{scene.Title} — {t.ToTitle()}", t, "");
                controller.OpenPrompt(target.Id);
            };
            btns.Children.Add(openPm);
            DockPanel.SetDock(btns, Dock.Right);
            top.Children.Add(btns);
            top.Children.Add(UiHelpers.CreateBadge(t.ToTitle(), UiHelpers.PromptTypeColor(t)));
            st.Children.Add(top);
            st.Children.Add(new TextBlock
            {
                Text = string.IsNullOrEmpty(match?.Text) ? "Not set — edit scene or open Prompt Manager." : match.Text,
                TextWrapping = TextWrapping.Wrap,
                Foreground = UiHelpers.ResourceBrush(string.IsNullOrEmpty(match?.Text) ? "TertiaryTextBrush" : "SecondaryTextBrush")
            });
            card.Child = st;
            root.Children.Add(card);
        }

        // Assets
        AddAssetRoleSection(controller, root, scene, SceneAssetRole.Reference, "Reference Assets", owner);
        AddAssetRoleSection(controller, root, scene, SceneAssetRole.Generated, "Generated Assets", owner);

        scroll.Content = root;
        Children.Add(scroll);
    }

    private static void AddAssetRoleSection(AppController controller, StackPanel root, StoryScene scene, SceneAssetRole role, string title, Window owner)
    {
        var assets = controller.Store.GetAssetsForScene(scene.Id, role);
        var addBtn = new Button { Content = "+ Add Files…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        addBtn.Click += (_, _) =>
        {
            var paths = FileDialogs.PickMediaFiles($"Add {title}");
            if (paths.Length > 0)
            {
                var imported = controller.Store.ImportMediaReferences(scene.ProjectId, paths);
                foreach (var a in imported) controller.Store.AttachAssetToScene(scene.Id, a.Id, role);
                controller.NotifyDataChanged();
            }
        };
        root.Children.Add(UiHelpers.CreateSectionHeader(title, assets.Count > 0 ? assets.Count.ToString() : null, addBtn));
        if (assets.Count == 0)
        {
            root.Children.Add(UiHelpers.CreateEmptyPanel($"No {title}", $"Link files for {title.ToLowerInvariant()} without moving originals."));
            return;
        }
        var wrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 14) };
        foreach (var a in assets)
        {
            wrap.Children.Add(AssetWidgets.CreateLinkedAssetTile(controller, a, onUnlink: () =>
            {
                controller.Store.DetachAssetFromScene(scene.Id, a.Id, role);
                controller.NotifyDataChanged();
            }, owner));
        }
        root.Children.Add(wrap);
    }
}

public sealed class PromptsView : DockPanel
{
    private readonly AppController _controller;
    private readonly Window _owner;
    private readonly ListBox _listBox = new();
    private readonly TextBox _searchBox = new();
    private readonly ComboBox _typeFilterBox = new();
    private readonly ComboBox _projFilterBox = new();
    private readonly ContentControl _editorHost = new();
    private readonly Border _historyPane = new();
    private readonly StackPanel _historyList = new();
    private bool _showHistory = true;

    private string _search = "";
    private Guid? _projectFilterId;
    private PromptType? _typeFilter;
    private List<Prompt> _visible = [];

    public PromptsView(AppController controller, Window owner)
    {
        _controller = controller;
        _owner = owner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var projects = controller.Store.GetProjects();
        var allPrompts = controller.Store.GetPrompts();

        var bar = new DockPanel { Margin = new Thickness(24, 18, 24, 12) };
        var rightBtns = new StackPanel { Orientation = Orientation.Horizontal };
        var histBtn = new Button { Content = "Version History", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        histBtn.Click += (_, _) => { _showHistory = !_showHistory; _historyPane.Visibility = _showHistory ? Visibility.Visible : Visibility.Collapsed; };
        var newBtn = new Button { Content = "+ New Prompt", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), IsEnabled = projects.Count > 0 };
        newBtn.Click += (_, _) =>
        {
            var dlg = new NewPromptDialog(controller.Store, _projectFilterId, _typeFilter ?? PromptType.Image) { Owner = owner };
            if (dlg.ShowDialog() == true && dlg.CreatedPrompt != null) controller.OpenPrompt(dlg.CreatedPrompt.Id);
        };
        rightBtns.Children.Add(histBtn);
        rightBtns.Children.Add(newBtn);
        DockPanel.SetDock(rightBtns, Dock.Right);
        bar.Children.Add(rightBtns);

        bar.Children.Add(new TextBlock { Text = "Prompts", FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), VerticalAlignment = VerticalAlignment.Center });
        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        if (projects.Count == 0)
        {
            Children.Add(new Border { Padding = new Thickness(28), Child = UiHelpers.CreateEmptyPanel("Create a Project First", "Prompts belong to a project and optionally to a scene, with full version history.") });
            return;
        }
        if (allPrompts.Count == 0)
        {
            Children.Add(new Border
            {
                Padding = new Thickness(28),
                Child = UiHelpers.CreateEmptyPanel("No Prompts Yet", "Create Image, Video, Negative or Voiceover prompts and track every version.", "+ New Prompt", () =>
                {
                    var dlg = new NewPromptDialog(controller.Store) { Owner = owner };
                    if (dlg.ShowDialog() == true && dlg.CreatedPrompt != null) controller.OpenPrompt(dlg.CreatedPrompt.Id);
                })
            });
            return;
        }

        // Left prompt list
        var leftPane = new DockPanel { Width = 290, Margin = new Thickness(20, 0, 0, 20) };
        var leftFilter = new StackPanel { Margin = new Thickness(0, 0, 0, 8) };
        _searchBox.Style = UiHelpers.ResourceStyle("InputBoxStyle");
        _searchBox.Margin = new Thickness(0, 0, 0, 6);
        _searchBox.ToolTip = "Search prompts";
        _searchBox.TextChanged += (_, _) => { _search = _searchBox.Text; RefreshList(); };
        leftFilter.Children.Add(_searchBox);

        var filterGrid = new Grid();
        filterGrid.ColumnDefinitions.Add(new ColumnDefinition());
        filterGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(6) });
        filterGrid.ColumnDefinitions.Add(new ColumnDefinition());

        _typeFilterBox.Items.Add(new ComboBoxItem { Content = "All Types", Tag = null });
        foreach (PromptType t in Enum.GetValues<PromptType>()) _typeFilterBox.Items.Add(new ComboBoxItem { Content = t.ToTitle(), Tag = t });
        _typeFilterBox.SelectedIndex = 0;
        _typeFilterBox.SelectionChanged += (_, _) => { _typeFilter = (_typeFilterBox.SelectedItem as ComboBoxItem)?.Tag as PromptType?; RefreshList(); };
        Grid.SetColumn(_typeFilterBox, 0);

        _projFilterBox.Items.Add(new ComboBoxItem { Content = "All Projects", Tag = null });
        foreach (var p in projects) _projFilterBox.Items.Add(new ComboBoxItem { Content = p.Name, Tag = p.Id });
        _projFilterBox.SelectedIndex = 0;
        _projFilterBox.SelectionChanged += (_, _) => { _projectFilterId = (_projFilterBox.SelectedItem as ComboBoxItem)?.Tag as Guid?; RefreshList(); };
        Grid.SetColumn(_projFilterBox, 2);

        filterGrid.Children.Add(_typeFilterBox);
        filterGrid.Children.Add(_projFilterBox);
        leftFilter.Children.Add(filterGrid);
        DockPanel.SetDock(leftFilter, Dock.Top);
        leftPane.Children.Add(leftFilter);

        _listBox.Background = UiHelpers.ResourceBrush("CardBgBrush");
        _listBox.BorderBrush = UiHelpers.ResourceBrush("BorderBrushColor");
        _listBox.BorderThickness = new Thickness(1);
        _listBox.SelectionChanged += (_, _) =>
        {
            if (_listBox.SelectedIndex >= 0 && _listBox.SelectedIndex < _visible.Count)
            {
                _controller.SelectedPromptId = _visible[_listBox.SelectedIndex].Id;
                RenderEditorAndHistory();
            }
        };
        leftPane.Children.Add(_listBox);
        DockPanel.SetDock(leftPane, Dock.Left);
        Children.Add(leftPane);

        // Right Version History inspector
        _historyPane.Width = 285;
        _historyPane.Background = UiHelpers.ResourceBrush("SidebarBgBrush");
        _historyPane.BorderBrush = UiHelpers.ResourceBrush("BorderBrushColor");
        _historyPane.BorderThickness = new Thickness(1, 0, 0, 0);
        _historyPane.Padding = new Thickness(14);
        var histDock = new DockPanel();
        var histTitle = new TextBlock { Text = "Version History", FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 10) };
        DockPanel.SetDock(histTitle, Dock.Top);
        histDock.Children.Add(histTitle);
        histDock.Children.Add(new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = _historyList });
        _historyPane.Child = histDock;
        DockPanel.SetDock(_historyPane, Dock.Right);
        Children.Add(_historyPane);

        _editorHost.Margin = new Thickness(16, 0, 16, 20);
        Children.Add(_editorHost);

        RefreshList();
    }

    private void RefreshList()
    {
        var all = _controller.Store.GetPrompts();
        _visible = LibraryFilters.FilterPrompts(all, _search, _projectFilterId, _typeFilter, PromptSortOrder.LastModified);
        _listBox.Items.Clear();

        foreach (var p in _visible)
        {
            var st = new StackPanel { Margin = new Thickness(4, 5, 4, 5) };
            st.Children.Add(new TextBlock { Text = p.Title, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextTrimming = TextTrimming.CharacterEllipsis });
            st.Children.Add(new TextBlock { Text = $"{p.Type.ToTitle()} · {p.Text.Length} chars", FontSize = 11, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
            _listBox.Items.Add(st);
        }

        if (_visible.Count > 0)
        {
            int idx = _controller.SelectedPromptId.HasValue ? _visible.FindIndex(p => p.Id == _controller.SelectedPromptId.Value) : 0;
            if (idx < 0) idx = 0;
            _listBox.SelectedIndex = idx;
            _controller.SelectedPromptId = _visible[idx].Id;
        }
        RenderEditorAndHistory();
    }

    private void RenderEditorAndHistory()
    {
        _historyList.Children.Clear();
        var prompt = _controller.SelectedPromptId is { } id ? _controller.Store.GetPrompt(id) : null;
        if (prompt == null)
        {
            _editorHost.Content = UiHelpers.CreateEmptyPanel("Select a Prompt", "Choose a prompt from the list to edit, copy or restore a version.");
            return;
        }

        // Editor
        var card = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16) };
        var dock = new DockPanel();

        var header = new StackPanel { Margin = new Thickness(0, 0, 0, 12) };
        var topRow = new DockPanel { Margin = new Thickness(0, 0, 0, 8) };
        var delBtn = new Button { Content = "Delete…", Style = UiHelpers.ResourceStyle("DangerButtonStyle"), Padding = new Thickness(8, 3, 8, 3) };
        delBtn.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Prompt", $"Delete “{prompt.Title}” and its version history?"))
            {
                _controller.SelectedPromptId = null;
                _controller.Store.DeletePrompt(prompt.Id);
                _controller.NotifyDataChanged();
            }
        };
        DockPanel.SetDock(delBtn, Dock.Right);
        topRow.Children.Add(delBtn);
        topRow.Children.Add(UiHelpers.CreateBadge(prompt.Type.ToTitle(), UiHelpers.PromptTypeColor(prompt.Type)));
        header.Children.Add(topRow);

        var titleBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Text = prompt.Title, FontSize = 16, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 0, 0, 8) };
        header.Children.Add(titleBox);

        var metaRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 6) };
        var typeBox = new ComboBox { Width = 160, Margin = new Thickness(0, 0, 8, 0) };
        foreach (PromptType t in Enum.GetValues<PromptType>()) typeBox.Items.Add(new ComboBoxItem { Content = t.ToTitle(), Tag = t });
        typeBox.SelectedIndex = (int)prompt.Type;

        var sceneBox = new ComboBox { Width = 230 };
        sceneBox.Items.Add(new ComboBoxItem { Content = "Project-wide (No Scene)", Tag = null });
        var scenes = _controller.Store.GetScenes(prompt.ProjectId);
        foreach (var s in scenes) sceneBox.Items.Add(new ComboBoxItem { Content = $"Scene {s.SceneNumber}: {s.Title}", Tag = s.Id });
        sceneBox.SelectedIndex = prompt.SceneId is { } sid ? scenes.FindIndex(s => s.Id == sid) + 1 : 0;

        metaRow.Children.Add(typeBox);
        metaRow.Children.Add(sceneBox);
        header.Children.Add(metaRow);
        header.Children.Add(new TextBlock { Text = $"Created {prompt.CreatedAt.LocalDateTime:g} · Modified {prompt.ModifiedAt.LocalDateTime:g}", FontSize = 11, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        DockPanel.SetDock(header, Dock.Top);
        dock.Children.Add(header);

        var footer = new DockPanel { Margin = new Thickness(0, 12, 0, 0) };
        var charLabel = new TextBlock { Text = $"{prompt.Text.Length} characters", FontSize = 12, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), VerticalAlignment = VerticalAlignment.Center };
        DockPanel.SetDock(charLabel, Dock.Left);
        footer.Children.Add(charLabel);

        var btns = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var copyBtn = new Button { Content = "Copy", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        var saveBtn = new Button { Content = "Save", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle") };
        btns.Children.Add(copyBtn);
        btns.Children.Add(saveBtn);
        footer.Children.Add(btns);
        DockPanel.SetDock(footer, Dock.Bottom);
        dock.Children.Add(footer);

        var editorBox = new TextBox
        {
            Style = UiHelpers.ResourceStyle("InputBoxStyle"),
            Text = prompt.Text,
            AcceptsReturn = true,
            TextWrapping = TextWrapping.Wrap,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            FontSize = 14
        };
        editorBox.TextChanged += (_, _) => charLabel.Text = $"{editorBox.Text.Length} characters";
        copyBtn.Click += (_, _) => { FileDialogs.CopyToClipboard(editorBox.Text); copyBtn.Content = "Copied"; };
        saveBtn.Click += (_, _) =>
        {
            try
            {
                var t = (typeBox.SelectedItem as ComboBoxItem)?.Tag as PromptType? ?? prompt.Type;
                var sid = (sceneBox.SelectedItem as ComboBoxItem)?.Tag as Guid?;
                _controller.Store.SavePrompt(prompt.Id, titleBox.Text, t, sid, editorBox.Text);
                RefreshList();
            }
            catch (Exception ex) { UiHelpers.ShowError("Couldn't Save Prompt", ex); }
        };
        dock.Children.Add(editorBox);
        card.Child = dock;
        _editorHost.Content = card;

        // Version History
        var versions = _controller.Store.GetPromptVersions(prompt.Id);
        if (versions.Count == 0)
        {
            _historyList.Children.Add(new TextBlock { Text = "Save prompt text to record version snapshots.", FontSize = 12, TextWrapping = TextWrapping.Wrap, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
            return;
        }
        for (int i = 0; i < versions.Count; i++)
        {
            var v = versions[i];
            bool isCurrent = i == 0 && v.Text == prompt.Text;
            var vCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(10), Margin = new Thickness(0, 0, 0, 10) };
            var vs = new StackPanel();
            vs.Children.Add(new TextBlock { Text = isCurrent ? $"v{v.VersionNumber} · Current" : $"v{v.VersionNumber}", FontWeight = FontWeights.SemiBold, FontSize = 12, Foreground = UiHelpers.ResourceBrush(isCurrent ? "AccentBrush" : "PrimaryTextBrush") });
            vs.Children.Add(new TextBlock { Text = $"{v.CreatedAt.LocalDateTime:g} · {v.Text.Length} chars", FontSize = 10, Foreground = UiHelpers.ResourceBrush("TertiaryTextBrush"), Margin = new Thickness(0, 0, 0, 6) });
            vs.Children.Add(new TextBlock { Text = v.Text, FontSize = 11, MaxHeight = 76, TextWrapping = TextWrapping.Wrap, TextTrimming = TextTrimming.CharacterEllipsis, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 8) });

            var vBtns = new StackPanel { Orientation = Orientation.Horizontal };
            var vCopy = new Button { Content = "Copy", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(8, 2, 8, 2), Margin = new Thickness(0, 0, 6, 0) };
            vCopy.Click += (_, _) => { FileDialogs.CopyToClipboard(v.Text); vCopy.Content = "Copied"; };
            vBtns.Children.Add(vCopy);
            if (!isCurrent)
            {
                var restore = new Button { Content = "Restore", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Padding = new Thickness(8, 2, 8, 2) };
                restore.Click += (_, _) => { _controller.Store.RestorePromptVersion(prompt.Id, v.Id); RefreshList(); };
                vBtns.Children.Add(restore);
            }
            vs.Children.Add(vBtns);
            vCard.Child = vs;
            _historyList.Children.Add(vCard);
        }
    }
}
