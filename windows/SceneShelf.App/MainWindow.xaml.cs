using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using SceneShelf.App.Dialogs;
using SceneShelf.App.Helpers;
using SceneShelf.App.Views;

namespace SceneShelf.App;

public partial class MainWindow : Window
{
    private readonly AppController? _controller;

    public MainWindow()
    {
        InitializeComponent();

        if (Application.Current is App { Store: { } store })
        {
            _controller = new AppController(store);
            _controller.StateChanged += Render;
            Render();
        }

        PreviewKeyDown += OnPreviewKeyDown;
    }

    private void OnPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (_controller == null) return;
        if ((Keyboard.Modifiers & ModifierKeys.Control) == 0) return;

        switch (e.Key)
        {
            case Key.N:
                var dlg = new ProjectEditorDialog(_controller.Store) { Owner = this };
                if (dlg.ShowDialog() == true) _controller.NotifyDataChanged();
                e.Handled = true;
                break;
            case Key.D1: _controller.NavigateTo(SidebarSection.Dashboard); e.Handled = true; break;
            case Key.D2: _controller.NavigateTo(SidebarSection.Projects); e.Handled = true; break;
            case Key.D3: _controller.NavigateTo(SidebarSection.Characters); e.Handled = true; break;
            case Key.D4: _controller.NavigateTo(SidebarSection.Locations); e.Handled = true; break;
            case Key.D5: _controller.NavigateTo(SidebarSection.Scenes); e.Handled = true; break;
            case Key.D6: _controller.NavigateTo(SidebarSection.Assets); e.Handled = true; break;
            case Key.D7: _controller.NavigateTo(SidebarSection.Prompts); e.Handled = true; break;
            case Key.D8: _controller.NavigateTo(SidebarSection.Settings); e.Handled = true; break;
        }
    }

    private void Render()
    {
        if (_controller == null) return;
        RenderSidebar();
        RenderWorkspace();
    }

    private void RenderSidebar()
    {
        if (_controller == null) return;
        var summary = _controller.Store.GetLibrarySummary();
        SidebarStack.Children.Clear();

        AddSidebarButton("Dashboard", SidebarSection.Dashboard, null);
        AddSidebarHeader("Library");
        AddSidebarButton("Projects", SidebarSection.Projects, summary.ProjectCount);
        AddSidebarButton("Characters", SidebarSection.Characters, summary.CharacterCount);
        AddSidebarButton("Locations", SidebarSection.Locations, summary.LocationCount);
        AddSidebarButton("Scenes", SidebarSection.Scenes, summary.SceneCount);
        AddSidebarButton("Assets", SidebarSection.Assets, summary.AssetCount);
        AddSidebarButton("Prompts", SidebarSection.Prompts, summary.PromptCount);
        AddSidebarHeader("App");
        AddSidebarButton("Settings", SidebarSection.Settings, null);
    }

    private void AddSidebarHeader(string text)
    {
        SidebarStack.Children.Add(new TextBlock
        {
            Text = text.ToUpperInvariant(),
            FontSize = 10,
            FontWeight = FontWeights.SemiBold,
            Foreground = UiHelpers.ResourceBrush("TertiaryTextBrush"),
            Margin = new Thickness(10, 14, 10, 4)
        });
    }

    private void AddSidebarButton(string title, SidebarSection section, int? badgeCount)
    {
        if (_controller == null) return;
        bool isActive = _controller.ActiveSection == section;

        var row = new DockPanel();
        if (badgeCount is > 0)
        {
            var countText = new TextBlock
            {
                Text = badgeCount.Value.ToString(),
                FontSize = 11,
                FontWeight = FontWeights.SemiBold,
                Foreground = isActive ? UiHelpers.ResourceBrush("AccentTextBrush") : UiHelpers.ResourceBrush("SecondaryTextBrush"),
                VerticalAlignment = VerticalAlignment.Center
            };
            DockPanel.SetDock(countText, Dock.Right);
            row.Children.Add(countText);
        }

        row.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 13,
            FontWeight = isActive ? FontWeights.SemiBold : FontWeights.Medium,
            Foreground = isActive ? UiHelpers.ResourceBrush("AccentTextBrush") : UiHelpers.ResourceBrush("PrimaryTextBrush"),
            VerticalAlignment = VerticalAlignment.Center
        });

        var btn = new Button
        {
            Content = row,
            HorizontalContentAlignment = HorizontalAlignment.Stretch,
            Background = isActive ? UiHelpers.ResourceBrush("AccentBrush") : Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(12, 8, 12, 8),
            Margin = new Thickness(0, 1, 0, 1),
            Cursor = Cursors.Hand
        };
        btn.Template = CreateSidebarButtonTemplate();
        btn.Click += (_, _) => _controller.NavigateTo(section);
        SidebarStack.Children.Add(btn);
    }

    private static ControlTemplate CreateSidebarButtonTemplate()
    {
        var template = new ControlTemplate(typeof(Button));
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(7));
        border.SetBinding(Border.BackgroundProperty, new System.Windows.Data.Binding("Background") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent });
        border.SetBinding(Border.PaddingProperty, new System.Windows.Data.Binding("Padding") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent });
        var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
        border.AppendChild(presenter);
        template.VisualTree = border;
        return template;
    }

    private void RenderWorkspace()
    {
        if (_controller == null) return;
        WorkspaceHost.Content = _controller.ActiveSection switch
        {
            SidebarSection.Dashboard => new DashboardView(_controller, this),
            SidebarSection.Projects => new ProjectsView(_controller, this),
            SidebarSection.Characters => new CharactersView(_controller, this),
            SidebarSection.Locations => new LocationsView(_controller, this),
            SidebarSection.Scenes => new ScenesView(_controller, this),
            SidebarSection.Assets => new AssetsView(_controller, this),
            SidebarSection.Prompts => new PromptsView(_controller, this),
            SidebarSection.Settings => new SettingsView(_controller),
            _ => new DashboardView(_controller, this)
        };
    }
}
