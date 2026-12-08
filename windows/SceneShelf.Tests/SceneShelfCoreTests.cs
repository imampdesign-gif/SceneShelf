using System.IO.Compression;
using System.Text.Json;
using SceneShelf.Core.Models;
using SceneShelf.Core.Persistence;
using SceneShelf.Core.Services;
using Xunit;

namespace SceneShelf.Tests;

public sealed class SceneShelfCoreTests : IDisposable
{
    private readonly string _tempDir;

    public SceneShelfCoreTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"SceneShelfWinTests-{Guid.NewGuid():N}");
        Directory.CreateDirectory(_tempDir);
    }

    public void Dispose()
    {
        try { Directory.Delete(_tempDir, recursive: true); } catch { /* ignore */ }
    }

    private string WriteSampleFile(string name, byte[]? bytes = null)
    {
        var path = Path.Combine(_tempDir, name);
        File.WriteAllBytes(path, bytes ?? [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
        return path;
    }

    [Fact]
    public void ProjectCrudValidationAndCascadeDelete()
    {
        using var store = SqliteLibraryStore.OpenInMemory();

        Assert.Throws<ValidationException>(() => store.CreateProject("   "));

        var p1 = store.CreateProject("  Neon Harbor ", " Cyber short ", ProjectStatus.InProgress);
        var p2 = store.CreateProject("Desert Run");
        Assert.Equal("Neon Harbor", p1.Name);
        Assert.Equal("Cyber short", p1.Summary);
        Assert.Equal(ProjectStatus.InProgress, p1.Status);

        var updated = store.UpdateProject(p1.Id, "Neon Harbor 2", "Updated", ProjectStatus.Completed, null);
        Assert.Equal("Neon Harbor 2", updated.Name);
        Assert.Equal(ProjectStatus.Completed, updated.Status);

        var img = WriteSampleFile("ref.png");
        var assets = store.ImportMediaReferences(p1.Id, [img]);
        var hero = store.CreateCharacter(p1.Id, "Mira", "Silver hair", referenceAssetIds: assets.Select(a => a.Id));
        var loc = store.CreateLocation(p1.Id, "Dock", referenceAssetIds: assets.Select(a => a.Id));
        store.CreateScene(p1.Id, "Arrival", characterIds: [hero.Id], locationId: loc.Id,
            promptTexts: new Dictionary<PromptType, string> { [PromptType.Image] = "Wide dock shot" });

        // Deleting p1 cascades to all its owned entities, preserves p2 and original disk file
        store.DeleteProject(p1.Id);

        Assert.Equal([p2.Id], store.GetProjects().Select(p => p.Id));
        Assert.Empty(store.GetCharacters());
        Assert.Empty(store.GetLocations());
        Assert.Empty(store.GetScenes());
        Assert.Empty(store.GetPrompts());
        Assert.Empty(store.GetAssets());
        Assert.True(File.Exists(img));
    }

    [Fact]
    public void CharacterAndLocationStayConsistentAndUnlinkSafely()
    {
        using var store = SqliteLibraryStore.OpenInMemory();
        var project = store.CreateProject("Consistency");

        var mira = store.CreateCharacter(project.Id, "Mira", "Amber eyes", "Black coat", "Calm");
        var alley = store.CreateLocation(project.Id, "Alley", "Narrow lane", "Wet brick", "Neon pink");

        var s1 = store.CreateScene(project.Id, "Scene A", characterIds: [mira.Id], locationId: alley.Id);
        var s2 = store.CreateScene(project.Id, "Scene B", characterIds: [mira.Id], locationId: alley.Id);

        Assert.Equal([s1.Id, s2.Id], store.GetScenesForCharacter(mira.Id).Select(s => s.Id));
        Assert.Equal([s1.Id, s2.Id], store.GetScenesForLocation(alley.Id).Select(s => s.Id));

        // Deleting character and location leaves scenes intact
        store.DeleteCharacter(mira.Id);
        store.DeleteLocation(alley.Id);

        var remaining = store.GetScenes(project.Id);
        Assert.Equal(2, remaining.Count);
        Assert.Empty(store.GetCharactersForScene(s1.Id));
        Assert.Null(remaining[0].LocationId);
    }

    [Fact]
    public void SceneOrderingDuplicateAndDeleteRenumbering()
    {
        using var store = SqliteLibraryStore.OpenInMemory();
        var project = store.CreateProject("Ordering");

        var s1 = store.CreateScene(project.Id, "One");
        var s2 = store.CreateScene(project.Id, "Two");
        var s3 = store.CreateScene(project.Id, "Three");

        store.MoveScene(s3.Id, -1); // [One, Three, Two]
        Assert.Equal(["One", "Three", "Two"], store.GetScenes(project.Id).Select(s => s.Title));

        store.ReorderScene(s2.Id, s1.Id); // [Two, One, Three]
        Assert.Equal(["Two", "One", "Three"], store.GetScenes(project.Id).Select(s => s.Title));

        var copy = store.DuplicateScene(s1.Id);
        Assert.Equal("One Copy", copy.Title);
        Assert.Equal(SceneStatus.Draft, copy.Status);
        Assert.Equal(["Two", "One", "One Copy", "Three"], store.GetScenes(project.Id).Select(s => s.Title));

        store.DeleteScene(s1.Id);
        var afterDelete = store.GetScenes(project.Id);
        Assert.Equal(["Two", "One Copy", "Three"], afterDelete.Select(s => s.Title));
        Assert.Equal([1, 2, 3], afterDelete.Select(s => s.SceneNumber));
    }

    [Fact]
    public void PromptSavesVerbatimAndRestoresVersionHistory()
    {
        using var store = SqliteLibraryStore.OpenInMemory();
        var project = store.CreateProject("Prompts");
        var scene = store.CreateScene(project.Id, "Shot");

        const string v1Text = "  keep exact spacing and punctuation!!  ";
        var prompt = store.CreatePrompt(project.Id, scene.Id, "  Hero Still ", PromptType.Image, v1Text);
        Assert.Equal("Hero Still", prompt.Title);
        Assert.Equal(v1Text, prompt.Text);

        var versions = store.GetPromptVersions(prompt.Id);
        Assert.Single(versions);
        Assert.Equal(1, versions[0].VersionNumber);

        store.SavePrompt(prompt.Id, "Hero Still", PromptType.Video, null, "Camera orbits slowly");
        Assert.Equal(2, store.GetPromptVersions(prompt.Id).Count);

        var v1Id = versions[0].Id;
        var restored = store.RestorePromptVersion(prompt.Id, v1Id);
        Assert.Equal(v1Text, restored.Text);
        Assert.Equal([3, 2, 1], store.GetPromptVersions(prompt.Id).Select(v => v.VersionNumber));
    }

    [Fact]
    public void AssetVerificationMissingDetectionRelinkAndCrossProjectGuard()
    {
        using var store = SqliteLibraryStore.OpenInMemory();
        var projectA = store.CreateProject("A");
        var projectB = store.CreateProject("B");

        var imgPath = WriteSampleFile("shot.png");
        var vidPath = WriteSampleFile("clip.mp4", [0x00, 0x01, 0x02]);
        var audPath = WriteSampleFile("vo.mp3", [0x49, 0x44, 0x33]);

        var assets = store.ImportMediaReferences(projectA.Id, [imgPath, vidPath, audPath]);
        Assert.Equal([AssetKind.Image, AssetKind.Video, AssetKind.Audio], assets.Select(a => a.Kind));
        Assert.All(assets, a => Assert.False(a.IsMissing));

        var sceneA = store.CreateScene(projectA.Id, "SA");
        var sceneB = store.CreateScene(projectB.Id, "SB");
        store.AttachAssetToScene(sceneA.Id, assets[0].Id, SceneAssetRole.Reference);
        // Cross-project attach is ignored
        store.AttachAssetToScene(sceneB.Id, assets[0].Id, SceneAssetRole.Reference);
        Assert.Empty(store.GetAssetsForScene(sceneB.Id, SceneAssetRole.Reference));

        // Simulate missing file
        File.Delete(imgPath);
        var report = store.VerifyAssets(projectA.Id);
        Assert.Equal(3, report.CheckedCount);
        Assert.Equal(2, report.AvailableCount);
        Assert.Equal(1, report.MissingCount);
        Assert.True(store.GetAsset(assets[0].Id)!.IsMissing);

        // Relink to new file preserves scene connection
        var replacement = WriteSampleFile("shot-v2.png");
        var relinked = store.RelinkAsset(assets[0].Id, replacement);
        Assert.False(relinked.IsMissing);
        Assert.Equal("shot-v2.png", relinked.FileName);
        Assert.Equal([assets[0].Id], store.GetAssetsForScene(sceneA.Id, SceneAssetRole.Reference).Select(a => a.Id));

        // Removing reference never deletes original file on disk
        store.DeleteAssetReference(assets[0].Id);
        Assert.True(File.Exists(replacement));
    }

    [Fact]
    public void PersistenceAcrossRestartAndExportsJsonMarkdownZip()
    {
        var dbPath = Path.Combine(_tempDir, "SceneShelf.db");
        var refImg = WriteSampleFile("mira.png");
        var missingImg = WriteSampleFile("gone.png");
        Guid projectId;

        using (var store = new SqliteLibraryStore(dbPath))
        {
            var project = store.CreateProject("Neon Harbor", "Short film", ProjectStatus.InProgress, refImg);
            projectId = project.Id;
            var imported = store.ImportMediaReferences(project.Id, [refImg, missingImg]);
            var mira = store.CreateCharacter(project.Id, "Mira", "Silver hair", referenceAssetIds: [imported[0].Id]);
            var pier = store.CreateLocation(project.Id, "Pier 9", lighting: "Foggy neon");

            var s1 = store.CreateScene(project.Id, "Arrival", characterIds: [mira.Id], locationId: pier.Id,
                promptTexts: new Dictionary<PromptType, string> { [PromptType.Image] = "Wide harbor" },
                generatedAssetIds: [imported[1].Id]);
            var s2 = store.CreateScene(project.Id, "Opening");
            store.MoveScene(s2.Id, -1); // Opening is Scene 1, Arrival is Scene 2
            _ = s1;
        }

        File.Delete(missingImg);

        // Reopen DB from disk
        using var reopened = new SqliteLibraryStore(dbPath);
        var loadedProject = reopened.GetProject(projectId);
        Assert.NotNull(loadedProject);
        Assert.Equal(["Opening", "Arrival"], reopened.GetScenes(projectId).Select(s => s.Title));

        var exportService = new ExportService(reopened);
        var jsonPath = Path.Combine(_tempDir, "export.json");
        var mdPath = Path.Combine(_tempDir, "export.md");
        var zipPath = Path.Combine(_tempDir, "export.zip");

        var payload = exportService.ExportProject(projectId, ExportFormat.Json, jsonPath);
        Assert.False(payload.MissingSummary.IncludesOriginalMediaFiles);
        Assert.Equal(1, payload.MissingSummary.MissingCount);
        Assert.Equal(["gone.png"], payload.MissingSummary.MissingAssets.Select(m => m.FileName));

        var jsonDoc = JsonDocument.Parse(File.ReadAllText(jsonPath));
        Assert.Equal(1, jsonDoc.RootElement.GetProperty("schemaVersion").GetInt32());
        Assert.Equal("Opening", jsonDoc.RootElement.GetProperty("scenes")[0].GetProperty("title").GetString());

        exportService.ExportProject(projectId, ExportFormat.Markdown, mdPath);
        var md = File.ReadAllText(mdPath);
        Assert.Contains("# Neon Harbor", md);
        Assert.Contains("Original Media Included in Export:** No", md);
        Assert.Contains("MISSING:** `gone.png`", md);

        exportService.ExportProject(projectId, ExportFormat.Zip, zipPath);
        using var archive = ZipFile.OpenRead(zipPath);
        var entryNames = archive.Entries.Select(e => e.Name).ToList();
        Assert.Contains("project.json", entryNames);
        Assert.Contains("project.md", entryNames);
        Assert.Contains("asset-references-report.md", entryNames);
        Assert.DoesNotContain("mira.png", entryNames);
    }

    [Fact]
    public void FiltersAndDisplayHelpersBehaveCorrectly()
    {
        Assert.Equal("NH", DisplayHelpers.GetMonogram("neon harbor"));
        Assert.Equal("5s", DisplayHelpers.FormatDuration(5));
        Assert.Equal("1m 15s", DisplayHelpers.FormatDuration(75));
        Assert.Equal("1 KB", DisplayHelpers.FormatFileSize(1024));

        var p1 = new Project { Name = "Alpha", Status = ProjectStatus.Planning, ModifiedAt = DateTimeOffset.UtcNow.AddHours(-2) };
        var p2 = new Project { Name = "Beta", Summary = "Harbor story", Status = ProjectStatus.Completed, ModifiedAt = DateTimeOffset.UtcNow };
        Assert.Equal(["Beta"], LibraryFilters.FilterProjects([p1, p2], "harbor", null, ProjectSortOrder.LastModified).Select(p => p.Name));
        Assert.Equal(["Alpha"], LibraryFilters.FilterProjects([p1, p2], "", ProjectStatus.Planning, ProjectSortOrder.Name).Select(p => p.Name));
    }

    [Fact]
    public void CrossPlatformJsonExportAndImportPreservesRelationshipsAndCamelCaseEnums()
    {
        using var store = SqliteLibraryStore.OpenInMemory();
        var existingImg = WriteSampleFile("local.png");

        // Simulate JSON exported by macOS SceneShelf (camelCase enums + ISO-8601)
        var macJson = $$"""
        {
          "schemaVersion": 1,
          "exportedAt": "2026-12-08T00:00:00Z",
          "appVersion": "1.0.0 (1)",
          "mediaStorageNotice": "References only",
          "project": {
            "id": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
            "name": "Mac Production",
            "summary": "From macOS",
            "status": "inProgress",
            "createdAt": "2026-12-08T00:00:00Z",
            "modifiedAt": "2026-12-08T00:00:00Z",
            "coverImage": { "status": "missing", "fileName": "cover.png", "lastKnownPath": "/Users/mac/cover.png" }
          },
          "characters": [
            {
              "id": "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
              "name": "Mira",
              "appearance": "Silver hair",
              "clothing": "Coat",
              "notes": "Calm",
              "createdAt": "2026-12-08T00:00:00Z",
              "modifiedAt": "2026-12-08T00:00:00Z",
              "referenceAssetIDs": ["dddddddd-dddd-dddd-dddd-dddddddddddd"],
              "linkedSceneIDs": ["cccccccc-cccc-cccc-cccc-cccccccccccc"]
            }
          ],
          "locations": [
            {
              "id": "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee",
              "name": "Harbor",
              "summary": "Dock",
              "environment": "Rain",
              "lighting": "Neon",
              "createdAt": "2026-12-08T00:00:00Z",
              "modifiedAt": "2026-12-08T00:00:00Z",
              "referenceAssetIDs": [],
              "linkedSceneIDs": ["cccccccc-cccc-cccc-cccc-cccccccccccc"]
            }
          ],
          "scenes": [
            {
              "id": "cccccccc-cccc-cccc-cccc-cccccccccccc",
              "sceneNumber": 1,
              "orderIndex": 0,
              "title": "Opening",
              "summary": "Wide shot",
              "action": "Pan",
              "durationSeconds": 6,
              "status": "approved",
              "createdAt": "2026-12-08T00:00:00Z",
              "modifiedAt": "2026-12-08T00:00:00Z",
              "characterIDs": ["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"],
              "locationID": "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee",
              "promptIDs": ["ffffffff-ffff-ffff-ffff-ffffffffffff"],
              "referenceAssetIDs": ["dddddddd-dddd-dddd-dddd-dddddddddddd"],
              "generatedAssetIDs": []
            }
          ],
          "prompts": [
            {
              "id": "ffffffff-ffff-ffff-ffff-ffffffffffff",
              "title": "Opening Image",
              "type": "image",
              "text": "v2 text",
              "sceneID": "cccccccc-cccc-cccc-cccc-cccccccccccc",
              "createdAt": "2026-12-08T00:00:00Z",
              "modifiedAt": "2026-12-08T00:00:00Z",
              "versions": [
                { "id": "11111111-1111-1111-1111-111111111111", "versionNumber": 1, "text": "v1 text", "createdAt": "2026-12-08T00:00:00Z" },
                { "id": "22222222-2222-2222-2222-222222222222", "versionNumber": 2, "text": "v2 text", "createdAt": "2026-12-08T00:00:00Z" }
              ]
            }
          ],
          "assets": [
            {
              "id": "dddddddd-dddd-dddd-dddd-dddddddddddd",
              "fileName": "local.png",
              "fileExtension": "png",
              "kind": "image",
              "fileSize": 8,
              "lastKnownPath": {{JsonSerializer.Serialize(existingImg)}},
              "isMissing": false,
              "availability": "available",
              "lastVerifiedAt": "2026-12-08T00:00:00Z",
              "createdAt": "2026-12-08T00:00:00Z",
              "referencedBySceneIDs": ["cccccccc-cccc-cccc-cccc-cccccccccccc"],
              "generatedForSceneIDs": [],
              "referencedByCharacterIDs": ["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"],
              "referencedByLocationIDs": []
            }
          ],
          "missingFilesSummary": {
            "totalAssetReferences": 1,
            "availableCount": 1,
            "missingCount": 0,
            "coverImageMissing": true,
            "includesOriginalMediaFiles": false,
            "missingAssets": []
          }
        }
        """;

        var importer = new ImportService(store);
        var imported = importer.ImportFromJson(macJson);

        Assert.Equal("Mac Production", imported.Project.Name);
        Assert.Equal(ProjectStatus.InProgress, imported.Project.Status);
        Assert.Equal(1, imported.TotalAssetCount);
        Assert.Equal(0, imported.MissingAssetCount);

        var scenes = store.GetScenes(imported.Project.Id);
        Assert.Single(scenes);
        Assert.Equal(SceneStatus.Approved, scenes[0].Status);
        Assert.Equal(["Mira"], store.GetCharactersForScene(scenes[0].Id).Select(c => c.Name));

        var prompts = store.GetPrompts(imported.Project.Id);
        Assert.Single(prompts);
        Assert.Equal([2, 1], store.GetPromptVersions(prompts[0].Id).Select(v => v.VersionNumber));

        // Verify Windows Export emits camelCase enums compatible with macOS
        var reExportedJson = new ExportService(store).EncodeJson(new ExportService(store).BuildPayload(imported.Project.Id));
        Assert.Contains("\"inProgress\"", reExportedJson);
        Assert.Contains("\"approved\"", reExportedJson);
    }
}
