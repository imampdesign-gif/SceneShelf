using System.IO.Compression;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;

namespace SceneShelf.Core.Services;

public enum ExportFormat
{
    Json,
    Markdown,
    Zip
}

public sealed class ProjectExportPayload
{
    public sealed record CoverInfo(
        [property: JsonPropertyName("status")] string Status,
        [property: JsonPropertyName("fileName")] string? FileName,
        [property: JsonPropertyName("lastKnownPath")] string? LastKnownPath);

    public sealed record ProjectInfo(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("name")] string Name,
        [property: JsonPropertyName("summary")] string Summary,
        [property: JsonPropertyName("status")] ProjectStatus Status,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
        [property: JsonPropertyName("modifiedAt")] DateTimeOffset ModifiedAt,
        [property: JsonPropertyName("coverImage")] CoverInfo CoverImage);

    public sealed record CharacterExport(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("name")] string Name,
        [property: JsonPropertyName("appearance")] string Appearance,
        [property: JsonPropertyName("clothing")] string Clothing,
        [property: JsonPropertyName("notes")] string Notes,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
        [property: JsonPropertyName("modifiedAt")] DateTimeOffset ModifiedAt,
        [property: JsonPropertyName("referenceAssetIDs")] IReadOnlyList<Guid> ReferenceAssetIds,
        [property: JsonPropertyName("linkedSceneIDs")] IReadOnlyList<Guid> LinkedSceneIds);

    public sealed record LocationExport(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("name")] string Name,
        [property: JsonPropertyName("summary")] string Summary,
        [property: JsonPropertyName("environment")] string Environment,
        [property: JsonPropertyName("lighting")] string Lighting,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
        [property: JsonPropertyName("modifiedAt")] DateTimeOffset ModifiedAt,
        [property: JsonPropertyName("referenceAssetIDs")] IReadOnlyList<Guid> ReferenceAssetIds,
        [property: JsonPropertyName("linkedSceneIDs")] IReadOnlyList<Guid> LinkedSceneIds);

    public sealed record SceneExport(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("sceneNumber")] int SceneNumber,
        [property: JsonPropertyName("orderIndex")] int OrderIndex,
        [property: JsonPropertyName("title")] string Title,
        [property: JsonPropertyName("summary")] string Summary,
        [property: JsonPropertyName("action")] string Action,
        [property: JsonPropertyName("durationSeconds")] double DurationSeconds,
        [property: JsonPropertyName("status")] SceneStatus Status,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
        [property: JsonPropertyName("modifiedAt")] DateTimeOffset ModifiedAt,
        [property: JsonPropertyName("characterIDs")] IReadOnlyList<Guid> CharacterIds,
        [property: JsonPropertyName("locationID")] Guid? LocationId,
        [property: JsonPropertyName("promptIDs")] IReadOnlyList<Guid> PromptIds,
        [property: JsonPropertyName("referenceAssetIDs")] IReadOnlyList<Guid> ReferenceAssetIds,
        [property: JsonPropertyName("generatedAssetIDs")] IReadOnlyList<Guid> GeneratedAssetIds);

    public sealed record PromptVersionExport(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("versionNumber")] int VersionNumber,
        [property: JsonPropertyName("text")] string Text,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt);

    public sealed record PromptExport(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("title")] string Title,
        [property: JsonPropertyName("type")] PromptType Type,
        [property: JsonPropertyName("text")] string Text,
        [property: JsonPropertyName("sceneID")] Guid? SceneId,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
        [property: JsonPropertyName("modifiedAt")] DateTimeOffset ModifiedAt,
        [property: JsonPropertyName("versions")] IReadOnlyList<PromptVersionExport> Versions);

    public sealed record AssetExport(
        [property: JsonPropertyName("id")] Guid Id,
        [property: JsonPropertyName("fileName")] string FileName,
        [property: JsonPropertyName("fileExtension")] string FileExtension,
        [property: JsonPropertyName("kind")] AssetKind Kind,
        [property: JsonPropertyName("fileSize")] long FileSize,
        [property: JsonPropertyName("lastKnownPath")] string LastKnownPath,
        [property: JsonPropertyName("isMissing")] bool IsMissing,
        [property: JsonPropertyName("availability")] string Availability,
        [property: JsonPropertyName("lastVerifiedAt")] DateTimeOffset? LastVerifiedAt,
        [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
        [property: JsonPropertyName("referencedBySceneIDs")] IReadOnlyList<Guid> ReferencedBySceneIds,
        [property: JsonPropertyName("generatedForSceneIDs")] IReadOnlyList<Guid> GeneratedForSceneIds,
        [property: JsonPropertyName("referencedByCharacterIDs")] IReadOnlyList<Guid> ReferencedByCharacterIds,
        [property: JsonPropertyName("referencedByLocationIDs")] IReadOnlyList<Guid> ReferencedByLocationIds);

    public sealed record MissingFileEntry(
        [property: JsonPropertyName("assetID")] Guid AssetId,
        [property: JsonPropertyName("fileName")] string FileName,
        [property: JsonPropertyName("kind")] AssetKind Kind,
        [property: JsonPropertyName("lastKnownPath")] string LastKnownPath,
        [property: JsonPropertyName("usedBy")] IReadOnlyList<string> UsedBy);

    public sealed record MissingFilesSummary(
        [property: JsonPropertyName("totalAssetReferences")] int TotalAssetReferences,
        [property: JsonPropertyName("availableCount")] int AvailableCount,
        [property: JsonPropertyName("missingCount")] int MissingCount,
        [property: JsonPropertyName("coverImageMissing")] bool CoverImageMissing,
        [property: JsonPropertyName("includesOriginalMediaFiles")] bool IncludesOriginalMediaFiles,
        [property: JsonPropertyName("missingAssets")] IReadOnlyList<MissingFileEntry> MissingAssets);

    [JsonPropertyName("schemaVersion")] public int SchemaVersion { get; init; } = 1;
    [JsonPropertyName("exportedAt")] public DateTimeOffset ExportedAt { get; init; }
    [JsonPropertyName("appVersion")] public string AppVersion { get; init; } = "1.0.0 (Windows)";
    [JsonPropertyName("mediaStorageNotice")] public string MediaStorageNotice { get; init; } = ExportService.MediaStorageNotice;
    [JsonPropertyName("project")] public required ProjectInfo Project { get; init; }
    [JsonPropertyName("characters")] public required IReadOnlyList<CharacterExport> Characters { get; init; }
    [JsonPropertyName("locations")] public required IReadOnlyList<LocationExport> Locations { get; init; }
    [JsonPropertyName("scenes")] public required IReadOnlyList<SceneExport> Scenes { get; init; }
    [JsonPropertyName("prompts")] public required IReadOnlyList<PromptExport> Prompts { get; init; }
    [JsonPropertyName("assets")] public required IReadOnlyList<AssetExport> Assets { get; init; }
    [JsonPropertyName("missingFilesSummary")] public required MissingFilesSummary MissingSummary { get; init; }
}

/// <summary>
/// Builds and writes JSON, Markdown and ZIP project exports compatible with macOS SceneShelf.
/// Never moves, modifies or silently claims to include original media files.
/// </summary>
public sealed class ExportService
{
    public const string MediaStorageNotice =
        "SceneShelf stores file references only. Original media files remain in their original locations on disk and are NOT included in this export.";

    public static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter(JsonNamingPolicy.CamelCase) }
    };

    private readonly SqliteLibraryStore _store;

    public ExportService(SqliteLibraryStore store)
    {
        _store = store;
    }

    public ProjectExportPayload BuildPayload(Guid projectId, DateTimeOffset? exportedAt = null)
    {
        var project = _store.GetProject(projectId) ?? throw new InvalidOperationException("Project not found.");
        _store.VerifyAssets(projectId);

        var coverInfo = ResolveCoverInfo(project.CoverImagePath);
        var characters = _store.GetCharacters(projectId);
        var locations = _store.GetLocations(projectId);
        var scenes = _store.GetScenes(projectId);
        var prompts = _store.GetPrompts(projectId)
            .OrderBy(p => p.Title, StringComparer.OrdinalIgnoreCase)
            .ThenBy(p => p.CreatedAt)
            .ToList();
        var assets = _store.GetAssets(projectId)
            .OrderBy(a => a.FileName, StringComparer.OrdinalIgnoreCase)
            .ToList();

        var sceneOrder = scenes.ToDictionary(s => s.Id, s => s.OrderIndex);

        var charExports = characters.Select(c => new ProjectExportPayload.CharacterExport(
            c.Id, c.Name, c.Appearance, c.Clothing, c.Notes, c.CreatedAt, c.ModifiedAt,
            _store.GetAssetsForCharacter(c.Id).Select(a => a.Id).ToList(),
            _store.GetScenesForCharacter(c.Id).OrderBy(s => sceneOrder.GetValueOrDefault(s.Id, int.MaxValue)).Select(s => s.Id).ToList()
        )).ToList();

        var locExports = locations.Select(l => new ProjectExportPayload.LocationExport(
            l.Id, l.Name, l.Summary, l.Environment, l.Lighting, l.CreatedAt, l.ModifiedAt,
            _store.GetAssetsForLocation(l.Id).Select(a => a.Id).ToList(),
            _store.GetScenesForLocation(l.Id).OrderBy(s => sceneOrder.GetValueOrDefault(s.Id, int.MaxValue)).Select(s => s.Id).ToList()
        )).ToList();

        var sceneExports = scenes.Select(s => new ProjectExportPayload.SceneExport(
            s.Id, s.SceneNumber, s.OrderIndex, s.Title, s.Summary, s.Action, s.DurationSeconds, s.Status, s.CreatedAt, s.ModifiedAt,
            _store.GetCharactersForScene(s.Id).Select(c => c.Id).ToList(),
            s.LocationId,
            prompts.Where(p => p.SceneId == s.Id).OrderBy(p => p.Type.ToString()).Select(p => p.Id).ToList(),
            _store.GetAssetsForScene(s.Id, SceneAssetRole.Reference).Select(a => a.Id).ToList(),
            _store.GetAssetsForScene(s.Id, SceneAssetRole.Generated).Select(a => a.Id).ToList()
        )).ToList();

        var promptExports = prompts.Select(p => new ProjectExportPayload.PromptExport(
            p.Id, p.Title, p.Type, p.Text, p.SceneId, p.CreatedAt, p.ModifiedAt,
            _store.GetPromptVersions(p.Id)
                .OrderBy(v => v.VersionNumber)
                .Select(v => new ProjectExportPayload.PromptVersionExport(v.Id, v.VersionNumber, v.Text, v.CreatedAt))
                .ToList()
        )).ToList();

        var assetExports = new List<ProjectExportPayload.AssetExport>();
        var missingEntries = new List<ProjectExportPayload.MissingFileEntry>();

        foreach (var a in assets)
        {
            var conn = _store.GetAssetConnections(a.Id);
            assetExports.Add(new ProjectExportPayload.AssetExport(
                a.Id, a.FileName, a.FileExtension, a.Kind, a.FileSize, a.LastKnownPath,
                a.IsMissing, a.IsMissing ? "missing" : "available", a.LastVerifiedAt, a.CreatedAt,
                conn.ReferenceScenes.Select(s => s.Id).ToList(),
                conn.GeneratedScenes.Select(s => s.Id).ToList(),
                conn.Characters.Select(c => c.Id).ToList(),
                conn.Locations.Select(l => l.Id).ToList()
            ));

            if (a.IsMissing)
            {
                var usedBy = new List<string>();
                usedBy.AddRange(conn.ReferenceScenes.Select(s => $"Scene {s.SceneNumber} (Ref)"));
                usedBy.AddRange(conn.GeneratedScenes.Select(s => $"Scene {s.SceneNumber} (Generated)"));
                usedBy.AddRange(conn.Characters.Select(c => $"Character: {c.Name}"));
                usedBy.AddRange(conn.Locations.Select(l => $"Location: {l.Name}"));

                missingEntries.Add(new ProjectExportPayload.MissingFileEntry(
                    a.Id, a.FileName, a.Kind, a.LastKnownPath, usedBy));
            }
        }

        var missingSummary = new ProjectExportPayload.MissingFilesSummary(
            TotalAssetReferences: assets.Count,
            AvailableCount: assets.Count - missingEntries.Count,
            MissingCount: missingEntries.Count,
            CoverImageMissing: coverInfo.Status == "missing",
            IncludesOriginalMediaFiles: false,
            MissingAssets: missingEntries
        );

        return new ProjectExportPayload
        {
            ExportedAt = exportedAt ?? DateTimeOffset.UtcNow,
            Project = new ProjectExportPayload.ProjectInfo(
                project.Id, project.Name, project.Summary, project.Status, project.CreatedAt, project.ModifiedAt, coverInfo),
            Characters = charExports,
            Locations = locExports,
            Scenes = sceneExports,
            Prompts = promptExports,
            Assets = assetExports,
            MissingSummary = missingSummary
        };
    }

    public string EncodeJson(ProjectExportPayload payload) => JsonSerializer.Serialize(payload, JsonOptions);

    public string RenderMarkdown(ProjectExportPayload payload)
    {
        var assetsById = payload.Assets.ToDictionary(a => a.Id);
        var charsById = payload.Characters.ToDictionary(c => c.Id);
        var locsById = payload.Locations.ToDictionary(l => l.Id);
        var promptsById = payload.Prompts.ToDictionary(p => p.Id);
        var scenesById = payload.Scenes.ToDictionary(s => s.Id);

        var sb = new StringBuilder();
        sb.AppendLine($"# {payload.Project.Name}");
        sb.AppendLine();
        sb.AppendLine($"- **Status:** {payload.Project.Status.ToTitle()}");
        sb.AppendLine($"- **Created:** {payload.Project.CreatedAt:O}");
        sb.AppendLine($"- **Last Modified:** {payload.Project.ModifiedAt:O}");
        sb.AppendLine($"- **Exported:** {payload.ExportedAt:O}");
        sb.AppendLine();
        sb.AppendLine($"> **Media Reference Notice:** {payload.MediaStorageNotice}");
        sb.AppendLine();

        if (!string.IsNullOrEmpty(payload.Project.Summary))
        {
            sb.AppendLine("## Description");
            sb.AppendLine();
            sb.AppendLine(payload.Project.Summary);
            sb.AppendLine();
        }

        sb.AppendLine("## Asset Availability & Missing Files");
        sb.AppendLine();
        sb.AppendLine($"- **Total Asset References:** {payload.MissingSummary.TotalAssetReferences}");
        sb.AppendLine($"- **Available:** {payload.MissingSummary.AvailableCount}");
        sb.AppendLine($"- **Missing / Unavailable:** {payload.MissingSummary.MissingCount}");
        sb.AppendLine("- **Original Media Included in Export:** No");
        if (payload.Project.CoverImage.Status == "missing")
        {
            sb.AppendLine($"- **Project Cover Image:** MISSING (`{payload.Project.CoverImage.FileName ?? "Cover Image"}` — {payload.Project.CoverImage.LastKnownPath})");
        }
        sb.AppendLine();

        foreach (var m in payload.MissingSummary.MissingAssets)
        {
            var usage = m.UsedBy.Count == 0 ? "Unlinked" : string.Join(", ", m.UsedBy);
            sb.AppendLine($"- **MISSING:** `{m.FileName}` ({m.Kind.ToTitle()}) — Last path: `{m.LastKnownPath}` — Used by: {usage}");
        }
        if (payload.MissingSummary.MissingAssets.Count > 0) sb.AppendLine();

        sb.AppendLine($"## Characters ({payload.Characters.Count})");
        sb.AppendLine();
        if (payload.Characters.Count == 0)
        {
            sb.AppendLine("_No characters defined._");
            sb.AppendLine();
        }
        else
        {
            foreach (var c in payload.Characters)
            {
                sb.AppendLine($"### {c.Name}");
                sb.AppendLine();
                if (!string.IsNullOrEmpty(c.Appearance)) sb.AppendLine($"- **Physical Appearance:** {c.Appearance}");
                if (!string.IsNullOrEmpty(c.Clothing)) sb.AppendLine($"- **Clothing:** {c.Clothing}");
                if (!string.IsNullOrEmpty(c.Notes)) sb.AppendLine($"- **Notes:** {c.Notes}");
                var linked = c.LinkedSceneIds.Where(scenesById.ContainsKey).Select(id => $"Scene {scenesById[id].SceneNumber}: {scenesById[id].Title}").ToList();
                if (linked.Count > 0) sb.AppendLine($"- **Linked Scenes:** {string.Join(", ", linked)}");
                var refs = c.ReferenceAssetIds.Where(assetsById.ContainsKey).Select(id => FormatAssetRef(assetsById[id])).ToList();
                if (refs.Count > 0) sb.AppendLine($"- **Reference Images:** {string.Join(", ", refs)}");
                sb.AppendLine();
            }
        }

        sb.AppendLine($"## Locations ({payload.Locations.Count})");
        sb.AppendLine();
        if (payload.Locations.Count == 0)
        {
            sb.AppendLine("_No locations defined._");
            sb.AppendLine();
        }
        else
        {
            foreach (var l in payload.Locations)
            {
                sb.AppendLine($"### {l.Name}");
                sb.AppendLine();
                if (!string.IsNullOrEmpty(l.Summary)) sb.AppendLine($"- **Description:** {l.Summary}");
                if (!string.IsNullOrEmpty(l.Environment)) sb.AppendLine($"- **Environment:** {l.Environment}");
                if (!string.IsNullOrEmpty(l.Lighting)) sb.AppendLine($"- **Lighting & Atmosphere:** {l.Lighting}");
                var linked = l.LinkedSceneIds.Where(scenesById.ContainsKey).Select(id => $"Scene {scenesById[id].SceneNumber}: {scenesById[id].Title}").ToList();
                if (linked.Count > 0) sb.AppendLine($"- **Linked Scenes:** {string.Join(", ", linked)}");
                var refs = l.ReferenceAssetIds.Where(assetsById.ContainsKey).Select(id => FormatAssetRef(assetsById[id])).ToList();
                if (refs.Count > 0) sb.AppendLine($"- **Reference Images:** {string.Join(", ", refs)}");
                sb.AppendLine();
            }
        }

        sb.AppendLine($"## Scenes ({payload.Scenes.Count})");
        sb.AppendLine();
        if (payload.Scenes.Count == 0)
        {
            sb.AppendLine("_No scenes defined._");
            sb.AppendLine();
        }
        else
        {
            foreach (var s in payload.Scenes)
            {
                sb.AppendLine($"### Scene {s.SceneNumber}: {s.Title}");
                sb.AppendLine();
                sb.AppendLine($"- **Status:** {s.Status.ToTitle()}");
                if (s.DurationSeconds > 0) sb.AppendLine($"- **Duration:** {DisplayHelpers.FormatDuration(s.DurationSeconds)}");
                if (s.LocationId is { } lid && locsById.TryGetValue(lid, out var loc)) sb.AppendLine($"- **Location:** {loc.Name}");
                var charNames = s.CharacterIds.Where(charsById.ContainsKey).Select(id => charsById[id].Name).ToList();
                if (charNames.Count > 0) sb.AppendLine($"- **Characters:** {string.Join(", ", charNames)}");
                if (!string.IsNullOrEmpty(s.Summary)) sb.AppendLine($"- **Description:** {s.Summary}");
                if (!string.IsNullOrEmpty(s.Action)) sb.AppendLine($"- **Action / Movement:** {s.Action}");

                foreach (var pid in s.PromptIds)
                {
                    if (promptsById.TryGetValue(pid, out var p) && !string.IsNullOrEmpty(p.Text))
                    {
                        sb.AppendLine($"- **{p.Type.ToTitle()}:**");
                        sb.AppendLine();
                        sb.AppendLine("```text");
                        sb.AppendLine(p.Text);
                        sb.AppendLine("```");
                    }
                }

                var refLabels = s.ReferenceAssetIds.Where(assetsById.ContainsKey).Select(id => FormatAssetRef(assetsById[id])).ToList();
                if (refLabels.Count > 0) sb.AppendLine($"- **Reference Assets:** {string.Join(", ", refLabels)}");
                var genLabels = s.GeneratedAssetIds.Where(assetsById.ContainsKey).Select(id => FormatAssetRef(assetsById[id])).ToList();
                if (genLabels.Count > 0) sb.AppendLine($"- **Generated Assets:** {string.Join(", ", genLabels)}");
                sb.AppendLine();
            }
        }

        var widePrompts = payload.Prompts.Where(p => p.SceneId == null).ToList();
        if (widePrompts.Count > 0)
        {
            sb.AppendLine($"## Project-Wide Prompts ({widePrompts.Count})");
            sb.AppendLine();
            foreach (var p in widePrompts)
            {
                sb.AppendLine($"### {p.Title} ({p.Type.ToTitle()})");
                sb.AppendLine();
                if (!string.IsNullOrEmpty(p.Text))
                {
                    sb.AppendLine("```text");
                    sb.AppendLine(p.Text);
                    sb.AppendLine("```");
                    sb.AppendLine();
                }
            }
        }

        sb.AppendLine($"## Asset References Inventory ({payload.Assets.Count})");
        sb.AppendLine();
        if (payload.Assets.Count == 0)
        {
            sb.AppendLine("_No asset references linked._");
        }
        else
        {
            foreach (var a in payload.Assets)
            {
                var status = a.IsMissing ? "MISSING" : "Available";
                sb.AppendLine($"- `{a.FileName}` ({a.Kind.ToTitle()}, {DisplayHelpers.FormatFileSize(a.FileSize)}, **{status}**) — `{a.LastKnownPath}`");
            }
        }

        return sb.ToString();
    }

    public string RenderAssetReport(ProjectExportPayload payload)
    {
        var sb = new StringBuilder();
        sb.AppendLine($"# Asset References Report — {payload.Project.Name}");
        sb.AppendLine();
        sb.AppendLine($"> {payload.MediaStorageNotice}");
        sb.AppendLine();
        sb.AppendLine($"- **Exported:** {payload.ExportedAt:O}");
        sb.AppendLine($"- **Total References:** {payload.MissingSummary.TotalAssetReferences}");
        sb.AppendLine($"- **Available:** {payload.MissingSummary.AvailableCount}");
        sb.AppendLine($"- **Missing / Unavailable:** {payload.MissingSummary.MissingCount}");
        sb.AppendLine("- **Original Media Included:** No");
        sb.AppendLine();

        if (payload.Project.CoverImage.Status == "missing")
        {
            sb.AppendLine("## Missing Project Cover");
            sb.AppendLine();
            sb.AppendLine($"- File: `{payload.Project.CoverImage.FileName ?? "Unknown"}`");
            sb.AppendLine($"- Last Path: `{payload.Project.CoverImage.LastKnownPath ?? "Unknown"}`");
            sb.AppendLine();
        }

        if (payload.MissingSummary.MissingAssets.Count > 0)
        {
            sb.AppendLine("## Missing or Unavailable Files");
            sb.AppendLine();
            foreach (var entry in payload.MissingSummary.MissingAssets)
            {
                var used = entry.UsedBy.Count == 0 ? "Unlinked" : string.Join(", ", entry.UsedBy);
                sb.AppendLine($"- `{entry.FileName}` ({entry.Kind.ToTitle()}) — Last known path: `{entry.LastKnownPath}` — Used by: {used}");
            }
            sb.AppendLine();
        }

        sb.AppendLine("## All Referenced Files");
        sb.AppendLine();
        if (payload.Assets.Count == 0)
        {
            sb.AppendLine("_No asset references in this project._");
        }
        else
        {
            foreach (var a in payload.Assets)
            {
                var state = a.IsMissing ? "MISSING" : "Available";
                sb.AppendLine($"- [{state}] `{a.FileName}` ({a.Kind.ToTitle()}, {DisplayHelpers.FormatFileSize(a.FileSize)}) — `{a.LastKnownPath}`");
            }
        }
        return sb.ToString();
    }

    public ProjectExportPayload ExportProject(Guid projectId, ExportFormat format, string destinationPath)
    {
        var payload = BuildPayload(projectId);

        switch (format)
        {
            case ExportFormat.Json:
                File.WriteAllText(destinationPath, EncodeJson(payload), Encoding.UTF8);
                break;

            case ExportFormat.Markdown:
                File.WriteAllText(destinationPath, RenderMarkdown(payload), Encoding.UTF8);
                break;

            case ExportFormat.Zip:
                WriteZipPackage(payload, destinationPath);
                break;
        }

        return payload;
    }

    private void WriteZipPackage(ProjectExportPayload payload, string destinationPath)
    {
        var tempDir = Path.Combine(Path.GetTempPath(), $"SceneShelfExport-{Guid.NewGuid():N}");
        var folderName = SanitizedFileName(payload.Project.Name);
        var packageDir = Path.Combine(tempDir, folderName);
        Directory.CreateDirectory(packageDir);

        try
        {
            File.WriteAllText(Path.Combine(packageDir, "project.json"), EncodeJson(payload), Encoding.UTF8);
            File.WriteAllText(Path.Combine(packageDir, "project.md"), RenderMarkdown(payload), Encoding.UTF8);
            File.WriteAllText(Path.Combine(packageDir, "asset-references-report.md"), RenderAssetReport(payload), Encoding.UTF8);

            if (File.Exists(destinationPath))
            {
                File.Delete(destinationPath);
            }
            ZipFile.CreateFromDirectory(tempDir, destinationPath, CompressionLevel.Optimal, includeBaseDirectory: false);
        }
        finally
        {
            try { Directory.Delete(tempDir, recursive: true); } catch { /* best-effort cleanup */ }
        }
    }

    private static ProjectExportPayload.CoverInfo ResolveCoverInfo(string? path)
    {
        if (string.IsNullOrWhiteSpace(path))
        {
            return new ProjectExportPayload.CoverInfo("none", null, null);
        }
        bool exists = File.Exists(path);
        return new ProjectExportPayload.CoverInfo(
            exists ? "available" : "missing",
            Path.GetFileName(path),
            path
        );
    }

    private static string FormatAssetRef(ProjectExportPayload.AssetExport a) =>
        a.IsMissing ? $"`{a.FileName}` [MISSING]" : $"`{a.FileName}`";

    public static string SanitizedFileName(string raw)
    {
        var invalid = Path.GetInvalidFileNameChars();
        var cleaned = new string((raw ?? "").Select(c => invalid.Contains(c) ? '-' : c).ToArray()).Trim();
        return string.IsNullOrEmpty(cleaned) ? "SceneShelf-Project" : cleaned;
    }
}
