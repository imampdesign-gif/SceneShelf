namespace SceneShelf.Core.Models;

public sealed class Project
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Name { get; set; } = "";
    public string Summary { get; set; } = "";
    public ProjectStatus Status { get; set; } = ProjectStatus.Planning;
    public string? CoverImagePath { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset ModifiedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class ProjectStats
{
    public Project Project { get; init; } = new();
    public int SceneCount { get; init; }
    public int CharacterCount { get; init; }
    public int LocationCount { get; init; }
    public int PromptCount { get; init; }
    public int AssetCount { get; init; }
}

public sealed class StoryCharacter
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ProjectId { get; set; }
    public string Name { get; set; } = "";
    public string Appearance { get; set; } = "";
    public string Clothing { get; set; } = "";
    public string Notes { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset ModifiedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class StoryLocation
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ProjectId { get; set; }
    public string Name { get; set; } = "";
    public string Summary { get; set; } = "";
    public string Environment { get; set; } = "";
    public string Lighting { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset ModifiedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class StoryScene
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ProjectId { get; set; }
    public int OrderIndex { get; set; }
    public int SceneNumber => OrderIndex + 1;
    public string Title { get; set; } = "";
    public string Summary { get; set; } = "";
    public string Action { get; set; } = "";
    public double DurationSeconds { get; set; }
    public SceneStatus Status { get; set; } = SceneStatus.Draft;
    public Guid? LocationId { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset ModifiedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class Prompt
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ProjectId { get; set; }
    public Guid? SceneId { get; set; }
    public string Title { get; set; } = "";
    public PromptType Type { get; set; } = PromptType.Image;
    public string Text { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset ModifiedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class PromptVersion
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid PromptId { get; set; }
    public int VersionNumber { get; set; }
    public string Text { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class Asset
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ProjectId { get; set; }
    public string FileName { get; set; } = "";
    public string FileExtension { get; set; } = "";
    public AssetKind Kind { get; set; } = AssetKind.Image;
    public long FileSize { get; set; }
    public string LastKnownPath { get; set; } = "";
    public bool IsMissing { get; set; }
    public DateTimeOffset? LastVerifiedAt { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed record LibrarySummary(
    int ProjectCount,
    int SceneCount,
    int CharacterCount,
    int LocationCount,
    int PromptCount,
    int AssetCount);

public sealed record AssetVerificationReport(
    int CheckedCount,
    int AvailableCount,
    int MissingCount);

public sealed record AssetConnections(
    IReadOnlyList<StoryScene> ReferenceScenes,
    IReadOnlyList<StoryScene> GeneratedScenes,
    IReadOnlyList<StoryCharacter> Characters,
    IReadOnlyList<StoryLocation> Locations);
