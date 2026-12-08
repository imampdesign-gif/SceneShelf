using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.App.Dialogs;
using SceneShelf.App.Helpers;
using SceneShelf.App.Services;
using SceneShelf.Core.Models;
using SceneShelf.Core.Services;

namespace SceneShelf.App.Views;

public static class CardBuilders
{
    public static Border CreateCoverBox(Guid id, string name, string? coverImagePath, double height = 128)
    {
        var tint = UiHelpers.TintForId(id);
        var box = new Border
        {
            Height = height,
            Background = new SolidColorBrush(Color.FromArgb(30, tint.R, tint.G, tint.B)),
            ClipToBounds = true
        };

        if (!string.IsNullOrWhiteSpace(coverImagePath) && File.Exists(coverImagePath))
        {
            var bmp = ThumbnailCacheService.LoadImageThumbnail(coverImagePath, 600);
            if (bmp != null)
            {
                box.Child = new Image { Source = bmp, Stretch = Stretch.UniformToFill };
                return box;
            }
        }

        box.Child = new TextBlock
        {
            Text = DisplayHelpers.GetMonogram(name),
            FontSize = 28,
            FontWeight = FontWeights.SemiBold,
            Foreground = new SolidColorBrush(tint),
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        };
        return box;
    }

    public static Border CreateProjectCard(AppController controller, ProjectStats stats, Window owner)
    {
        var project = stats.Project;
        var card = new Border
        {
            Style = UiHelpers.ResourceStyle("CardBorderStyle"),
            Width = 264,
            Margin = new Thickness(0, 0, 14, 14),
            ClipToBounds = true,
            Cursor = System.Windows.Input.Cursors.Hand
        };

        var root = new StackPanel();
        var coverHost = new Grid();
        coverHost.Children.Add(CreateCoverBox(project.Id, project.Name, project.CoverImagePath));

        var statusBadge = UiHelpers.CreateBadge(project.Status.ToTitle(), UiHelpers.StatusColor(project.Status));
        statusBadge.HorizontalAlignment = HorizontalAlignment.Left;
        statusBadge.VerticalAlignment = VerticalAlignment.Top;
        statusBadge.Margin = new Thickness(8);
        coverHost.Children.Add(statusBadge);
        root.Children.Add(coverHost);

        root.Children.Add(new Border { Height = 1, Background = UiHelpers.ResourceBrush("BorderBrushColor") });

        var body = new StackPanel { Margin = new Thickness(12) };
        body.Children.Add(new TextBlock
        {
            Text = project.Name,
            FontSize = 14,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
            TextTrimming = TextTrimming.CharacterEllipsis,
            Margin = new Thickness(0, 0, 0, 4)
        });
        body.Children.Add(new TextBlock
        {
            Text = string.IsNullOrWhiteSpace(project.Summary) ? "No description" : project.Summary,
            FontSize = 12,
            Height = 34,
            TextWrapping = TextWrapping.Wrap,
            TextTrimming = TextTrimming.CharacterEllipsis,
            Foreground = UiHelpers.ResourceBrush(string.IsNullOrWhiteSpace(project.Summary) ? "TertiaryTextBrush" : "SecondaryTextBrush"),
            Margin = new Thickness(0, 0, 0, 8)
        });

        var meta = new DockPanel();
        var dateText = new TextBlock
        {
            Text = DisplayHelpers.FormatRelativeDate(project.ModifiedAt),
            FontSize = 11,
            Foreground = UiHelpers.ResourceBrush("TertiaryTextBrush"),
            VerticalAlignment = VerticalAlignment.Center
        };
        DockPanel.SetDock(dateText, Dock.Right);
        meta.Children.Add(dateText);
        meta.Children.Add(new TextBlock
        {
            Text = $"{stats.SceneCount} sc · {stats.CharacterCount} ch · {stats.AssetCount} as",
            FontSize = 11,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            VerticalAlignment = VerticalAlignment.Center
        });
        body.Children.Add(meta);
        root.Children.Add(body);
        card.Child = root;

        card.MouseLeftButtonUp += (_, _) => controller.OpenProject(project.Id);

        var menu = new ContextMenu();
        var openItem = new MenuItem { Header = "Open Project" };
        openItem.Click += (_, _) => controller.OpenProject(project.Id);
        var editItem = new MenuItem { Header = "Edit Details…" };
        editItem.Click += (_, _) =>
        {
            var dlg = new ProjectEditorDialog(controller.Store, project) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var exportItem = new MenuItem { Header = "Export Project…" };
        exportItem.Click += (_, _) =>
        {
            var dlg = new ExportProjectDialog(controller.Store, project) { Owner = owner };
            dlg.ShowDialog();
        };
        var deleteItem = new MenuItem { Header = "Delete Project…" };
        deleteItem.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Project",
                $"Delete “{project.Name}”? This removes the project and all its characters, locations, scenes, prompts and asset references. Original media files on disk are never touched."))
            {
                if (controller.SelectedProjectId == project.Id) controller.SelectedProjectId = null;
                controller.Store.DeleteProject(project.Id);
                controller.NotifyDataChanged();
            }
        };
        menu.Items.Add(openItem);
        menu.Items.Add(editItem);
        menu.Items.Add(exportItem);
        menu.Items.Add(new Separator());
        menu.Items.Add(deleteItem);
        card.ContextMenu = menu;

        return card;
    }
}

public sealed class DashboardView : ScrollViewer
{
    public DashboardView(AppController controller, Window owner)
    {
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        var root = new StackPanel { Margin = new Thickness(32, 28, 32, 32), MaxWidth = 1220 };
        var projects = controller.Store.GetProjects();

        if (projects.Count == 0)
        {
            root.Children.Add(BuildEmptyState(controller, owner));
            Content = root;
            return;
        }

        // Header
        var header = new DockPanel { Margin = new Thickness(0, 0, 0, 24) };
        var newBtn = new Button { Content = "+ New Project", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), VerticalAlignment = VerticalAlignment.Center };
        newBtn.Click += (_, _) =>
        {
            var dlg = new ProjectEditorDialog(controller.Store) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        DockPanel.SetDock(newBtn, Dock.Right);
        header.Children.Add(newBtn);

        var titles = new StackPanel();
        titles.Children.Add(new TextBlock
        {
            Text = DisplayHelpers.GetGreeting(DateTimeOffset.Now),
            FontSize = 26,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush")
        });
        titles.Children.Add(new TextBlock
        {
            Text = "Creative production, organized.",
            FontSize = 15,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush")
        });
        header.Children.Add(titles);
        root.Children.Add(header);

        // Stats Row
        var summary = controller.Store.GetLibrarySummary();
        var statsWrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 20) };
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Projects", summary.ProjectCount, Color.FromRgb(91, 91, 214), () => controller.NavigateTo(SidebarSection.Projects)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Scenes", summary.SceneCount, Color.FromRgb(234, 88, 12), () => controller.NavigateTo(SidebarSection.Scenes)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Characters", summary.CharacterCount, Color.FromRgb(13, 148, 136), () => controller.NavigateTo(SidebarSection.Characters)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Assets", summary.AssetCount, Color.FromRgb(219, 39, 119), () => controller.NavigateTo(SidebarSection.Assets)));
        root.Children.Add(statsWrap);

        // Recent Projects
        var viewAllBtn = new Button { Content = "View All Projects", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        viewAllBtn.Click += (_, _) => controller.NavigateTo(SidebarSection.Projects);
        var recent = projects.Take(8).ToList();
        var sub = projects.Count > recent.Count ? $"Showing {recent.Count} of {projects.Count}" : $"{projects.Count} project(s)";
        root.Children.Add(UiHelpers.CreateSectionHeader("Recent Projects", sub, viewAllBtn));

        var grid = new WrapPanel();
        foreach (var p in recent)
        {
            grid.Children.Add(CardBuilders.CreateProjectCard(controller, controller.Store.GetProjectStats(p), owner));
        }
        root.Children.Add(grid);

        Content = root;
    }

    private static UIElement BuildEmptyState(AppController controller, Window owner)
    {
        var outer = new StackPanel { Margin = new Thickness(0, 48, 0, 0), HorizontalAlignment = HorizontalAlignment.Center, MaxWidth = 720 };
        outer.Children.Add(new TextBlock
        {
            Text = "Start your first production",
            FontSize = 24,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 0, 0, 8)
        });
        outer.Children.Add(new TextBlock
        {
            Text = "Every character, every scene, every asset — in one place. Create a project to organize your next AI video from first idea to final shot.",
            FontSize = 13,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            TextWrapping = TextWrapping.Wrap,
            TextAlignment = TextAlignment.Center,
            MaxWidth = 480,
            Margin = new Thickness(0, 0, 0, 18)
        });

        var createBtn = new Button { Content = "+ New Project", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle"), HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 28) };
        createBtn.Click += (_, _) =>
        {
            var dlg = new ProjectEditorDialog(controller.Store) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        outer.Children.Add(createBtn);

        var hints = new Grid();
        hints.ColumnDefinitions.Add(new ColumnDefinition());
        hints.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
        hints.ColumnDefinitions.Add(new ColumnDefinition());
        hints.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
        hints.ColumnDefinitions.Add(new ColumnDefinition());

        AddHint(hints, 0, "Consistent characters", "Describe each character once and reuse it across every scene.");
        AddHint(hints, 2, "Ordered scenes", "Plan shots as a storyboard with prompts beside each scene.");
        AddHint(hints, 4, "Files stay put", "Media is referenced in place — originals are never moved or copied.");
        outer.Children.Add(hints);
        return outer;
    }

    private static void AddHint(Grid g, int col, string title, string desc)
    {
        var card = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(14) };
        var s = new StackPanel();
        s.Children.Add(new TextBlock { Text = title, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 4) });
        s.Children.Add(new TextBlock { Text = desc, FontSize = 12, TextWrapping = TextWrapping.Wrap, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush") });
        card.Child = s;
        Grid.SetColumn(card, col);
        g.Children.Add(card);
    }
}

public sealed class ProjectsView : DockPanel
{
    private readonly AppController _controller;
    private readonly Window _owner;
    private string _search = "";
    private ProjectStatus? _statusFilter;
    private ProjectSortOrder _sortOrder = ProjectSortOrder.LastModified;
    private readonly WrapPanel _grid = new();

    public ProjectsView(AppController controller, Window owner)
    {
        _controller = controller;
        _owner = owner;
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        if (controller.SelectedProjectId is { } pid && controller.Store.GetProject(pid) is { } selected)
        {
            Children.Add(new ProjectDetailView(controller, selected, owner));
            return;
        }

        // Toolbar
        var bar = new DockPanel { Margin = new Thickness(28, 22, 28, 12) };
        var newBtn = new Button { Content = "+ New Project", Style = UiHelpers.ResourceStyle("PrimaryButtonStyle") };
        newBtn.Click += (_, _) =>
        {
            var dlg = new ProjectEditorDialog(controller.Store) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var importBtn = new Button { Content = "Import JSON…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        importBtn.Click += (_, _) => ImportJsonProject();
        DockPanel.SetDock(newBtn, Dock.Right);
        DockPanel.SetDock(importBtn, Dock.Right);
        bar.Children.Add(newBtn);
        bar.Children.Add(importBtn);

        var filters = new StackPanel { Orientation = Orientation.Horizontal };
        var searchBox = new TextBox { Style = UiHelpers.ResourceStyle("InputBoxStyle"), Width = 220, ToolTip = "Search projects", Margin = new Thickness(0, 0, 8, 0) };
        searchBox.TextChanged += (_, _) => { _search = searchBox.Text; Refresh(); };

        var statusBox = new ComboBox { Width = 140, Margin = new Thickness(0, 0, 8, 0) };
        statusBox.Items.Add(new ComboBoxItem { Content = "All Statuses", Tag = null });
        foreach (ProjectStatus s in Enum.GetValues<ProjectStatus>()) statusBox.Items.Add(new ComboBoxItem { Content = s.ToTitle(), Tag = s });
        statusBox.SelectedIndex = 0;
        statusBox.SelectionChanged += (_, _) => { _statusFilter = (statusBox.SelectedItem as ComboBoxItem)?.Tag as ProjectStatus?; Refresh(); };

        var sortBox = new ComboBox { Width = 145, Margin = new Thickness(0, 0, 12, 0) };
        sortBox.Items.Add(new ComboBoxItem { Content = "Last Modified", Tag = ProjectSortOrder.LastModified });
        sortBox.Items.Add(new ComboBoxItem { Content = "Name", Tag = ProjectSortOrder.Name });
        sortBox.Items.Add(new ComboBoxItem { Content = "Date Created", Tag = ProjectSortOrder.Created });
        sortBox.SelectedIndex = 0;
        sortBox.SelectionChanged += (_, _) => { _sortOrder = (sortBox.SelectedItem as ComboBoxItem)?.Tag as ProjectSortOrder? ?? ProjectSortOrder.LastModified; Refresh(); };

        filters.Children.Add(searchBox);
        filters.Children.Add(statusBox);
        filters.Children.Add(sortBox);
        DockPanel.SetDock(filters, Dock.Right);
        bar.Children.Add(filters);

        bar.Children.Add(new TextBlock
        {
            Text = "Projects",
            FontSize = 24,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
            VerticalAlignment = VerticalAlignment.Center
        });

        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(28, 6, 28, 28), Content = _grid };
        Children.Add(scroll);
        Refresh();
    }

    private void Refresh()
    {
        _grid.Children.Clear();
        var all = _controller.Store.GetProjects();
        if (all.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("No Projects Yet", "Create a project to organize characters, locations, scenes, prompts and assets.", "+ New Project", () =>
            {
                var dlg = new ProjectEditorDialog(_controller.Store) { Owner = _owner };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
            }));
            return;
        }

        var visible = LibraryFilters.FilterProjects(all, _search, _statusFilter, _sortOrder);
        if (visible.Count == 0)
        {
            _grid.Children.Add(UiHelpers.CreateEmptyPanel("No Matching Projects", "Try a different search query or status filter."));
            return;
        }

        foreach (var p in visible)
        {
            _grid.Children.Add(CardBuilders.CreateProjectCard(_controller, _controller.Store.GetProjectStats(p), _owner));
        }
    }

    private void ImportJsonProject()
    {
        var path = FileDialogs.PickJsonImportFile();
        if (path == null) return;
        try
        {
            var result = new ImportService(_controller.Store).ImportFromJsonFile(path);
            _controller.OpenProject(result.Project.Id);
            if (result.MissingAssetCount > 0)
            {
                MessageBox.Show(
                    $"Imported “{result.Project.Name}”.\n\n{result.MissingAssetCount} of {result.TotalAssetCount} referenced asset(s) were not found at their original paths and can be relinked in Assets.",
                    "Project Imported",
                    MessageBoxButton.OK,
                    MessageBoxImage.Information);
            }
        }
        catch (Exception ex)
        {
            UiHelpers.ShowError("Import Failed", ex);
        }
    }
}

public sealed class ProjectDetailView : DockPanel
{
    private bool _showInspector = true;
    private readonly Border _inspectorPanel;
    private SceneViewMode _sceneMode = SceneViewMode.Storyboard;

    public ProjectDetailView(AppController controller, Project project, Window owner)
    {
        Background = UiHelpers.ResourceBrush("WindowBgBrush");

        // Top toolbar
        var bar = new DockPanel { Margin = new Thickness(24, 16, 24, 12) };
        var actions = new StackPanel { Orientation = Orientation.Horizontal };
        var editBtn = new Button { Content = "Edit…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        editBtn.Click += (_, _) =>
        {
            var dlg = new ProjectEditorDialog(controller.Store, project) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        var exportBtn = new Button { Content = "Export…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        exportBtn.Click += (_, _) => new ExportProjectDialog(controller.Store, project) { Owner = owner }.ShowDialog();

        var inspBtn = new Button { Content = "Inspector", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        var delBtn = new Button { Content = "Delete…", Style = UiHelpers.ResourceStyle("DangerButtonStyle") };
        delBtn.Click += (_, _) =>
        {
            if (UiHelpers.ConfirmDelete("Delete Project",
                $"Delete “{project.Name}”? This removes the project and all its scenes, characters, locations, prompts and asset references. Original files on disk are untouched."))
            {
                controller.SelectedProjectId = null;
                controller.Store.DeleteProject(project.Id);
                controller.NotifyDataChanged();
            }
        };
        actions.Children.Add(editBtn);
        actions.Children.Add(exportBtn);
        actions.Children.Add(inspBtn);
        actions.Children.Add(delBtn);
        DockPanel.SetDock(actions, Dock.Right);
        bar.Children.Add(actions);

        var backBtn = new Button { Content = "← Projects", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 12, 0) };
        backBtn.Click += (_, _) => { controller.SelectedProjectId = null; controller.NotifyDataChanged(); };
        DockPanel.SetDock(backBtn, Dock.Left);
        bar.Children.Add(backBtn);

        bar.Children.Add(new TextBlock
        {
            Text = project.Name,
            FontSize = 20,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"),
            VerticalAlignment = VerticalAlignment.Center
        });

        DockPanel.SetDock(bar, Dock.Top);
        Children.Add(bar);

        // Inspector
        _inspectorPanel = BuildInspector(controller, project, owner);
        DockPanel.SetDock(_inspectorPanel, Dock.Right);
        Children.Add(_inspectorPanel);
        inspBtn.Click += (_, _) =>
        {
            _showInspector = !_showInspector;
            _inspectorPanel.Visibility = _showInspector ? Visibility.Visible : Visibility.Collapsed;
        };

        // Main Workspace
        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        var root = new StackPanel { Margin = new Thickness(24, 6, 24, 28), MaxWidth = 1080 };

        // Hero
        var heroCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Padding = new Thickness(16), Margin = new Thickness(0, 0, 0, 20) };
        var heroDock = new DockPanel();
        var cover = CardBuilders.CreateCoverBox(project.Id, project.Name, project.CoverImagePath, 132);
        cover.Width = 235;
        cover.CornerRadius = new CornerRadius(8);
        cover.Margin = new Thickness(0, 0, 18, 0);
        DockPanel.SetDock(cover, Dock.Left);
        heroDock.Children.Add(cover);

        var heroInfo = new StackPanel();
        var badgeRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 6) };
        badgeRow.Children.Add(UiHelpers.CreateBadge(project.Status.ToTitle(), UiHelpers.StatusColor(project.Status)));
        badgeRow.Children.Add(new TextBlock
        {
            Text = $"Modified {project.ModifiedAt.LocalDateTime:g}",
            FontSize = 12,
            Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"),
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(10, 0, 0, 0)
        });
        heroInfo.Children.Add(badgeRow);
        heroInfo.Children.Add(new TextBlock { Text = project.Name, FontSize = 24, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 6) });
        heroInfo.Children.Add(new TextBlock
        {
            Text = string.IsNullOrWhiteSpace(project.Summary) ? "No description added yet." : project.Summary,
            FontSize = 13,
            TextWrapping = TextWrapping.Wrap,
            Foreground = UiHelpers.ResourceBrush(string.IsNullOrWhiteSpace(project.Summary) ? "TertiaryTextBrush" : "SecondaryTextBrush")
        });
        heroDock.Children.Add(heroInfo);
        heroCard.Child = heroDock;
        root.Children.Add(heroCard);

        // Stats
        var stats = controller.Store.GetProjectStats(project);
        var statsWrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 16) };
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Scenes", stats.SceneCount, Color.FromRgb(234, 88, 12)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Characters", stats.CharacterCount, Color.FromRgb(13, 148, 136)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Locations", stats.LocationCount, Color.FromRgb(91, 91, 214)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Prompts", stats.PromptCount, Color.FromRgb(147, 51, 234)));
        statsWrap.Children.Add(UiHelpers.CreateStatTile("Assets", stats.AssetCount, Color.FromRgb(219, 39, 119)));
        root.Children.Add(statsWrap);

        // Scenes section
        var scenes = controller.Store.GetScenes(project.Id);
        var scenesControls = new StackPanel { Orientation = Orientation.Horizontal };
        var toggleModeBtn = new Button { Content = "List View", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"), Margin = new Thickness(0, 0, 8, 0) };
        var newSceneBtn = new Button { Content = "+ New Scene…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        newSceneBtn.Click += (_, _) =>
        {
            var dlg = new SceneEditorDialog(controller.Store, project.Id) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        scenesControls.Children.Add(toggleModeBtn);
        scenesControls.Children.Add(newSceneBtn);
        root.Children.Add(UiHelpers.CreateSectionHeader("Scenes", scenes.Count.ToString(), scenesControls));

        var scenesContainer = new ContentControl { Margin = new Thickness(0, 0, 0, 22) };
        void RenderScenes() => scenesContainer.Content = scenes.Count == 0
            ? UiHelpers.CreateEmptyPanel("No Scenes Yet", "Add scenes in order with cast, locations, prompts and assets.")
            : SceneWidgets.BuildSceneCollection(controller, scenes, _sceneMode, canReorder: true, owner);
        toggleModeBtn.Click += (_, _) =>
        {
            _sceneMode = _sceneMode == SceneViewMode.Storyboard ? SceneViewMode.List : SceneViewMode.Storyboard;
            toggleModeBtn.Content = _sceneMode == SceneViewMode.Storyboard ? "List View" : "Storyboard";
            RenderScenes();
        };
        RenderScenes();
        root.Children.Add(scenesContainer);

        // Characters
        var chars = controller.Store.GetCharacters(project.Id);
        var newCharBtn = new Button { Content = "+ New Character…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        newCharBtn.Click += (_, _) =>
        {
            var dlg = new CharacterEditorDialog(controller.Store, project.Id) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        root.Children.Add(UiHelpers.CreateSectionHeader("Characters", chars.Count.ToString(), newCharBtn));
        if (chars.Count == 0)
        {
            root.Children.Add(WithBottomMargin(UiHelpers.CreateEmptyPanel("No Characters Yet", "Define each character once to keep appearances consistent across scenes."), 22));
        }
        else
        {
            var wrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 14) };
            foreach (var c in chars) wrap.Children.Add(CharacterLocationWidgets.CreateCharacterCard(controller, c, showProject: false, owner));
            root.Children.Add(wrap);
        }

        // Locations
        var locs = controller.Store.GetLocations(project.Id);
        var newLocBtn = new Button { Content = "+ New Location…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        newLocBtn.Click += (_, _) =>
        {
            var dlg = new LocationEditorDialog(controller.Store, project.Id) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        root.Children.Add(UiHelpers.CreateSectionHeader("Locations", locs.Count.ToString(), newLocBtn));
        if (locs.Count == 0)
        {
            root.Children.Add(WithBottomMargin(UiHelpers.CreateEmptyPanel("No Locations Yet", "Add reusable settings with environment and lighting notes."), 22));
        }
        else
        {
            var wrap = new WrapPanel { Margin = new Thickness(0, 0, 0, 14) };
            foreach (var l in locs) wrap.Children.Add(CharacterLocationWidgets.CreateLocationCard(controller, l, showProject: false, owner));
            root.Children.Add(wrap);
        }

        // Prompts
        var prompts = controller.Store.GetPrompts(project.Id);
        var newPromptBtn = new Button { Content = "+ New Prompt…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        newPromptBtn.Click += (_, _) =>
        {
            var dlg = new NewPromptDialog(controller.Store, project.Id) { Owner = owner };
            if (dlg.ShowDialog() == true && dlg.CreatedPrompt != null) controller.OpenPrompt(dlg.CreatedPrompt.Id);
        };
        root.Children.Add(UiHelpers.CreateSectionHeader("Prompts", prompts.Count.ToString(), newPromptBtn));
        if (prompts.Count == 0)
        {
            root.Children.Add(WithBottomMargin(UiHelpers.CreateEmptyPanel("No Prompts Yet", "Manage image, video, negative and voiceover prompts with version history."), 22));
        }
        else
        {
            var pCard = new Border { Style = UiHelpers.ResourceStyle("CardBorderStyle"), Margin = new Thickness(0, 0, 0, 22) };
            var pList = new StackPanel();
            foreach (var p in prompts.Take(6))
            {
                var rowBtn = new Button
                {
                    HorizontalContentAlignment = HorizontalAlignment.Stretch,
                    Background = Brushes.Transparent,
                    BorderThickness = new Thickness(0),
                    Padding = new Thickness(12, 9, 12, 9),
                    Cursor = System.Windows.Input.Cursors.Hand
                };
                var dp = new DockPanel();
                var charsCount = new TextBlock { Text = $"{p.Text.Length} chars", FontSize = 11, Foreground = UiHelpers.ResourceBrush("TertiaryTextBrush") };
                DockPanel.SetDock(charsCount, Dock.Right);
                dp.Children.Add(charsCount);
                dp.Children.Add(new TextBlock { Text = $"[{p.Type.ToTitle()}] {p.Title}", FontWeight = FontWeights.Medium, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush") });
                rowBtn.Content = dp;
                rowBtn.Click += (_, _) => controller.OpenPrompt(p.Id);
                pList.Children.Add(rowBtn);
            }
            pCard.Child = pList;
            root.Children.Add(pCard);
        }

        // Assets
        var assets = controller.Store.GetAssets(project.Id);
        var importBtn = new Button { Content = "+ Import Files…", Style = UiHelpers.ResourceStyle("SecondaryButtonStyle") };
        importBtn.Click += (_, _) =>
        {
            var dlg = new AssetImportDialog(controller.Store, project.Id) { Owner = owner };
            if (dlg.ShowDialog() == true) controller.NotifyDataChanged();
        };
        root.Children.Add(UiHelpers.CreateSectionHeader("Assets", assets.Count.ToString(), importBtn));
        if (assets.Count == 0)
        {
            root.Children.Add(UiHelpers.CreateEmptyPanel("No Linked Assets Yet", "Import images, videos or audio files in place without moving or copying originals."));
        }
        else
        {
            var wrap = new WrapPanel();
            foreach (var a in assets) wrap.Children.Add(AssetWidgets.CreateAssetCard(controller, a, showProject: false, owner));
            root.Children.Add(wrap);
        }

        scroll.Content = root;
        Children.Add(scroll);
    }

    private static Border BuildInspector(AppController controller, Project project, Window owner)
    {
        var panel = new Border
        {
            Width = 270,
            Background = UiHelpers.ResourceBrush("SidebarBgBrush"),
            BorderBrush = UiHelpers.ResourceBrush("BorderBrushColor"),
            BorderThickness = new Thickness(1, 0, 0, 0),
            Padding = new Thickness(16)
        };
        var s = new StackPanel();
        s.Children.Add(new TextBlock { Text = "Inspector", FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), Margin = new Thickness(0, 0, 0, 14) });

        s.Children.Add(MetaLabel("Status"));
        var statusCombo = new ComboBox { Margin = new Thickness(0, 0, 0, 12) };
        foreach (ProjectStatus st in Enum.GetValues<ProjectStatus>()) statusCombo.Items.Add(new ComboBoxItem { Content = st.ToTitle(), Tag = st });
        statusCombo.SelectedIndex = (int)project.Status;
        statusCombo.SelectionChanged += (_, _) =>
        {
            if ((statusCombo.SelectedItem as ComboBoxItem)?.Tag is ProjectStatus st && st != project.Status)
            {
                controller.Store.UpdateProjectStatus(project.Id, st);
                controller.NotifyDataChanged();
            }
        };
        s.Children.Add(statusCombo);

        s.Children.Add(MetaLabel("Created"));
        s.Children.Add(MetaValue(project.CreatedAt.LocalDateTime.ToString("g")));
        s.Children.Add(MetaLabel("Modified"));
        s.Children.Add(MetaValue(project.ModifiedAt.LocalDateTime.ToString("g")));

        s.Children.Add(MetaLabel("Cover Image"));
        bool hasCover = !string.IsNullOrWhiteSpace(project.CoverImagePath);
        bool coverMissing = hasCover && !File.Exists(project.CoverImagePath);
        s.Children.Add(MetaValue(!hasCover ? "None" : coverMissing ? $"Missing: {Path.GetFileName(project.CoverImagePath)}" : Path.GetFileName(project.CoverImagePath) ?? ""));

        var coverBtn = new Button
        {
            Content = !hasCover ? "Choose Cover…" : coverMissing ? "Relink Cover…" : "Change Cover…",
            Style = UiHelpers.ResourceStyle("SecondaryButtonStyle"),
            Margin = new Thickness(0, 4, 0, 6)
        };
        coverBtn.Click += (_, _) =>
        {
            var path = FileDialogs.PickSingleImage("Choose Project Cover");
            if (path != null) { controller.Store.SetProjectCover(project.Id, path); controller.NotifyDataChanged(); }
        };
        s.Children.Add(coverBtn);

        if (hasCover)
        {
            var rmCover = new Button { Content = "Remove Cover", Style = UiHelpers.ResourceStyle("DangerButtonStyle"), Margin = new Thickness(0, 0, 0, 14) };
            rmCover.Click += (_, _) => { controller.Store.SetProjectCover(project.Id, null); controller.NotifyDataChanged(); };
            s.Children.Add(rmCover);
        }

        panel.Child = s;
        return panel;
    }

    private static TextBlock MetaLabel(string t) => new() { Text = t, FontSize = 11, FontWeight = FontWeights.SemiBold, Foreground = UiHelpers.ResourceBrush("SecondaryTextBrush"), Margin = new Thickness(0, 0, 0, 2) };
    private static TextBlock MetaValue(string t) => new() { Text = t, FontSize = 12, Foreground = UiHelpers.ResourceBrush("PrimaryTextBrush"), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 0, 10) };

    private static UIElement WithBottomMargin(UIElement el, double bottom)
    {
        if (el is FrameworkElement fe) fe.Margin = new Thickness(0, 0, 0, bottom);
        return el;
    }
}
