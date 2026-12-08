using System.Globalization;
using Microsoft.Data.Sqlite;
using SceneShelf.Core.Models;
using SceneShelf.Core.Services;

namespace SceneShelf.Core.Persistence;

public sealed class ValidationException : Exception
{
    public ValidationException(string message) : base(message) { }
}

/// <summary>
/// Local SQLite repository backing SceneShelf for Windows.
/// Enforces foreign-key cascade/set-null rules and never moves, renames,
/// modifies or copies original media files on disk.
/// </summary>
public sealed class SqliteLibraryStore : IDisposable
{
    private readonly SqliteConnection _connection;

    public string DatabasePath { get; }

    public static string DefaultDirectory =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SceneShelf");

    public static string DefaultDatabasePath => Path.Combine(DefaultDirectory, "SceneShelf.db");

    public static string DefaultThumbnailCacheDirectory => Path.Combine(DefaultDirectory, "Thumbnails");

    public SqliteLibraryStore(string databasePath)
    {
        DatabasePath = databasePath;
        if (databasePath != ":memory:")
        {
            var dir = Path.GetDirectoryName(databasePath);
            if (!string.IsNullOrWhiteSpace(dir))
            {
                Directory.CreateDirectory(dir);
            }
        }

        _connection = new SqliteConnection($"Data Source={databasePath}");
        _connection.Open();
        InitializeSchema();
    }

    public static SqliteLibraryStore OpenDefault() => new(DefaultDatabasePath);

    public static SqliteLibraryStore OpenInMemory() => new(":memory:");

    private void InitializeSchema()
    {
        ExecuteNonQuery("PRAGMA foreign_keys = ON;");
        if (DatabasePath != ":memory:")
        {
            ExecuteNonQuery("PRAGMA journal_mode = WAL;");
        }

        ExecuteNonQuery("""
            CREATE TABLE IF NOT EXISTS projects (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                summary TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'planning',
                cover_image_path TEXT NULL,
                created_at TEXT NOT NULL,
                modified_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS characters (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                name TEXT NOT NULL,
                appearance TEXT NOT NULL DEFAULT '',
                clothing TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                modified_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS locations (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                name TEXT NOT NULL,
                summary TEXT NOT NULL DEFAULT '',
                environment TEXT NOT NULL DEFAULT '',
                lighting TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                modified_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS scenes (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                order_index INTEGER NOT NULL DEFAULT 0,
                title TEXT NOT NULL,
                summary TEXT NOT NULL DEFAULT '',
                action TEXT NOT NULL DEFAULT '',
                duration_seconds REAL NOT NULL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'draft',
                location_id TEXT NULL REFERENCES locations(id) ON DELETE SET NULL,
                created_at TEXT NOT NULL,
                modified_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS prompts (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                scene_id TEXT NULL REFERENCES scenes(id) ON DELETE SET NULL,
                title TEXT NOT NULL,
                type TEXT NOT NULL DEFAULT 'image',
                text TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                modified_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS prompt_versions (
                id TEXT PRIMARY KEY,
                prompt_id TEXT NOT NULL REFERENCES prompts(id) ON DELETE CASCADE,
                version_number INTEGER NOT NULL,
                text TEXT NOT NULL,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS assets (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                file_name TEXT NOT NULL,
                file_extension TEXT NOT NULL DEFAULT '',
                kind TEXT NOT NULL DEFAULT 'image',
                file_size INTEGER NOT NULL DEFAULT 0,
                last_known_path TEXT NOT NULL DEFAULT '',
                is_missing INTEGER NOT NULL DEFAULT 0,
                last_verified_at TEXT NULL,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS scene_characters (
                scene_id TEXT NOT NULL REFERENCES scenes(id) ON DELETE CASCADE,
                character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
                PRIMARY KEY (scene_id, character_id)
            );

            CREATE TABLE IF NOT EXISTS character_assets (
                character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
                asset_id TEXT NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
                PRIMARY KEY (character_id, asset_id)
            );

            CREATE TABLE IF NOT EXISTS location_assets (
                location_id TEXT NOT NULL REFERENCES locations(id) ON DELETE CASCADE,
                asset_id TEXT NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
                PRIMARY KEY (location_id, asset_id)
            );

            CREATE TABLE IF NOT EXISTS scene_assets (
                scene_id TEXT NOT NULL REFERENCES scenes(id) ON DELETE CASCADE,
                asset_id TEXT NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
                role TEXT NOT NULL,
                PRIMARY KEY (scene_id, asset_id, role)
            );

            PRAGMA user_version = 1;
            """);
    }

    // MARK: - Library Summary

    public LibrarySummary GetLibrarySummary()
    {
        return new LibrarySummary(
            ProjectCount: Count("projects"),
            SceneCount: Count("scenes"),
            CharacterCount: Count("characters"),
            LocationCount: Count("locations"),
            PromptCount: Count("prompts"),
            AssetCount: Count("assets")
        );
    }

    // MARK: - Projects

    public List<Project> GetProjects()
    {
        return QueryList("SELECT id, name, summary, status, cover_image_path, created_at, modified_at FROM projects ORDER BY modified_at DESC", ReadProject);
    }

    public Project? GetProject(Guid id)
    {
        return QuerySingle("SELECT id, name, summary, status, cover_image_path, created_at, modified_at FROM projects WHERE id = @id",
            ReadProject, ("@id", id.ToString()));
    }

    public ProjectStats GetProjectStats(Project project)
    {
        var pid = project.Id.ToString();
        return new ProjectStats
        {
            Project = project,
            SceneCount = CountWhere("scenes", pid),
            CharacterCount = CountWhere("characters", pid),
            LocationCount = CountWhere("locations", pid),
            PromptCount = CountWhere("prompts", pid),
            AssetCount = CountWhere("assets", pid)
        };
    }

    public Project CreateProject(string name, string summary = "", ProjectStatus status = ProjectStatus.Planning, string? coverImagePath = null)
    {
        var trimmed = RequireNonEmpty(name, "A project needs a name.");
        var now = DateTimeOffset.UtcNow;
        var project = new Project
        {
            Id = Guid.NewGuid(),
            Name = trimmed,
            Summary = (summary ?? "").Trim(),
            Status = status,
            CoverImagePath = string.IsNullOrWhiteSpace(coverImagePath) ? null : coverImagePath,
            CreatedAt = now,
            ModifiedAt = now
        };

        ExecuteNonQuery(
            "INSERT INTO projects (id, name, summary, status, cover_image_path, created_at, modified_at) VALUES (@id, @name, @summary, @status, @cover, @created, @modified)",
            ("@id", project.Id.ToString()),
            ("@name", project.Name),
            ("@summary", project.Summary),
            ("@status", FormatEnum(project.Status)),
            ("@cover", (object?)project.CoverImagePath ?? DBNull.Value),
            ("@created", FormatDate(project.CreatedAt)),
            ("@modified", FormatDate(project.ModifiedAt))
        );
        return project;
    }

    public Project UpdateProject(Guid id, string name, string summary, ProjectStatus status, string? coverImagePath)
    {
        var trimmed = RequireNonEmpty(name, "A project needs a name.");
        var now = DateTimeOffset.UtcNow;
        ExecuteNonQuery(
            "UPDATE projects SET name = @name, summary = @summary, status = @status, cover_image_path = @cover, modified_at = @modified WHERE id = @id",
            ("@id", id.ToString()),
            ("@name", trimmed),
            ("@summary", (summary ?? "").Trim()),
            ("@status", FormatEnum(status)),
            ("@cover", string.IsNullOrWhiteSpace(coverImagePath) ? DBNull.Value : coverImagePath),
            ("@modified", FormatDate(now))
        );
        return GetProject(id) ?? throw new InvalidOperationException("Project not found.");
    }

    public void UpdateProjectStatus(Guid id, ProjectStatus status)
    {
        ExecuteNonQuery(
            "UPDATE projects SET status = @status, modified_at = @modified WHERE id = @id",
            ("@id", id.ToString()),
            ("@status", FormatEnum(status)),
            ("@modified", FormatDate(DateTimeOffset.UtcNow))
        );
    }

    public void SetProjectCover(Guid id, string? coverImagePath)
    {
        ExecuteNonQuery(
            "UPDATE projects SET cover_image_path = @cover, modified_at = @modified WHERE id = @id",
            ("@id", id.ToString()),
            ("@cover", string.IsNullOrWhiteSpace(coverImagePath) ? DBNull.Value : coverImagePath),
            ("@modified", FormatDate(DateTimeOffset.UtcNow))
        );
    }

    public void DeleteProject(Guid id)
    {
        ExecuteNonQuery("DELETE FROM projects WHERE id = @id", ("@id", id.ToString()));
    }

    /// <summary>
    /// Atomically imports an exported ProjectExportPayload JSON structure (from macOS or Windows)
    /// into a new project with fresh UUIDs and preserved relationships.
    /// </summary>
    public ProjectImportResult ImportProjectPayload(ProjectExportPayload payload)
    {
        var rawName = (payload.Project.Name ?? "").Trim();
        var duplicateName = GetProjects().Any(p => string.Equals(p.Name, rawName, StringComparison.OrdinalIgnoreCase));
        var finalName = duplicateName ? $"{rawName} (Imported)" : rawName;
        var now = DateTimeOffset.UtcNow;

        var coverPath = !string.IsNullOrWhiteSpace(payload.Project.CoverImage.LastKnownPath)
            ? payload.Project.CoverImage.LastKnownPath
            : null;

        var project = new Project
        {
            Id = Guid.NewGuid(),
            Name = finalName,
            Summary = payload.Project.Summary ?? "",
            Status = payload.Project.Status,
            CoverImagePath = coverPath,
            CreatedAt = payload.Project.CreatedAt,
            ModifiedAt = now
        };

        int missingCount = 0;

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "INSERT INTO projects (id, name, summary, status, cover_image_path, created_at, modified_at) VALUES (@id, @name, @summary, @status, @cover, @created, @modified)",
                ("@id", project.Id.ToString()),
                ("@name", project.Name),
                ("@summary", project.Summary),
                ("@status", FormatEnum(project.Status)),
                ("@cover", (object?)project.CoverImagePath ?? DBNull.Value),
                ("@created", FormatDate(project.CreatedAt)),
                ("@modified", FormatDate(project.ModifiedAt))
            );

            // 1. Assets
            var assetIdMap = new Dictionary<Guid, Asset>();
            foreach (var a in payload.Assets)
            {
                bool exists = !string.IsNullOrWhiteSpace(a.LastKnownPath) && File.Exists(a.LastKnownPath);
                long size = exists ? new FileInfo(a.LastKnownPath).Length : a.FileSize;
                if (!exists) missingCount++;

                var newAsset = new Asset
                {
                    Id = Guid.NewGuid(),
                    ProjectId = project.Id,
                    FileName = a.FileName,
                    FileExtension = a.FileExtension,
                    Kind = a.Kind,
                    FileSize = size,
                    LastKnownPath = a.LastKnownPath,
                    IsMissing = !exists,
                    LastVerifiedAt = now,
                    CreatedAt = a.CreatedAt
                };

                ExecuteNonQuery(
                    "INSERT INTO assets (id, project_id, file_name, file_extension, kind, file_size, last_known_path, is_missing, last_verified_at, created_at) VALUES (@id, @pid, @name, @ext, @kind, @size, @path, @missing, @verified, @created)",
                    ("@id", newAsset.Id.ToString()),
                    ("@pid", project.Id.ToString()),
                    ("@name", newAsset.FileName),
                    ("@ext", newAsset.FileExtension),
                    ("@kind", FormatEnum(newAsset.Kind)),
                    ("@size", newAsset.FileSize),
                    ("@path", newAsset.LastKnownPath),
                    ("@missing", newAsset.IsMissing ? 1 : 0),
                    ("@verified", FormatDate(now)),
                    ("@created", FormatDate(newAsset.CreatedAt))
                );
                assetIdMap[a.Id] = newAsset;
            }

            // 2. Characters
            var charIdMap = new Dictionary<Guid, Guid>();
            foreach (var c in payload.Characters)
            {
                var newCharId = Guid.NewGuid();
                ExecuteNonQuery(
                    "INSERT INTO characters (id, project_id, name, appearance, clothing, notes, created_at, modified_at) VALUES (@id, @pid, @name, @app, @cloth, @notes, @created, @modified)",
                    ("@id", newCharId.ToString()),
                    ("@pid", project.Id.ToString()),
                    ("@name", c.Name),
                    ("@app", c.Appearance),
                    ("@cloth", c.Clothing),
                    ("@notes", c.Notes),
                    ("@created", FormatDate(c.CreatedAt)),
                    ("@modified", FormatDate(c.ModifiedAt))
                );
                foreach (var oldAid in c.ReferenceAssetIds)
                {
                    if (assetIdMap.TryGetValue(oldAid, out var asset) && asset.Kind == AssetKind.Image)
                    {
                        ExecuteNonQuery("INSERT OR IGNORE INTO character_assets (character_id, asset_id) VALUES (@cid, @aid)",
                            ("@cid", newCharId.ToString()), ("@aid", asset.Id.ToString()));
                    }
                }
                charIdMap[c.Id] = newCharId;
            }

            // 3. Locations
            var locIdMap = new Dictionary<Guid, Guid>();
            foreach (var l in payload.Locations)
            {
                var newLocId = Guid.NewGuid();
                ExecuteNonQuery(
                    "INSERT INTO locations (id, project_id, name, summary, environment, lighting, created_at, modified_at) VALUES (@id, @pid, @name, @summary, @env, @light, @created, @modified)",
                    ("@id", newLocId.ToString()),
                    ("@pid", project.Id.ToString()),
                    ("@name", l.Name),
                    ("@summary", l.Summary),
                    ("@env", l.Environment),
                    ("@light", l.Lighting),
                    ("@created", FormatDate(l.CreatedAt)),
                    ("@modified", FormatDate(l.ModifiedAt))
                );
                foreach (var oldAid in l.ReferenceAssetIds)
                {
                    if (assetIdMap.TryGetValue(oldAid, out var asset) && asset.Kind == AssetKind.Image)
                    {
                        ExecuteNonQuery("INSERT OR IGNORE INTO location_assets (location_id, asset_id) VALUES (@lid, @aid)",
                            ("@lid", newLocId.ToString()), ("@aid", asset.Id.ToString()));
                    }
                }
                locIdMap[l.Id] = newLocId;
            }

            // 4. Scenes (ordered by orderIndex)
            var sceneIdMap = new Dictionary<Guid, Guid>();
            var orderedScenes = payload.Scenes.OrderBy(s => s.OrderIndex).ToList();
            for (int i = 0; i < orderedScenes.Count; i++)
            {
                var s = orderedScenes[i];
                var newSceneId = Guid.NewGuid();
                Guid? mappedLoc = s.LocationId is { } oldLid && locIdMap.TryGetValue(oldLid, out var nl) ? nl : null;

                ExecuteNonQuery(
                    "INSERT INTO scenes (id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at) VALUES (@id, @pid, @ord, @title, @summary, @action, @dur, @status, @lid, @created, @modified)",
                    ("@id", newSceneId.ToString()),
                    ("@pid", project.Id.ToString()),
                    ("@ord", i),
                    ("@title", s.Title),
                    ("@summary", s.Summary),
                    ("@action", s.Action),
                    ("@dur", s.DurationSeconds),
                    ("@status", FormatEnum(s.Status)),
                    ("@lid", (object?)mappedLoc?.ToString() ?? DBNull.Value),
                    ("@created", FormatDate(s.CreatedAt)),
                    ("@modified", FormatDate(s.ModifiedAt))
                );

                foreach (var oldCid in s.CharacterIds)
                {
                    if (charIdMap.TryGetValue(oldCid, out var newCid))
                    {
                        ExecuteNonQuery("INSERT OR IGNORE INTO scene_characters (scene_id, character_id) VALUES (@sid, @cid)",
                            ("@sid", newSceneId.ToString()), ("@cid", newCid.ToString()));
                    }
                }
                foreach (var oldAid in s.ReferenceAssetIds)
                {
                    if (assetIdMap.TryGetValue(oldAid, out var asset))
                    {
                        ExecuteNonQuery("INSERT OR IGNORE INTO scene_assets (scene_id, asset_id, role) VALUES (@sid, @aid, 'reference')",
                            ("@sid", newSceneId.ToString()), ("@aid", asset.Id.ToString()));
                    }
                }
                foreach (var oldAid in s.GeneratedAssetIds)
                {
                    if (assetIdMap.TryGetValue(oldAid, out var asset))
                    {
                        ExecuteNonQuery("INSERT OR IGNORE INTO scene_assets (scene_id, asset_id, role) VALUES (@sid, @aid, 'generated')",
                            ("@sid", newSceneId.ToString()), ("@aid", asset.Id.ToString()));
                    }
                }
                sceneIdMap[s.Id] = newSceneId;
            }

            // 5. Prompts & Versions (verbatim)
            foreach (var p in payload.Prompts)
            {
                var newPromptId = Guid.NewGuid();
                Guid? mappedScene = p.SceneId is { } oldSid && sceneIdMap.TryGetValue(oldSid, out var ns) ? ns : null;

                ExecuteNonQuery(
                    "INSERT INTO prompts (id, project_id, scene_id, title, type, text, created_at, modified_at) VALUES (@id, @pid, @sid, @title, @type, @text, @created, @modified)",
                    ("@id", newPromptId.ToString()),
                    ("@pid", project.Id.ToString()),
                    ("@sid", (object?)mappedScene?.ToString() ?? DBNull.Value),
                    ("@title", p.Title),
                    ("@type", FormatEnum(p.Type)),
                    ("@text", p.Text),
                    ("@created", FormatDate(p.CreatedAt)),
                    ("@modified", FormatDate(p.ModifiedAt))
                );

                foreach (var v in p.Versions.OrderBy(ver => ver.VersionNumber))
                {
                    ExecuteNonQuery(
                        "INSERT INTO prompt_versions (id, prompt_id, version_number, text, created_at) VALUES (@id, @pid, @ver, @text, @created)",
                        ("@id", Guid.NewGuid().ToString()),
                        ("@pid", newPromptId.ToString()),
                        ("@ver", v.VersionNumber),
                        ("@text", v.Text),
                        ("@created", FormatDate(v.CreatedAt))
                    );
                }
            }
        });

        return new ProjectImportResult(project, payload.Assets.Count, missingCount);
    }

    // MARK: - Characters

    public List<StoryCharacter> GetCharacters(Guid? projectId = null)
    {
        if (projectId is { } pid)
        {
            return QueryList(
                "SELECT id, project_id, name, appearance, clothing, notes, created_at, modified_at FROM characters WHERE project_id = @pid ORDER BY name COLLATE NOCASE ASC",
                ReadCharacter, ("@pid", pid.ToString()));
        }
        return QueryList(
            "SELECT id, project_id, name, appearance, clothing, notes, created_at, modified_at FROM characters ORDER BY name COLLATE NOCASE ASC",
            ReadCharacter);
    }

    public StoryCharacter? GetCharacter(Guid id) =>
        QuerySingle("SELECT id, project_id, name, appearance, clothing, notes, created_at, modified_at FROM characters WHERE id = @id",
            ReadCharacter, ("@id", id.ToString()));

    public StoryCharacter CreateCharacter(
        Guid projectId,
        string name,
        string appearance = "",
        string clothing = "",
        string notes = "",
        IEnumerable<Guid>? referenceAssetIds = null)
    {
        var trimmed = RequireNonEmpty(name, "A character needs a name.");
        var now = DateTimeOffset.UtcNow;
        var character = new StoryCharacter
        {
            Id = Guid.NewGuid(),
            ProjectId = projectId,
            Name = trimmed,
            Appearance = (appearance ?? "").Trim(),
            Clothing = (clothing ?? "").Trim(),
            Notes = (notes ?? "").Trim(),
            CreatedAt = now,
            ModifiedAt = now
        };

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "INSERT INTO characters (id, project_id, name, appearance, clothing, notes, created_at, modified_at) VALUES (@id, @pid, @name, @app, @cloth, @notes, @created, @modified)",
                ("@id", character.Id.ToString()),
                ("@pid", projectId.ToString()),
                ("@name", character.Name),
                ("@app", character.Appearance),
                ("@cloth", character.Clothing),
                ("@notes", character.Notes),
                ("@created", FormatDate(character.CreatedAt)),
                ("@modified", FormatDate(character.ModifiedAt))
            );
            if (referenceAssetIds != null)
            {
                foreach (var assetId in referenceAssetIds)
                {
                    AttachAssetToCharacterInternal(character.Id, projectId, assetId);
                }
            }
            TouchProject(projectId, now);
        });

        return character;
    }

    public StoryCharacter UpdateCharacter(Guid id, string name, string appearance, string clothing, string notes)
    {
        var trimmed = RequireNonEmpty(name, "A character needs a name.");
        var existing = GetCharacter(id) ?? throw new InvalidOperationException("Character not found.");
        var now = DateTimeOffset.UtcNow;

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "UPDATE characters SET name = @name, appearance = @app, clothing = @cloth, notes = @notes, modified_at = @modified WHERE id = @id",
                ("@id", id.ToString()),
                ("@name", trimmed),
                ("@app", (appearance ?? "").Trim()),
                ("@cloth", (clothing ?? "").Trim()),
                ("@notes", (notes ?? "").Trim()),
                ("@modified", FormatDate(now))
            );
            TouchProject(existing.ProjectId, now);
        });

        return GetCharacter(id)!;
    }

    public void AttachAssetToCharacter(Guid characterId, Guid assetId)
    {
        var character = GetCharacter(characterId) ?? throw new InvalidOperationException("Character not found.");
        InTransaction(() =>
        {
            AttachAssetToCharacterInternal(characterId, character.ProjectId, assetId);
            TouchCharacterAndProject(characterId, character.ProjectId);
        });
    }

    public void DetachAssetFromCharacter(Guid characterId, Guid assetId)
    {
        var character = GetCharacter(characterId);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM character_assets WHERE character_id = @cid AND asset_id = @aid",
                ("@cid", characterId.ToString()), ("@aid", assetId.ToString()));
            if (character != null)
            {
                TouchCharacterAndProject(characterId, character.ProjectId);
            }
        });
    }

    public void DeleteCharacter(Guid id)
    {
        var existing = GetCharacter(id);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM characters WHERE id = @id", ("@id", id.ToString()));
            if (existing != null) TouchProject(existing.ProjectId, DateTimeOffset.UtcNow);
        });
    }

    public List<Asset> GetAssetsForCharacter(Guid characterId) =>
        QueryList("""
            SELECT a.id, a.project_id, a.file_name, a.file_extension, a.kind, a.file_size, a.last_known_path, a.is_missing, a.last_verified_at, a.created_at
            FROM assets a
            INNER JOIN character_assets ca ON ca.asset_id = a.id
            WHERE ca.character_id = @cid
            ORDER BY a.file_name COLLATE NOCASE ASC
            """, ReadAsset, ("@cid", characterId.ToString()));

    public List<StoryScene> GetScenesForCharacter(Guid characterId) =>
        QueryList("""
            SELECT s.id, s.project_id, s.order_index, s.title, s.summary, s.action, s.duration_seconds, s.status, s.location_id, s.created_at, s.modified_at
            FROM scenes s
            INNER JOIN scene_characters sc ON sc.scene_id = s.id
            WHERE sc.character_id = @cid
            ORDER BY s.order_index ASC, s.created_at ASC
            """, ReadScene, ("@cid", characterId.ToString()));

    // MARK: - Locations

    public List<StoryLocation> GetLocations(Guid? projectId = null)
    {
        if (projectId is { } pid)
        {
            return QueryList(
                "SELECT id, project_id, name, summary, environment, lighting, created_at, modified_at FROM locations WHERE project_id = @pid ORDER BY name COLLATE NOCASE ASC",
                ReadLocation, ("@pid", pid.ToString()));
        }
        return QueryList(
            "SELECT id, project_id, name, summary, environment, lighting, created_at, modified_at FROM locations ORDER BY name COLLATE NOCASE ASC",
            ReadLocation);
    }

    public StoryLocation? GetLocation(Guid id) =>
        QuerySingle("SELECT id, project_id, name, summary, environment, lighting, created_at, modified_at FROM locations WHERE id = @id",
            ReadLocation, ("@id", id.ToString()));

    public StoryLocation CreateLocation(
        Guid projectId,
        string name,
        string summary = "",
        string environment = "",
        string lighting = "",
        IEnumerable<Guid>? referenceAssetIds = null)
    {
        var trimmed = RequireNonEmpty(name, "A location needs a name.");
        var now = DateTimeOffset.UtcNow;
        var location = new StoryLocation
        {
            Id = Guid.NewGuid(),
            ProjectId = projectId,
            Name = trimmed,
            Summary = (summary ?? "").Trim(),
            Environment = (environment ?? "").Trim(),
            Lighting = (lighting ?? "").Trim(),
            CreatedAt = now,
            ModifiedAt = now
        };

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "INSERT INTO locations (id, project_id, name, summary, environment, lighting, created_at, modified_at) VALUES (@id, @pid, @name, @summary, @env, @light, @created, @modified)",
                ("@id", location.Id.ToString()),
                ("@pid", projectId.ToString()),
                ("@name", location.Name),
                ("@summary", location.Summary),
                ("@env", location.Environment),
                ("@light", location.Lighting),
                ("@created", FormatDate(location.CreatedAt)),
                ("@modified", FormatDate(location.ModifiedAt))
            );
            if (referenceAssetIds != null)
            {
                foreach (var assetId in referenceAssetIds)
                {
                    AttachAssetToLocationInternal(location.Id, projectId, assetId);
                }
            }
            TouchProject(projectId, now);
        });

        return location;
    }

    public StoryLocation UpdateLocation(Guid id, string name, string summary, string environment, string lighting)
    {
        var trimmed = RequireNonEmpty(name, "A location needs a name.");
        var existing = GetLocation(id) ?? throw new InvalidOperationException("Location not found.");
        var now = DateTimeOffset.UtcNow;

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "UPDATE locations SET name = @name, summary = @summary, environment = @env, lighting = @light, modified_at = @modified WHERE id = @id",
                ("@id", id.ToString()),
                ("@name", trimmed),
                ("@summary", (summary ?? "").Trim()),
                ("@env", (environment ?? "").Trim()),
                ("@light", (lighting ?? "").Trim()),
                ("@modified", FormatDate(now))
            );
            TouchProject(existing.ProjectId, now);
        });

        return GetLocation(id)!;
    }

    public void AttachAssetToLocation(Guid locationId, Guid assetId)
    {
        var location = GetLocation(locationId) ?? throw new InvalidOperationException("Location not found.");
        InTransaction(() =>
        {
            AttachAssetToLocationInternal(locationId, location.ProjectId, assetId);
            TouchLocationAndProject(locationId, location.ProjectId);
        });
    }

    public void DetachAssetFromLocation(Guid locationId, Guid assetId)
    {
        var location = GetLocation(locationId);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM location_assets WHERE location_id = @lid AND asset_id = @aid",
                ("@lid", locationId.ToString()), ("@aid", assetId.ToString()));
            if (location != null)
            {
                TouchLocationAndProject(locationId, location.ProjectId);
            }
        });
    }

    public void DeleteLocation(Guid id)
    {
        var existing = GetLocation(id);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM locations WHERE id = @id", ("@id", id.ToString()));
            if (existing != null) TouchProject(existing.ProjectId, DateTimeOffset.UtcNow);
        });
    }

    public List<Asset> GetAssetsForLocation(Guid locationId) =>
        QueryList("""
            SELECT a.id, a.project_id, a.file_name, a.file_extension, a.kind, a.file_size, a.last_known_path, a.is_missing, a.last_verified_at, a.created_at
            FROM assets a
            INNER JOIN location_assets la ON la.asset_id = a.id
            WHERE la.location_id = @lid
            ORDER BY a.file_name COLLATE NOCASE ASC
            """, ReadAsset, ("@lid", locationId.ToString()));

    public List<StoryScene> GetScenesForLocation(Guid locationId) =>
        QueryList(
            "SELECT id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at FROM scenes WHERE location_id = @lid ORDER BY order_index ASC, created_at ASC",
            ReadScene, ("@lid", locationId.ToString()));

    // MARK: - Scenes

    public List<StoryScene> GetScenes(Guid? projectId = null)
    {
        if (projectId is { } pid)
        {
            return QueryList(
                "SELECT id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at FROM scenes WHERE project_id = @pid ORDER BY order_index ASC, created_at ASC",
                ReadScene, ("@pid", pid.ToString()));
        }
        return QueryList(
            "SELECT id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at FROM scenes ORDER BY project_id, order_index ASC, created_at ASC",
            ReadScene);
    }

    public StoryScene? GetScene(Guid id) =>
        QuerySingle("SELECT id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at FROM scenes WHERE id = @id",
            ReadScene, ("@id", id.ToString()));

    public StoryScene CreateScene(
        Guid projectId,
        string title,
        string summary = "",
        string action = "",
        double durationSeconds = 0,
        SceneStatus status = SceneStatus.Draft,
        IEnumerable<Guid>? characterIds = null,
        Guid? locationId = null,
        IReadOnlyDictionary<PromptType, string>? promptTexts = null,
        IEnumerable<Guid>? referenceAssetIds = null,
        IEnumerable<Guid>? generatedAssetIds = null)
    {
        var trimmedTitle = RequireNonEmpty(title, "A scene needs a title.");
        if (durationSeconds < 0 || double.IsNaN(durationSeconds) || double.IsInfinity(durationSeconds))
        {
            throw new ValidationException("Scene duration cannot be negative.");
        }

        var now = DateTimeOffset.UtcNow;
        var nextOrder = GetScenes(projectId).Select(s => s.OrderIndex).DefaultIfEmpty(-1).Max() + 1;
        var validLocationId = ValidateLocationInProject(locationId, projectId);

        var scene = new StoryScene
        {
            Id = Guid.NewGuid(),
            ProjectId = projectId,
            OrderIndex = nextOrder,
            Title = trimmedTitle,
            Summary = (summary ?? "").Trim(),
            Action = (action ?? "").Trim(),
            DurationSeconds = durationSeconds,
            Status = status,
            LocationId = validLocationId,
            CreatedAt = now,
            ModifiedAt = now
        };

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "INSERT INTO scenes (id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at) VALUES (@id, @pid, @ord, @title, @summary, @action, @dur, @status, @lid, @created, @modified)",
                ("@id", scene.Id.ToString()),
                ("@pid", projectId.ToString()),
                ("@ord", scene.OrderIndex),
                ("@title", scene.Title),
                ("@summary", scene.Summary),
                ("@action", scene.Action),
                ("@dur", scene.DurationSeconds),
                ("@status", FormatEnum(scene.Status)),
                ("@lid", (object?)validLocationId?.ToString() ?? DBNull.Value),
                ("@created", FormatDate(now)),
                ("@modified", FormatDate(now))
            );

            if (characterIds != null)
            {
                SetSceneCharactersInternal(scene.Id, projectId, characterIds);
            }

            if (promptTexts != null)
            {
                foreach (var (type, rawText) in promptTexts)
                {
                    if (!string.IsNullOrEmpty(rawText))
                    {
                        CreatePromptInternal(projectId, scene.Id, $"{scene.Title} — {type.ToTitle()}", type, rawText, now);
                    }
                }
            }

            if (referenceAssetIds != null)
            {
                foreach (var aid in referenceAssetIds)
                    AttachAssetToSceneInternal(scene.Id, projectId, aid, SceneAssetRole.Reference);
            }
            if (generatedAssetIds != null)
            {
                foreach (var aid in generatedAssetIds)
                    AttachAssetToSceneInternal(scene.Id, projectId, aid, SceneAssetRole.Generated);
            }

            TouchProject(projectId, now);
        });

        return scene;
    }

    public StoryScene UpdateScene(
        Guid sceneId,
        string title,
        string summary,
        string action,
        double durationSeconds,
        SceneStatus status,
        IEnumerable<Guid> characterIds,
        Guid? locationId,
        IReadOnlyDictionary<PromptType, string>? promptTexts = null)
    {
        var trimmedTitle = RequireNonEmpty(title, "A scene needs a title.");
        if (durationSeconds < 0 || double.IsNaN(durationSeconds) || double.IsInfinity(durationSeconds))
        {
            throw new ValidationException("Scene duration cannot be negative.");
        }

        var existing = GetScene(sceneId) ?? throw new InvalidOperationException("Scene not found.");
        var now = DateTimeOffset.UtcNow;
        var validLocationId = ValidateLocationInProject(locationId, existing.ProjectId);

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "UPDATE scenes SET title = @title, summary = @summary, action = @action, duration_seconds = @dur, status = @status, location_id = @lid, modified_at = @modified WHERE id = @id",
                ("@id", sceneId.ToString()),
                ("@title", trimmedTitle),
                ("@summary", (summary ?? "").Trim()),
                ("@action", (action ?? "").Trim()),
                ("@dur", durationSeconds),
                ("@status", FormatEnum(status)),
                ("@lid", (object?)validLocationId?.ToString() ?? DBNull.Value),
                ("@modified", FormatDate(now))
            );

            SetSceneCharactersInternal(sceneId, existing.ProjectId, characterIds);

            if (promptTexts != null)
            {
                var scenePrompts = GetPrompts(existing.ProjectId, sceneId);
                foreach (var (type, rawText) in promptTexts)
                {
                    var match = scenePrompts.Where(p => p.Type == type).OrderByDescending(p => p.ModifiedAt).FirstOrDefault();
                    if (match != null)
                    {
                        if (match.Text != rawText)
                        {
                            SavePromptInternal(match.Id, match.Title, match.Type, sceneId, rawText, now);
                        }
                    }
                    else if (!string.IsNullOrEmpty(rawText))
                    {
                        CreatePromptInternal(existing.ProjectId, sceneId, $"{trimmedTitle} — {type.ToTitle()}", type, rawText, now);
                    }
                }
            }

            TouchProject(existing.ProjectId, now);
        });

        return GetScene(sceneId)!;
    }

    public void UpdateSceneStatus(Guid sceneId, SceneStatus status)
    {
        var existing = GetScene(sceneId);
        if (existing == null || existing.Status == status) return;
        var now = DateTimeOffset.UtcNow;
        InTransaction(() =>
        {
            ExecuteNonQuery("UPDATE scenes SET status = @status, modified_at = @modified WHERE id = @id",
                ("@id", sceneId.ToString()), ("@status", FormatEnum(status)), ("@modified", FormatDate(now)));
            TouchProject(existing.ProjectId, now);
        });
    }

    public void MoveScene(Guid sceneId, int offset)
    {
        if (GetScene(sceneId) is not { } scene) return;
        var ordered = GetScenes(scene.ProjectId);
        var currentIndex = ordered.FindIndex(s => s.Id == sceneId);
        if (currentIndex < 0) return;

        var targetIndex = Math.Clamp(currentIndex + offset, 0, ordered.Count - 1);
        if (targetIndex == currentIndex) return;

        var moved = ordered[currentIndex];
        ordered.RemoveAt(currentIndex);
        ordered.Insert(targetIndex, moved);
        PersistSceneOrder(scene.ProjectId, ordered);
    }

    public void ReorderScene(Guid draggedSceneId, Guid targetSceneId)
    {
        if (draggedSceneId == targetSceneId) return;
        var target = GetScene(targetSceneId);
        if (target == null) return;
        var ordered = GetScenes(target.ProjectId);
        var fromIndex = ordered.FindIndex(s => s.Id == draggedSceneId);
        var toIndex = ordered.FindIndex(s => s.Id == targetSceneId);
        if (fromIndex < 0 || toIndex < 0 || fromIndex == toIndex) return;

        var moved = ordered[fromIndex];
        ordered.RemoveAt(fromIndex);
        ordered.Insert(toIndex, moved);
        PersistSceneOrder(target.ProjectId, ordered);
    }

    public StoryScene DuplicateScene(Guid sceneId)
    {
        var source = GetScene(sceneId) ?? throw new InvalidOperationException("Scene not found.");
        var now = DateTimeOffset.UtcNow;
        var ordered = GetScenes(source.ProjectId);
        var sourceIndex = ordered.FindIndex(s => s.Id == sceneId);
        if (sourceIndex < 0) sourceIndex = ordered.Count - 1;

        var copy = new StoryScene
        {
            Id = Guid.NewGuid(),
            ProjectId = source.ProjectId,
            OrderIndex = sourceIndex + 1,
            Title = $"{source.Title} Copy",
            Summary = source.Summary,
            Action = source.Action,
            DurationSeconds = source.DurationSeconds,
            Status = SceneStatus.Draft,
            LocationId = source.LocationId,
            CreatedAt = now,
            ModifiedAt = now
        };

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "INSERT INTO scenes (id, project_id, order_index, title, summary, action, duration_seconds, status, location_id, created_at, modified_at) VALUES (@id, @pid, @ord, @title, @summary, @action, @dur, @status, @lid, @created, @modified)",
                ("@id", copy.Id.ToString()),
                ("@pid", copy.ProjectId.ToString()),
                ("@ord", copy.OrderIndex),
                ("@title", copy.Title),
                ("@summary", copy.Summary),
                ("@action", copy.Action),
                ("@dur", copy.DurationSeconds),
                ("@status", FormatEnum(copy.Status)),
                ("@lid", (object?)copy.LocationId?.ToString() ?? DBNull.Value),
                ("@created", FormatDate(now)),
                ("@modified", FormatDate(now))
            );

            SetSceneCharactersInternal(copy.Id, source.ProjectId, GetCharactersForScene(source.Id).Select(c => c.Id));
            foreach (var asset in GetAssetsForScene(source.Id, SceneAssetRole.Reference))
                AttachAssetToSceneInternal(copy.Id, source.ProjectId, asset.Id, SceneAssetRole.Reference);
            foreach (var asset in GetAssetsForScene(source.Id, SceneAssetRole.Generated))
                AttachAssetToSceneInternal(copy.Id, source.ProjectId, asset.Id, SceneAssetRole.Generated);

            foreach (var prompt in GetPrompts(source.ProjectId, source.Id))
            {
                if (!string.IsNullOrEmpty(prompt.Text))
                {
                    CreatePromptInternal(source.ProjectId, copy.Id, $"{copy.Title} — {prompt.Type.ToTitle()}", prompt.Type, prompt.Text, now);
                }
            }

            ordered.Insert(sourceIndex + 1, copy);
            for (int i = 0; i < ordered.Count; i++)
            {
                ExecuteNonQuery("UPDATE scenes SET order_index = @ord WHERE id = @id",
                    ("@ord", i), ("@id", ordered[i].Id.ToString()));
            }
            TouchProject(source.ProjectId, now);
        });

        return GetScene(copy.Id)!;
    }

    public void AttachAssetToScene(Guid sceneId, Guid assetId, SceneAssetRole role)
    {
        var scene = GetScene(sceneId) ?? throw new InvalidOperationException("Scene not found.");
        InTransaction(() =>
        {
            AttachAssetToSceneInternal(sceneId, scene.ProjectId, assetId, role);
            TouchSceneAndProject(sceneId, scene.ProjectId);
        });
    }

    public void DetachAssetFromScene(Guid sceneId, Guid assetId, SceneAssetRole role)
    {
        var scene = GetScene(sceneId);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM scene_assets WHERE scene_id = @sid AND asset_id = @aid AND role = @role",
                ("@sid", sceneId.ToString()),
                ("@aid", assetId.ToString()),
                ("@role", role == SceneAssetRole.Reference ? "reference" : "generated"));
            if (scene != null) TouchSceneAndProject(sceneId, scene.ProjectId);
        });
    }

    public void DeleteScene(Guid id)
    {
        var existing = GetScene(id);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM scenes WHERE id = @id", ("@id", id.ToString()));
            if (existing != null)
            {
                var remaining = GetScenes(existing.ProjectId);
                for (int i = 0; i < remaining.Count; i++)
                {
                    ExecuteNonQuery("UPDATE scenes SET order_index = @ord WHERE id = @id",
                        ("@ord", i), ("@id", remaining[i].Id.ToString()));
                }
                TouchProject(existing.ProjectId, DateTimeOffset.UtcNow);
            }
        });
    }

    public List<StoryCharacter> GetCharactersForScene(Guid sceneId) =>
        QueryList("""
            SELECT c.id, c.project_id, c.name, c.appearance, c.clothing, c.notes, c.created_at, c.modified_at
            FROM characters c
            INNER JOIN scene_characters sc ON sc.character_id = c.id
            WHERE sc.scene_id = @sid
            ORDER BY c.name COLLATE NOCASE ASC
            """, ReadCharacter, ("@sid", sceneId.ToString()));

    public List<Asset> GetAssetsForScene(Guid sceneId, SceneAssetRole role) =>
        QueryList("""
            SELECT a.id, a.project_id, a.file_name, a.file_extension, a.kind, a.file_size, a.last_known_path, a.is_missing, a.last_verified_at, a.created_at
            FROM assets a
            INNER JOIN scene_assets sa ON sa.asset_id = a.id
            WHERE sa.scene_id = @sid AND sa.role = @role
            ORDER BY a.file_name COLLATE NOCASE ASC
            """, ReadAsset, ("@sid", sceneId.ToString()), ("@role", role == SceneAssetRole.Reference ? "reference" : "generated"));

    // MARK: - Prompts & Version History

    public List<Prompt> GetPrompts(Guid? projectId = null, Guid? sceneId = null)
    {
        if (projectId is { } pid && sceneId is { } sid)
        {
            return QueryList(
                "SELECT id, project_id, scene_id, title, type, text, created_at, modified_at FROM prompts WHERE project_id = @pid AND scene_id = @sid ORDER BY modified_at DESC",
                ReadPrompt, ("@pid", pid.ToString()), ("@sid", sid.ToString()));
        }
        if (projectId is { } onlyPid)
        {
            return QueryList(
                "SELECT id, project_id, scene_id, title, type, text, created_at, modified_at FROM prompts WHERE project_id = @pid ORDER BY modified_at DESC",
                ReadPrompt, ("@pid", onlyPid.ToString()));
        }
        return QueryList(
            "SELECT id, project_id, scene_id, title, type, text, created_at, modified_at FROM prompts ORDER BY modified_at DESC",
            ReadPrompt);
    }

    public Prompt? GetPrompt(Guid id) =>
        QuerySingle("SELECT id, project_id, scene_id, title, type, text, created_at, modified_at FROM prompts WHERE id = @id",
            ReadPrompt, ("@id", id.ToString()));

    public List<PromptVersion> GetPromptVersions(Guid promptId) =>
        QueryList(
            "SELECT id, prompt_id, version_number, text, created_at FROM prompt_versions WHERE prompt_id = @pid ORDER BY version_number DESC, created_at DESC",
            ReadPromptVersion, ("@pid", promptId.ToString()));

    public Prompt CreatePrompt(Guid projectId, Guid? sceneId, string title, PromptType type, string text = "")
    {
        var trimmedTitle = RequireNonEmpty(title, "A prompt needs a title.");
        var now = DateTimeOffset.UtcNow;
        var validSceneId = ValidateSceneInProject(sceneId, projectId);
        Prompt? created = null;

        InTransaction(() =>
        {
            created = CreatePromptInternal(projectId, validSceneId, trimmedTitle, type, text ?? "", now);
            TouchProject(projectId, now);
        });

        return created!;
    }

    public Prompt SavePrompt(Guid promptId, string title, PromptType type, Guid? sceneId, string text)
    {
        var trimmedTitle = RequireNonEmpty(title, "A prompt needs a title.");
        var existing = GetPrompt(promptId) ?? throw new InvalidOperationException("Prompt not found.");
        var validSceneId = ValidateSceneInProject(sceneId, existing.ProjectId);

        if (existing.Text == text && existing.Title == trimmedTitle && existing.Type == type && existing.SceneId == validSceneId)
        {
            return existing;
        }

        var now = DateTimeOffset.UtcNow;
        InTransaction(() =>
        {
            SavePromptInternal(promptId, trimmedTitle, type, validSceneId, text, now);
            TouchProject(existing.ProjectId, now);
        });

        return GetPrompt(promptId)!;
    }

    public Prompt RestorePromptVersion(Guid promptId, Guid versionId)
    {
        var prompt = GetPrompt(promptId) ?? throw new InvalidOperationException("Prompt not found.");
        var version = GetPromptVersions(promptId).FirstOrDefault(v => v.Id == versionId)
            ?? throw new InvalidOperationException("Version not found.");

        if (prompt.Text == version.Text) return prompt;

        var now = DateTimeOffset.UtcNow;
        InTransaction(() =>
        {
            SavePromptInternal(prompt.Id, prompt.Title, prompt.Type, prompt.SceneId, version.Text, now);
            TouchProject(prompt.ProjectId, now);
        });

        return GetPrompt(promptId)!;
    }

    public void DeletePrompt(Guid id)
    {
        var existing = GetPrompt(id);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM prompts WHERE id = @id", ("@id", id.ToString()));
            if (existing != null) TouchProject(existing.ProjectId, DateTimeOffset.UtcNow);
        });
    }

    // MARK: - Assets (File References Only)

    public List<Asset> GetAssets(Guid? projectId = null)
    {
        if (projectId is { } pid)
        {
            return QueryList(
                "SELECT id, project_id, file_name, file_extension, kind, file_size, last_known_path, is_missing, last_verified_at, created_at FROM assets WHERE project_id = @pid ORDER BY created_at DESC",
                ReadAsset, ("@pid", pid.ToString()));
        }
        return QueryList(
            "SELECT id, project_id, file_name, file_extension, kind, file_size, last_known_path, is_missing, last_verified_at, created_at FROM assets ORDER BY created_at DESC",
            ReadAsset);
    }

    public Asset? GetAsset(Guid id) =>
        QuerySingle("SELECT id, project_id, file_name, file_extension, kind, file_size, last_known_path, is_missing, last_verified_at, created_at FROM assets WHERE id = @id",
            ReadAsset, ("@id", id.ToString()));

    /// <summary>
    /// Stores references to existing files without moving, renaming, modifying or copying them.
    /// </summary>
    public List<Asset> ImportMediaReferences(Guid projectId, IEnumerable<string> filePaths, AssetKind? forcedKind = null)
    {
        var result = new List<Asset>();
        var now = DateTimeOffset.UtcNow;
        var existingAssets = GetAssets(projectId);

        InTransaction(() =>
        {
            foreach (var rawPath in filePaths)
            {
                if (string.IsNullOrWhiteSpace(rawPath)) continue;
                var fullPath = Path.GetFullPath(rawPath);
                var kind = forcedKind ?? DetectAssetKind(fullPath);
                var exists = File.Exists(fullPath);
                var size = exists ? new FileInfo(fullPath).Length : 0L;
                var fileName = Path.GetFileName(fullPath);
                var ext = Path.GetExtension(fullPath).TrimStart('.').ToLowerInvariant();

                var existing = existingAssets.FirstOrDefault(a =>
                    string.Equals(a.LastKnownPath, fullPath, StringComparison.OrdinalIgnoreCase) && a.Kind == kind);

                if (existing != null)
                {
                    ExecuteNonQuery(
                        "UPDATE assets SET file_size = @size, is_missing = @missing, last_verified_at = @verified WHERE id = @id",
                        ("@id", existing.Id.ToString()),
                        ("@size", size),
                        ("@missing", exists ? 0 : 1),
                        ("@verified", FormatDate(now))
                    );
                    result.Add(GetAsset(existing.Id)!);
                }
                else
                {
                    var asset = new Asset
                    {
                        Id = Guid.NewGuid(),
                        ProjectId = projectId,
                        FileName = fileName,
                        FileExtension = ext,
                        Kind = kind,
                        FileSize = size,
                        LastKnownPath = fullPath,
                        IsMissing = !exists,
                        LastVerifiedAt = now,
                        CreatedAt = now
                    };
                    ExecuteNonQuery(
                        "INSERT INTO assets (id, project_id, file_name, file_extension, kind, file_size, last_known_path, is_missing, last_verified_at, created_at) VALUES (@id, @pid, @name, @ext, @kind, @size, @path, @missing, @verified, @created)",
                        ("@id", asset.Id.ToString()),
                        ("@pid", projectId.ToString()),
                        ("@name", asset.FileName),
                        ("@ext", asset.FileExtension),
                        ("@kind", FormatEnum(asset.Kind)),
                        ("@size", asset.FileSize),
                        ("@path", asset.LastKnownPath),
                        ("@missing", asset.IsMissing ? 1 : 0),
                        ("@verified", FormatDate(now)),
                        ("@created", FormatDate(now))
                    );
                    existingAssets.Add(asset);
                    result.Add(asset);
                }
            }

            if (result.Count > 0) TouchProject(projectId, now);
        });

        return result;
    }

    public AssetVerificationReport VerifyAssets(Guid? projectId = null)
    {
        var assets = GetAssets(projectId);
        var now = DateTimeOffset.UtcNow;
        int available = 0, missing = 0;

        InTransaction(() =>
        {
            foreach (var asset in assets)
            {
                bool exists = !string.IsNullOrWhiteSpace(asset.LastKnownPath) && File.Exists(asset.LastKnownPath);
                long size = exists ? new FileInfo(asset.LastKnownPath).Length : asset.FileSize;
                ExecuteNonQuery(
                    "UPDATE assets SET is_missing = @missing, file_size = @size, last_verified_at = @verified WHERE id = @id",
                    ("@id", asset.Id.ToString()),
                    ("@missing", exists ? 0 : 1),
                    ("@size", size),
                    ("@verified", FormatDate(now))
                );
                if (exists) available++; else missing++;
            }
        });

        return new AssetVerificationReport(assets.Count, available, missing);
    }

    public Asset RelinkAsset(Guid assetId, string newFilePath)
    {
        var existing = GetAsset(assetId) ?? throw new InvalidOperationException("Asset not found.");
        var fullPath = Path.GetFullPath(newFilePath);
        var exists = File.Exists(fullPath);
        var size = exists ? new FileInfo(fullPath).Length : 0L;
        var kind = DetectAssetKind(fullPath);
        var fileName = Path.GetFileName(fullPath);
        var ext = Path.GetExtension(fullPath).TrimStart('.').ToLowerInvariant();
        var now = DateTimeOffset.UtcNow;

        InTransaction(() =>
        {
            ExecuteNonQuery(
                "UPDATE assets SET file_name = @name, file_extension = @ext, kind = @kind, file_size = @size, last_known_path = @path, is_missing = @missing, last_verified_at = @verified WHERE id = @id",
                ("@id", assetId.ToString()),
                ("@name", fileName),
                ("@ext", ext),
                ("@kind", FormatEnum(kind)),
                ("@size", size),
                ("@path", fullPath),
                ("@missing", exists ? 0 : 1),
                ("@verified", FormatDate(now))
            );
            TouchProject(existing.ProjectId, now);
        });

        return GetAsset(assetId)!;
    }

    /// <summary>
    /// Removes the reference record from SQLite only. Never touches the original file on disk.
    /// </summary>
    public void DeleteAssetReference(Guid assetId)
    {
        var existing = GetAsset(assetId);
        InTransaction(() =>
        {
            ExecuteNonQuery("DELETE FROM assets WHERE id = @id", ("@id", assetId.ToString()));
            if (existing != null) TouchProject(existing.ProjectId, DateTimeOffset.UtcNow);
        });
    }

    public AssetConnections GetAssetConnections(Guid assetId)
    {
        var refScenes = QueryList("""
            SELECT s.id, s.project_id, s.order_index, s.title, s.summary, s.action, s.duration_seconds, s.status, s.location_id, s.created_at, s.modified_at
            FROM scenes s INNER JOIN scene_assets sa ON sa.scene_id = s.id
            WHERE sa.asset_id = @aid AND sa.role = 'reference'
            ORDER BY s.order_index ASC
            """, ReadScene, ("@aid", assetId.ToString()));

        var genScenes = QueryList("""
            SELECT s.id, s.project_id, s.order_index, s.title, s.summary, s.action, s.duration_seconds, s.status, s.location_id, s.created_at, s.modified_at
            FROM scenes s INNER JOIN scene_assets sa ON sa.scene_id = s.id
            WHERE sa.asset_id = @aid AND sa.role = 'generated'
            ORDER BY s.order_index ASC
            """, ReadScene, ("@aid", assetId.ToString()));

        var characters = QueryList("""
            SELECT c.id, c.project_id, c.name, c.appearance, c.clothing, c.notes, c.created_at, c.modified_at
            FROM characters c INNER JOIN character_assets ca ON ca.character_id = c.id
            WHERE ca.asset_id = @aid
            ORDER BY c.name COLLATE NOCASE ASC
            """, ReadCharacter, ("@aid", assetId.ToString()));

        var locations = QueryList("""
            SELECT l.id, l.project_id, l.name, l.summary, l.environment, l.lighting, l.created_at, l.modified_at
            FROM locations l INNER JOIN location_assets la ON la.location_id = l.id
            WHERE la.asset_id = @aid
            ORDER BY l.name COLLATE NOCASE ASC
            """, ReadLocation, ("@aid", assetId.ToString()));

        return new AssetConnections(refScenes, genScenes, characters, locations);
    }

    public static AssetKind DetectAssetKind(string filePath)
    {
        var ext = Path.GetExtension(filePath).ToLowerInvariant();
        return ext switch
        {
            ".mp4" or ".mov" or ".mkv" or ".avi" or ".webm" or ".m4v" or ".wmv" => AssetKind.Video,
            ".mp3" or ".wav" or ".aac" or ".flac" or ".m4a" or ".ogg" or ".wma" => AssetKind.Audio,
            _ => AssetKind.Image
        };
    }

    // MARK: - Private Helpers

    private Prompt CreatePromptInternal(Guid projectId, Guid? sceneId, string title, PromptType type, string text, DateTimeOffset now)
    {
        var prompt = new Prompt
        {
            Id = Guid.NewGuid(),
            ProjectId = projectId,
            SceneId = sceneId,
            Title = title,
            Type = type,
            Text = text, // verbatim
            CreatedAt = now,
            ModifiedAt = now
        };

        ExecuteNonQuery(
            "INSERT INTO prompts (id, project_id, scene_id, title, type, text, created_at, modified_at) VALUES (@id, @pid, @sid, @title, @type, @text, @created, @modified)",
            ("@id", prompt.Id.ToString()),
            ("@pid", projectId.ToString()),
            ("@sid", (object?)sceneId?.ToString() ?? DBNull.Value),
            ("@title", prompt.Title),
            ("@type", FormatEnum(prompt.Type)),
            ("@text", prompt.Text),
            ("@created", FormatDate(now)),
            ("@modified", FormatDate(now))
        );

        if (!string.IsNullOrEmpty(text))
        {
            AppendPromptVersionInternal(prompt.Id, text, now);
        }

        return prompt;
    }

    private void SavePromptInternal(Guid promptId, string title, PromptType type, Guid? sceneId, string text, DateTimeOffset now)
    {
        var current = GetPrompt(promptId);
        bool textChanged = current == null || current.Text != text;

        ExecuteNonQuery(
            "UPDATE prompts SET title = @title, type = @type, scene_id = @sid, text = @text, modified_at = @modified WHERE id = @id",
            ("@id", promptId.ToString()),
            ("@title", title),
            ("@type", FormatEnum(type)),
            ("@sid", (object?)sceneId?.ToString() ?? DBNull.Value),
            ("@text", text),
            ("@modified", FormatDate(now))
        );

        if (textChanged || (GetPromptVersions(promptId).Count == 0 && !string.IsNullOrEmpty(text)))
        {
            AppendPromptVersionInternal(promptId, text, now);
        }
    }

    private void AppendPromptVersionInternal(Guid promptId, string text, DateTimeOffset now)
    {
        var versions = GetPromptVersions(promptId);
        int nextVersion = versions.Count == 0 ? 1 : versions.Max(v => v.VersionNumber) + 1;
        ExecuteNonQuery(
            "INSERT INTO prompt_versions (id, prompt_id, version_number, text, created_at) VALUES (@id, @pid, @ver, @text, @created)",
            ("@id", Guid.NewGuid().ToString()),
            ("@pid", promptId.ToString()),
            ("@ver", nextVersion),
            ("@text", text),
            ("@created", FormatDate(now))
        );
    }

    private void PersistSceneOrder(Guid projectId, List<StoryScene> ordered)
    {
        var now = DateTimeOffset.UtcNow;
        InTransaction(() =>
        {
            for (int i = 0; i < ordered.Count; i++)
            {
                ExecuteNonQuery("UPDATE scenes SET order_index = @ord WHERE id = @id",
                    ("@ord", i), ("@id", ordered[i].Id.ToString()));
            }
            TouchProject(projectId, now);
        });
    }

    private void SetSceneCharactersInternal(Guid sceneId, Guid projectId, IEnumerable<Guid> characterIds)
    {
        ExecuteNonQuery("DELETE FROM scene_characters WHERE scene_id = @sid", ("@sid", sceneId.ToString()));
        var validIds = GetCharacters(projectId).Select(c => c.Id).ToHashSet();
        foreach (var cid in characterIds.Distinct())
        {
            if (validIds.Contains(cid))
            {
                ExecuteNonQuery("INSERT OR IGNORE INTO scene_characters (scene_id, character_id) VALUES (@sid, @cid)",
                    ("@sid", sceneId.ToString()), ("@cid", cid.ToString()));
            }
        }
    }

    private void AttachAssetToCharacterInternal(Guid characterId, Guid projectId, Guid assetId)
    {
        var asset = GetAsset(assetId);
        if (asset == null || asset.ProjectId != projectId || asset.Kind != AssetKind.Image) return;
        ExecuteNonQuery("INSERT OR IGNORE INTO character_assets (character_id, asset_id) VALUES (@cid, @aid)",
            ("@cid", characterId.ToString()), ("@aid", assetId.ToString()));
    }

    private void AttachAssetToLocationInternal(Guid locationId, Guid projectId, Guid assetId)
    {
        var asset = GetAsset(assetId);
        if (asset == null || asset.ProjectId != projectId || asset.Kind != AssetKind.Image) return;
        ExecuteNonQuery("INSERT OR IGNORE INTO location_assets (location_id, asset_id) VALUES (@lid, @aid)",
            ("@lid", locationId.ToString()), ("@aid", assetId.ToString()));
    }

    private void AttachAssetToSceneInternal(Guid sceneId, Guid projectId, Guid assetId, SceneAssetRole role)
    {
        var asset = GetAsset(assetId);
        if (asset == null || asset.ProjectId != projectId) return;
        ExecuteNonQuery("INSERT OR IGNORE INTO scene_assets (scene_id, asset_id, role) VALUES (@sid, @aid, @role)",
            ("@sid", sceneId.ToString()),
            ("@aid", assetId.ToString()),
            ("@role", role == SceneAssetRole.Reference ? "reference" : "generated"));
    }

    private Guid? ValidateLocationInProject(Guid? locationId, Guid projectId)
    {
        if (locationId is not { } lid) return null;
        var loc = GetLocation(lid);
        return loc != null && loc.ProjectId == projectId ? lid : null;
    }

    private Guid? ValidateSceneInProject(Guid? sceneId, Guid projectId)
    {
        if (sceneId is not { } sid) return null;
        var scene = GetScene(sid);
        return scene != null && scene.ProjectId == projectId ? sid : null;
    }

    private void TouchProject(Guid projectId, DateTimeOffset now)
    {
        ExecuteNonQuery("UPDATE projects SET modified_at = @modified WHERE id = @id",
            ("@id", projectId.ToString()), ("@modified", FormatDate(now)));
    }

    private void TouchCharacterAndProject(Guid characterId, Guid projectId)
    {
        var now = DateTimeOffset.UtcNow;
        ExecuteNonQuery("UPDATE characters SET modified_at = @modified WHERE id = @id",
            ("@id", characterId.ToString()), ("@modified", FormatDate(now)));
        TouchProject(projectId, now);
    }

    private void TouchLocationAndProject(Guid locationId, Guid projectId)
    {
        var now = DateTimeOffset.UtcNow;
        ExecuteNonQuery("UPDATE locations SET modified_at = @modified WHERE id = @id",
            ("@id", locationId.ToString()), ("@modified", FormatDate(now)));
        TouchProject(projectId, now);
    }

    private void TouchSceneAndProject(Guid sceneId, Guid projectId)
    {
        var now = DateTimeOffset.UtcNow;
        ExecuteNonQuery("UPDATE scenes SET modified_at = @modified WHERE id = @id",
            ("@id", sceneId.ToString()), ("@modified", FormatDate(now)));
        TouchProject(projectId, now);
    }

    private int Count(string table)
    {
        using var cmd = _connection.CreateCommand();
        cmd.CommandText = $"SELECT COUNT(*) FROM {table}";
        return Convert.ToInt32(cmd.ExecuteScalar(), CultureInfo.InvariantCulture);
    }

    private int CountWhere(string table, string projectId)
    {
        using var cmd = _connection.CreateCommand();
        cmd.CommandText = $"SELECT COUNT(*) FROM {table} WHERE project_id = @pid";
        cmd.Parameters.AddWithValue("@pid", projectId);
        return Convert.ToInt32(cmd.ExecuteScalar(), CultureInfo.InvariantCulture);
    }

    private void ExecuteNonQuery(string sql, params (string Name, object Value)[] parameters)
    {
        using var cmd = _connection.CreateCommand();
        cmd.CommandText = sql;
        foreach (var (name, value) in parameters)
        {
            cmd.Parameters.AddWithValue(name, value);
        }
        cmd.ExecuteNonQuery();
    }

    private List<T> QueryList<T>(string sql, Func<SqliteDataReader, T> map, params (string Name, object Value)[] parameters)
    {
        using var cmd = _connection.CreateCommand();
        cmd.CommandText = sql;
        foreach (var (name, value) in parameters)
        {
            cmd.Parameters.AddWithValue(name, value);
        }
        using var reader = cmd.ExecuteReader();
        var items = new List<T>();
        while (reader.Read())
        {
            items.Add(map(reader));
        }
        return items;
    }

    private T? QuerySingle<T>(string sql, Func<SqliteDataReader, T> map, params (string Name, object Value)[] parameters) where T : class
    {
        return QueryList(sql, map, parameters).FirstOrDefault();
    }

    private void InTransaction(Action action)
    {
        using var tx = _connection.BeginTransaction();
        action();
        tx.Commit();
    }

    private static string RequireNonEmpty(string value, string errorMessage)
    {
        var trimmed = (value ?? "").Trim();
        if (string.IsNullOrEmpty(trimmed))
        {
            throw new ValidationException(errorMessage);
        }
        return trimmed;
    }

    private static Project ReadProject(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        Name = r.GetString(1),
        Summary = r.GetString(2),
        Status = ParseProjectStatus(r.GetString(3)),
        CoverImagePath = r.IsDBNull(4) ? null : r.GetString(4),
        CreatedAt = ParseDate(r.GetString(5)),
        ModifiedAt = ParseDate(r.GetString(6))
    };

    private static StoryCharacter ReadCharacter(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        ProjectId = Guid.Parse(r.GetString(1)),
        Name = r.GetString(2),
        Appearance = r.GetString(3),
        Clothing = r.GetString(4),
        Notes = r.GetString(5),
        CreatedAt = ParseDate(r.GetString(6)),
        ModifiedAt = ParseDate(r.GetString(7))
    };

    private static StoryLocation ReadLocation(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        ProjectId = Guid.Parse(r.GetString(1)),
        Name = r.GetString(2),
        Summary = r.GetString(3),
        Environment = r.GetString(4),
        Lighting = r.GetString(5),
        CreatedAt = ParseDate(r.GetString(6)),
        ModifiedAt = ParseDate(r.GetString(7))
    };

    private static StoryScene ReadScene(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        ProjectId = Guid.Parse(r.GetString(1)),
        OrderIndex = r.GetInt32(2),
        Title = r.GetString(3),
        Summary = r.GetString(4),
        Action = r.GetString(5),
        DurationSeconds = r.GetDouble(6),
        Status = ParseSceneStatus(r.GetString(7)),
        LocationId = r.IsDBNull(8) ? null : Guid.Parse(r.GetString(8)),
        CreatedAt = ParseDate(r.GetString(9)),
        ModifiedAt = ParseDate(r.GetString(10))
    };

    private static Prompt ReadPrompt(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        ProjectId = Guid.Parse(r.GetString(1)),
        SceneId = r.IsDBNull(2) ? null : Guid.Parse(r.GetString(2)),
        Title = r.GetString(3),
        Type = ParsePromptType(r.GetString(4)),
        Text = r.GetString(5),
        CreatedAt = ParseDate(r.GetString(6)),
        ModifiedAt = ParseDate(r.GetString(7))
    };

    private static PromptVersion ReadPromptVersion(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        PromptId = Guid.Parse(r.GetString(1)),
        VersionNumber = r.GetInt32(2),
        Text = r.GetString(3),
        CreatedAt = ParseDate(r.GetString(4))
    };

    private static Asset ReadAsset(SqliteDataReader r) => new()
    {
        Id = Guid.Parse(r.GetString(0)),
        ProjectId = Guid.Parse(r.GetString(1)),
        FileName = r.GetString(2),
        FileExtension = r.GetString(3),
        Kind = ParseAssetKind(r.GetString(4)),
        FileSize = r.GetInt64(5),
        LastKnownPath = r.GetString(6),
        IsMissing = r.GetInt32(7) != 0,
        LastVerifiedAt = r.IsDBNull(8) ? null : ParseDate(r.GetString(8)),
        CreatedAt = ParseDate(r.GetString(9))
    };

    private static string FormatDate(DateTimeOffset dt) => dt.ToUniversalTime().ToString("O", CultureInfo.InvariantCulture);

    private static DateTimeOffset ParseDate(string raw) =>
        DateTimeOffset.Parse(raw, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind);

    private static string FormatEnum(ProjectStatus s) => s switch
    {
        ProjectStatus.Planning => "planning",
        ProjectStatus.InProgress => "inProgress",
        ProjectStatus.Completed => "completed",
        ProjectStatus.Archived => "archived",
        _ => "planning"
    };

    private static ProjectStatus ParseProjectStatus(string raw) => raw switch
    {
        "planning" => ProjectStatus.Planning,
        "inProgress" => ProjectStatus.InProgress,
        "completed" => ProjectStatus.Completed,
        "archived" => ProjectStatus.Archived,
        _ => ProjectStatus.Planning
    };

    private static string FormatEnum(SceneStatus s) => s switch
    {
        SceneStatus.Draft => "draft",
        SceneStatus.Ready => "ready",
        SceneStatus.Generated => "generated",
        SceneStatus.Approved => "approved",
        _ => "draft"
    };

    private static SceneStatus ParseSceneStatus(string raw) => raw switch
    {
        "draft" => SceneStatus.Draft,
        "ready" => SceneStatus.Ready,
        "generated" => SceneStatus.Generated,
        "approved" => SceneStatus.Approved,
        _ => SceneStatus.Draft
    };

    private static string FormatEnum(PromptType t) => t switch
    {
        PromptType.Image => "image",
        PromptType.Video => "video",
        PromptType.Negative => "negative",
        PromptType.Voiceover => "voiceover",
        _ => "image"
    };

    private static PromptType ParsePromptType(string raw) => raw switch
    {
        "image" => PromptType.Image,
        "video" => PromptType.Video,
        "negative" => PromptType.Negative,
        "voiceover" => PromptType.Voiceover,
        _ => PromptType.Image
    };

    private static string FormatEnum(AssetKind k) => k switch
    {
        AssetKind.Image => "image",
        AssetKind.Video => "video",
        AssetKind.Audio => "audio",
        _ => "image"
    };

    private static AssetKind ParseAssetKind(string raw) => raw switch
    {
        "image" => AssetKind.Image,
        "video" => AssetKind.Video,
        "audio" => AssetKind.Audio,
        _ => AssetKind.Image
    };

    public void Dispose() => _connection.Dispose();
}
