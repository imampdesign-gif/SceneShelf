using System.Windows;
using SceneShelf.App.Themes;
using SceneShelf.Core.Persistence;

namespace SceneShelf.App;

public partial class App : Application
{
    public SqliteLibraryStore? Store { get; private set; }

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        ThemeManager.Apply(ThemeManager.LoadPreference());
        try
        {
            Store = SqliteLibraryStore.OpenDefault();
        }
        catch (Exception ex)
        {
            MessageBox.Show(
                $"SceneShelf couldn't open its local library.\n\n{ex.Message}",
                "Library Unavailable",
                MessageBoxButton.OK,
                MessageBoxImage.Error);
            Shutdown(1);
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        Store?.Dispose();
        base.OnExit(e);
    }
}
