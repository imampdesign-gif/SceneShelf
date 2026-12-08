using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Media.Imaging;
using SceneShelf.Core.Persistence;

namespace SceneShelf.App.Services;

/// <summary>
/// Generates and caches downsampled image thumbnails in %LocalAppData%\SceneShelf\Thumbnails
/// using BitmapCacheOption.OnLoad so original media files are never locked, moved or copied.
/// </summary>
public static class ThumbnailCacheService
{
    public static BitmapImage? LoadImageThumbnail(string? filePath, int decodePixelWidth = 480)
    {
        if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return null;

        try
        {
            var cachePath = GetCachePath(filePath, decodePixelWidth);
            if (File.Exists(cachePath))
            {
                return LoadBitmapFromDisk(cachePath, decodePixelWidth: 0);
            }

            var bmp = LoadBitmapFromDisk(filePath, decodePixelWidth);
            if (bmp != null)
            {
                SavePngToCache(bmp, cachePath);
            }
            return bmp;
        }
        catch
        {
            return null;
        }
    }

    public static BitmapImage? LoadFullImage(string? filePath, int maxWidth = 1800)
    {
        if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return null;
        try
        {
            return LoadBitmapFromDisk(filePath, maxWidth);
        }
        catch
        {
            return null;
        }
    }

    public static long GetDiskCacheSizeBytes()
    {
        var dir = SqliteLibraryStore.DefaultThumbnailCacheDirectory;
        if (!Directory.Exists(dir)) return 0;
        return Directory.EnumerateFiles(dir, "*", SearchOption.AllDirectories)
            .Sum(p => new FileInfo(p).Length);
    }

    public static void ClearCache()
    {
        var dir = SqliteLibraryStore.DefaultThumbnailCacheDirectory;
        if (Directory.Exists(dir))
        {
            try { Directory.Delete(dir, recursive: true); } catch { /* ignore locked cache file */ }
        }
    }

    private static BitmapImage? LoadBitmapFromDisk(string path, int decodePixelWidth)
    {
        var bitmap = new BitmapImage();
        bitmap.BeginInit();
        bitmap.CacheOption = BitmapCacheOption.OnLoad;
        bitmap.UriSource = new Uri(path, UriKind.Absolute);
        if (decodePixelWidth > 0)
        {
            bitmap.DecodePixelWidth = decodePixelWidth;
        }
        bitmap.EndInit();
        bitmap.Freeze();
        return bitmap;
    }

    private static void SavePngToCache(BitmapSource source, string cachePath)
    {
        try
        {
            var dir = Path.GetDirectoryName(cachePath)!;
            Directory.CreateDirectory(dir);
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(source));
            using var fs = File.Create(cachePath);
            encoder.Save(fs);
        }
        catch { /* cache write is best-effort */ }
    }

    private static string GetCachePath(string filePath, int decodePixelWidth)
    {
        var stamp = File.GetLastWriteTimeUtc(filePath).Ticks;
        var input = $"{filePath}|{stamp}|{decodePixelWidth}";
        var hash = SHA256.HashData(Encoding.UTF8.GetBytes(input));
        var hex = Convert.ToHexString(hash[..12]);
        return Path.Combine(SqliteLibraryStore.DefaultThumbnailCacheDirectory, $"{hex}.png");
    }
}
