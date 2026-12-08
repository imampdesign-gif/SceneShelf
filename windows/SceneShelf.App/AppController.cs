using SceneShelf.Core.Persistence;

namespace SceneShelf.App;

public enum SidebarSection
{
    Dashboard,
    Projects,
    Characters,
    Locations,
    Scenes,
    Assets,
    Prompts,
    Settings
}

/// <summary>
/// Shared navigation and library state for the Windows app.
/// </summary>
public sealed class AppController
{
    public SqliteLibraryStore Store { get; }
    public SidebarSection ActiveSection { get; private set; } = SidebarSection.Dashboard;

    public Guid? SelectedProjectId { get; set; }
    public Guid? SelectedCharacterId { get; set; }
    public Guid? SelectedLocationId { get; set; }
    public Guid? SelectedSceneId { get; set; }
    public Guid? SelectedPromptId { get; set; }
    public Guid? SelectedAssetId { get; set; }

    public event Action? StateChanged;

    public AppController(SqliteLibraryStore store)
    {
        Store = store;
    }

    public void NavigateTo(SidebarSection section)
    {
        ActiveSection = section;
        StateChanged?.Invoke();
    }

    public void OpenProject(Guid projectId)
    {
        SelectedProjectId = projectId;
        ActiveSection = SidebarSection.Projects;
        StateChanged?.Invoke();
    }

    public void OpenCharacter(Guid characterId)
    {
        SelectedCharacterId = characterId;
        ActiveSection = SidebarSection.Characters;
        StateChanged?.Invoke();
    }

    public void OpenLocation(Guid locationId)
    {
        SelectedLocationId = locationId;
        ActiveSection = SidebarSection.Locations;
        StateChanged?.Invoke();
    }

    public void OpenScene(Guid sceneId)
    {
        SelectedSceneId = sceneId;
        ActiveSection = SidebarSection.Scenes;
        StateChanged?.Invoke();
    }

    public void OpenPrompt(Guid promptId)
    {
        SelectedPromptId = promptId;
        ActiveSection = SidebarSection.Prompts;
        StateChanged?.Invoke();
    }

    public void OpenAsset(Guid assetId)
    {
        SelectedAssetId = assetId;
        ActiveSection = SidebarSection.Assets;
        StateChanged?.Invoke();
    }

    public void NotifyDataChanged() => StateChanged?.Invoke();
}
