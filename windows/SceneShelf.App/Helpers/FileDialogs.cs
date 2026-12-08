using System.Diagnostics;
using System.IO;
using System.Windows;
using Microsoft.Win32;
using SceneShelf.Core.Services;

namespace SceneShelf.App.Helpers;

public static class FileDialogs
{
    public const string ImageFilter = "Images (*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif|All Files (*.*)|*.*";
    public const string MediaFilter = "Media Files (*.png;*.jpg;*.jpeg;*.webp;*.mp4;*.mov;*.mkv;*.webm;*.mp3;*.wav;*.aac;*.m4a)|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif;*.mp4;*.mov;*.mkv;*.avi;*.webm;*.m4v;*.mp3;*.wav;*.aac;*.flac;*.m4a;*.ogg|Images|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif|Videos|*.mp4;*.mov;*.mkv;*.avi;*.webm;*.m4v|Audio|*.mp3;*.wav;*.aac;*.flac;*.m4a;*.ogg|All Files (*.*)|*.*";

    public static string? PickSingleImage(string title = "Choose Image")
    {
        var dlg = new OpenFileDialog
        {
            Title = title,
            Filter = ImageFilter,
            Multiselect = false,
            CheckFileExists = true
        };
        return dlg.ShowDialog() == true ? dlg.FileName : null;
    }

    public static string[] PickImages(string title = "Add Reference Images")
    {
        var dlg = new OpenFileDialog
        {
            Title = title,
            Filter = ImageFilter,
            Multiselect = true,
            CheckFileExists = true
        };
        return dlg.ShowDialog() == true ? dlg.FileNames : [];
    }

    public static string[] PickMediaFiles(string title = "Link Media Files", bool allowMultiple = true)
    {
        var dlg = new OpenFileDialog
        {
            Title = title,
            Filter = MediaFilter,
            Multiselect = allowMultiple,
            CheckFileExists = true
        };
        return dlg.ShowDialog() == true ? dlg.FileNames : [];
    }

    public static string? PickJsonImportFile()
    {
        var dlg = new OpenFileDialog
        {
            Title = "Import SceneShelf Project (JSON)",
            Filter = "SceneShelf JSON (*.json)|*.json|All Files (*.*)|*.*",
            Multiselect = false,
            CheckFileExists = true
        };
        return dlg.ShowDialog() == true ? dlg.FileName : null;
    }

    public static string? PickExportDestination(ExportFormat format, string projectName)
    {
        var baseName = ExportService.SanitizedFileName(projectName);
        var (ext, filter, suffix) = format switch
        {
            ExportFormat.Json => ("json", "JSON File (*.json)|*.json", ""),
            ExportFormat.Markdown => ("md", "Markdown File (*.md)|*.md", ""),
            ExportFormat.Zip => ("zip", "ZIP Archive (*.zip)|*.zip", "-export"),
            _ => ("zip", "ZIP Archive (*.zip)|*.zip", "-export")
        };

        var dlg = new SaveFileDialog
        {
            Title = $"Export {projectName}",
            Filter = filter,
            DefaultExt = ext,
            FileName = $"{baseName}{suffix}.{ext}",
            AddExtension = true
        };
        return dlg.ShowDialog() == true ? dlg.FileName : null;
    }

    public static void RevealInExplorer(string path)
    {
        if (string.IsNullOrWhiteSpace(path)) return;
        try
        {
            if (File.Exists(path))
            {
                Process.Start("explorer.exe", $"/select,\"{path}\"");
            }
            else if (Directory.Exists(path))
            {
                Process.Start("explorer.exe", $"\"{path}\"");
            }
        }
        catch { /* ignore explorer launch failure */ }
    }

    public static void CopyToClipboard(string text)
    {
        Clipboard.SetText(text ?? "");
    }
}
