# SceneShelf

**Creative production, organized.**

SceneShelf is a local-first production asset organizer for AI video creators, available for **macOS** (SwiftUI + SwiftData, macOS 14+, Apple Silicon) and **Windows** (.NET 8 WPF + SQLite, Windows 10/11). Your media files are referenced where they already are, and are never moved, renamed or copied.

## Status

| Phase | Scope | State |
|---|---|---|
| 1 | Foundation: project setup, SwiftData, navigation, sidebar, dashboard | Done (checked in CI) |
| 2 | Project management: CRUD, cover bookmarks, detail workspace, inspector | Done (checked in CI) |
| 3 | Characters & locations: CRUD, consistency, multi-image references | Done (checked in CI) |
| 4 | Scene manager: CRUD, ordering, cast/location, list & storyboard views | Done (checked in CI) |
| 5 | Prompt manager: 4 prompt types, verbatim editor, clipboard, version history | Done (checked in CI) |
| 6 | Asset manager: security-scoped bookmarks, thumbnails, preview, relink | Done (checked in CI) |
| 7 | Export: JSON, Markdown and ZIP packages with missing-file reporting | Done (checked in CI) |
| 8 | Quality assurance: end-to-end persistence, permissions, UI polish | Done (checked in CI) |

## Building

### macOS

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open SceneShelf.xcodeproj
```

Command line:

```sh
xcodebuild test -project SceneShelf.xcodeproj -scheme SceneShelf -destination 'platform=macOS,arch=arm64'
```

Requirements: Xcode 16 or later, macOS 14 or later, Apple Silicon.

### Windows

The Windows desktop app lives in `windows/` (`.NET 8` WPF + SQLite):

```powershell
cd windows
dotnet restore SceneShelf.sln
dotnet build SceneShelf.sln -m:1
dotnet test SceneShelf.Tests\SceneShelf.Tests.csproj
```

Requirements: .NET 8 SDK on Windows 10/11.`.github/workflows/build-windows.yml` also builds, tests and publishes a self-contained `SceneShelf-windows` artifact on `windows-latest`.

## Continuous integration

`.github/workflows/build.yml` runs on a GitHub-hosted macOS runner for every push to `main`. It:

1. Generates the project with XcodeGen.
2. Builds and runs the unit tests (schema, relationships, delete rules, persistence across reopen, filtering).
3. Builds a Release `.app` (ad-hoc signed) and uploads it as the `SceneShelf-app` artifact.

### Running the CI build on a Mac

The artifact is ad-hoc signed, not notarized, so Gatekeeper blocks it the first time. After unzipping, run:

```sh
xattr -dr com.apple.quarantine SceneShelf.app
```

or Control-click the app → **Open**.

## Project structure

```
SceneShelf/
├── App/            App entry, model container, navigation state
├── Models/         SwiftData models + versioned schema
├── Services/       Persistence logic kept out of views
├── ViewModels/     Pure, testable presentation logic
├── Views/          Sidebar, Dashboard, Projects, Settings, Shared
├── Components/     Reusable UI building blocks
├── Utilities/      Design system and display helpers
└── Resources/      Asset catalog, entitlements
SceneShelfTests/    XCTest unit tests
```

## Data model notes

- Model types are named `StoryCharacter`, `StoryLocation` and `StoryScene`, so they don't clash with `Swift.Character` and SwiftUI's `Scene`.
- A project **cascades** deletes to everything it owns. Shared links (scene ↔ character, scene → location, scene ↔ asset, scene → prompt) use **nullify**, so deleting a character never deletes a scene.
- Scene prompts are `Prompt` records, not plain strings, so the scene editor and Prompt Manager share one source of truth with version history.
- **macOS & Windows JSON portability:** Exported `.json` project files share `schemaVersion: 1` across macOS and Windows and can be imported back via **Import JSON…** (`⇧⌘I` on macOS).

## Releases

Pushing a version tag (for example `v1.0.0`) runs `.github/workflows/release.yml`, testing both platforms and publishing macOS (`.dmg` + `.zip`) and Windows (`-Windows-x64.zip`) downloads on the GitHub **Releases** page.
