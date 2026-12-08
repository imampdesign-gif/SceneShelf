using System.Text.Json;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;

namespace SceneShelf.Core.Services;

public sealed record ProjectImportResult(
    Project Project,
    int TotalAssetCount,
    int MissingAssetCount);

/// <summary>
/// Imports a SceneShelf ProjectExportPayload JSON file (created on macOS or Windows)
/// as a new project with fresh IDs and preserved relationships.
/// </summary>
public sealed class ImportService
{
    private readonly SqliteLibraryStore _store;

    public ImportService(SqliteLibraryStore store)
    {
        _store = store;
    }

    public ProjectImportResult ImportFromJsonFile(string filePath)
    {
        var json = File.ReadAllText(filePath);
        return ImportFromJson(json);
    }

    public ProjectImportResult ImportFromJson(string json)
    {
        var payload = JsonSerializer.Deserialize<ProjectExportPayload>(json, ExportService.JsonOptions)
            ?? throw new ValidationException("The selected JSON file could not be parsed as a SceneShelf project.");

        return ImportPayload(payload);
    }

    public ProjectImportResult ImportPayload(ProjectExportPayload payload)
    {
        if (payload.SchemaVersion != 1)
        {
            throw new ValidationException($"Unsupported SceneShelf export schema version: {payload.SchemaVersion}.");
        }
        var rawName = (payload.Project.Name ?? "").Trim();
        if (string.IsNullOrEmpty(rawName))
        {
            throw new ValidationException("The exported JSON file does not contain a valid project name.");
        }

        return _store.ImportProjectPayload(payload);
    }
}
