using System.Globalization;
using SceneShelf.Core.Models;

namespace SceneShelf.Core.Services;

public enum ProjectSortOrder { LastModified, Name, Created }
public enum LibrarySortOrder { Name, LastModified, Created }
public enum PromptSortOrder { LastModified, Title, Created }
public enum AssetSortOrder { Newest, Name, Size, Kind }
public enum AssetAvailabilityFilter { All, Available, Missing }

public static class DisplayHelpers
{
    public static string GetMonogram(string value)
    {
        if (string.IsNullOrWhiteSpace(value)) return "?";
        var parts = value.Split([' ', '-', '—'], StringSplitOptions.RemoveEmptyEntries);
        var chars = parts.Take(2).Select(p => char.ToUpperInvariant(p[0])).ToArray();
        return chars.Length == 0 ? "?" : new string(chars);
    }

    public static string GetGreeting(DateTimeOffset now) => now.LocalDateTime.Hour switch
    {
        >= 5 and < 12 => "Good morning",
        >= 12 and < 17 => "Good afternoon",
        >= 17 and < 22 => "Good evening",
        _ => "Welcome back"
    };

    public static string FormatRelativeDate(DateTimeOffset date, DateTimeOffset? now = null)
    {
        var diff = (now ?? DateTimeOffset.UtcNow) - date;
        if (diff.TotalSeconds < 60) return "Just now";
        if (diff.TotalMinutes < 60) return $"{(int)diff.TotalMinutes}m ago";
        if (diff.TotalHours < 24) return $"{(int)diff.TotalHours}h ago";
        if (diff.TotalDays < 7) return $"{(int)diff.TotalDays}d ago";
        return date.LocalDateTime.ToString("MMM d, yyyy", CultureInfo.InvariantCulture);
    }

    public static string FormatFileSize(long bytes)
    {
        if (bytes <= 0) return "—";
        string[] units = ["B", "KB", "MB", "GB", "TB"];
        double size = bytes;
        int unit = 0;
        while (size >= 1024 && unit < units.Length - 1)
        {
            size /= 1024;
            unit++;
        }
        return unit == 0 ? $"{bytes} B" : $"{size:0.#} {units[unit]}";
    }

    public static string FormatDuration(double seconds)
    {
        if (seconds <= 0 || double.IsNaN(seconds) || double.IsInfinity(seconds)) return "—";
        var rounded = Math.Round(seconds * 10) / 10.0;
        if (rounded < 60)
        {
            return Math.Abs(rounded % 1) < 0.001
                ? $"{(int)rounded}s"
                : string.Format(CultureInfo.InvariantCulture, "{0:0.0}s", rounded);
        }
        int total = (int)Math.Round(rounded);
        int min = total / 60;
        int sec = total % 60;
        return sec == 0 ? $"{min}m" : $"{min}m {sec}s";
    }
}

public static class LibraryFilters
{
    public static List<Project> FilterProjects(IEnumerable<Project> projects, string search, ProjectStatus? status, ProjectSortOrder sort)
    {
        var q = (search ?? "").Trim();
        var filtered = projects.Where(p =>
            (status == null || p.Status == status) &&
            (string.IsNullOrEmpty(q) ||
             p.Name.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             p.Summary.Contains(q, StringComparison.OrdinalIgnoreCase)));

        return sort switch
        {
            ProjectSortOrder.LastModified => filtered.OrderByDescending(p => p.ModifiedAt).ToList(),
            ProjectSortOrder.Created => filtered.OrderByDescending(p => p.CreatedAt).ToList(),
            ProjectSortOrder.Name => filtered.OrderBy(p => p.Name, StringComparer.OrdinalIgnoreCase).ToList(),
            _ => filtered.ToList()
        };
    }

    public static List<StoryCharacter> FilterCharacters(IEnumerable<StoryCharacter> items, string search, Guid? projectId, LibrarySortOrder sort)
    {
        var q = (search ?? "").Trim();
        var filtered = items.Where(c =>
            (projectId == null || c.ProjectId == projectId) &&
            (string.IsNullOrEmpty(q) ||
             c.Name.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             c.Appearance.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             c.Clothing.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             c.Notes.Contains(q, StringComparison.OrdinalIgnoreCase)));

        return sort switch
        {
            LibrarySortOrder.Name => filtered.OrderBy(c => c.Name, StringComparer.OrdinalIgnoreCase).ToList(),
            LibrarySortOrder.LastModified => filtered.OrderByDescending(c => c.ModifiedAt).ToList(),
            LibrarySortOrder.Created => filtered.OrderByDescending(c => c.CreatedAt).ToList(),
            _ => filtered.ToList()
        };
    }

    public static List<StoryLocation> FilterLocations(IEnumerable<StoryLocation> items, string search, Guid? projectId, LibrarySortOrder sort)
    {
        var q = (search ?? "").Trim();
        var filtered = items.Where(l =>
            (projectId == null || l.ProjectId == projectId) &&
            (string.IsNullOrEmpty(q) ||
             l.Name.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             l.Summary.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             l.Environment.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             l.Lighting.Contains(q, StringComparison.OrdinalIgnoreCase)));

        return sort switch
        {
            LibrarySortOrder.Name => filtered.OrderBy(l => l.Name, StringComparer.OrdinalIgnoreCase).ToList(),
            LibrarySortOrder.LastModified => filtered.OrderByDescending(l => l.ModifiedAt).ToList(),
            LibrarySortOrder.Created => filtered.OrderByDescending(l => l.CreatedAt).ToList(),
            _ => filtered.ToList()
        };
    }

    public static List<Prompt> FilterPrompts(IEnumerable<Prompt> items, string search, Guid? projectId, PromptType? type, PromptSortOrder sort)
    {
        var q = (search ?? "").Trim();
        var filtered = items.Where(p =>
            (projectId == null || p.ProjectId == projectId) &&
            (type == null || p.Type == type) &&
            (string.IsNullOrEmpty(q) ||
             p.Title.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             p.Text.Contains(q, StringComparison.OrdinalIgnoreCase)));

        return sort switch
        {
            PromptSortOrder.LastModified => filtered.OrderByDescending(p => p.ModifiedAt).ToList(),
            PromptSortOrder.Created => filtered.OrderByDescending(p => p.CreatedAt).ToList(),
            PromptSortOrder.Title => filtered.OrderBy(p => p.Title, StringComparer.OrdinalIgnoreCase).ToList(),
            _ => filtered.ToList()
        };
    }

    public static List<Asset> FilterAssets(
        IEnumerable<Asset> items,
        string search,
        Guid? projectId,
        AssetKind? kind,
        AssetAvailabilityFilter availability,
        AssetSortOrder sort)
    {
        var q = (search ?? "").Trim();
        var filtered = items.Where(a =>
            (projectId == null || a.ProjectId == projectId) &&
            (kind == null || a.Kind == kind) &&
            (availability == AssetAvailabilityFilter.All ||
             (availability == AssetAvailabilityFilter.Available && !a.IsMissing) ||
             (availability == AssetAvailabilityFilter.Missing && a.IsMissing)) &&
            (string.IsNullOrEmpty(q) ||
             a.FileName.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             a.FileExtension.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             a.LastKnownPath.Contains(q, StringComparison.OrdinalIgnoreCase)));

        return sort switch
        {
            AssetSortOrder.Newest => filtered.OrderByDescending(a => a.CreatedAt).ToList(),
            AssetSortOrder.Name => filtered.OrderBy(a => a.FileName, StringComparer.OrdinalIgnoreCase).ToList(),
            AssetSortOrder.Size => filtered.OrderByDescending(a => a.FileSize).ToList(),
            AssetSortOrder.Kind => filtered.OrderBy(a => a.Kind.ToTitle(), StringComparer.OrdinalIgnoreCase)
                                           .ThenBy(a => a.FileName, StringComparer.OrdinalIgnoreCase).ToList(),
            _ => filtered.ToList()
        };
    }
}
