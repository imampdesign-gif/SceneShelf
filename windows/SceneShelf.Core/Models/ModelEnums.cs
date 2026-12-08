using System.Text.Json.Serialization;

namespace SceneShelf.Core.Models;

public enum ProjectStatus
{
    [JsonPropertyName("planning")] Planning,
    [JsonPropertyName("inProgress")] InProgress,
    [JsonPropertyName("completed")] Completed,
    [JsonPropertyName("archived")] Archived
}

public enum SceneStatus
{
    [JsonPropertyName("draft")] Draft,
    [JsonPropertyName("ready")] Ready,
    [JsonPropertyName("generated")] Generated,
    [JsonPropertyName("approved")] Approved
}

public enum PromptType
{
    [JsonPropertyName("image")] Image,
    [JsonPropertyName("video")] Video,
    [JsonPropertyName("negative")] Negative,
    [JsonPropertyName("voiceover")] Voiceover
}

public enum AssetKind
{
    [JsonPropertyName("image")] Image,
    [JsonPropertyName("video")] Video,
    [JsonPropertyName("audio")] Audio
}

public enum SceneAssetRole
{
    Reference,
    Generated
}

public static class EnumDisplayExtensions
{
    public static string ToTitle(this ProjectStatus status) => status switch
    {
        ProjectStatus.Planning => "Planning",
        ProjectStatus.InProgress => "In Progress",
        ProjectStatus.Completed => "Completed",
        ProjectStatus.Archived => "Archived",
        _ => "Planning"
    };

    public static string ToTitle(this SceneStatus status) => status switch
    {
        SceneStatus.Draft => "Draft",
        SceneStatus.Ready => "Ready",
        SceneStatus.Generated => "Generated",
        SceneStatus.Approved => "Approved",
        _ => "Draft"
    };

    public static string ToTitle(this PromptType type) => type switch
    {
        PromptType.Image => "Image Prompt",
        PromptType.Video => "Video Prompt",
        PromptType.Negative => "Negative Prompt",
        PromptType.Voiceover => "Voiceover",
        _ => "Image Prompt"
    };

    public static string ToTitle(this AssetKind kind) => kind switch
    {
        AssetKind.Image => "Image",
        AssetKind.Video => "Video",
        AssetKind.Audio => "Audio",
        _ => "Image"
    };
}
