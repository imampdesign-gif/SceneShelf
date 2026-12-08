using System.IO;
using System.Text.Json;
using System.Windows;
using Microsoft.Win32;

namespace SceneShelf.App.Themes;

public enum ThemePreference
{
    System,
    Light,
    Dark
}

public static class ThemeManager
{
    private sealed record AppSettings(string Theme);

    private static string SettingsPath =>
        Path.Combine(SceneShelf.Core.Persistence.SqliteLibraryStore.DefaultDirectory, "settings.json");

    public static ThemePreference LoadPreference()
    {
        try
        {
            if (File.Exists(SettingsPath))
            {
                var json = File.ReadAllText(SettingsPath);
                var parsed = JsonSerializer.Deserialize<AppSettings>(json);
                if (Enum.TryParse<ThemePreference>(parsed?.Theme, ignoreCase: true, out var pref))
                {
                    return pref;
                }
            }
        }
        catch { /* fall back to System */ }
        return ThemePreference.System;
    }

    public static void SaveAndApply(ThemePreference preference)
    {
        try
        {
            var dir = Path.GetDirectoryName(SettingsPath)!;
            Directory.CreateDirectory(dir);
            File.WriteAllText(SettingsPath, JsonSerializer.Serialize(new AppSettings(preference.ToString())));
        }
        catch { /* ignore settings persistence failure */ }

        Apply(preference);
    }

    public static void Apply(ThemePreference preference)
    {
        bool useDark = preference switch
        {
            ThemePreference.Dark => true,
            ThemePreference.Light => false,
            _ => IsWindowsDarkTheme()
        };

        var uri = new Uri(useDark ? "Themes/DarkTheme.xaml" : "Themes/LightTheme.xaml", UriKind.Relative);
        var themeDict = new ResourceDictionary { Source = uri };

        var merged = Application.Current.Resources.MergedDictionaries;
        if (merged.Count > 0)
        {
            merged[0] = themeDict;
        }
        else
        {
            merged.Add(themeDict);
        }
    }

    private static bool IsWindowsDarkTheme()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
            var val = key?.GetValue("AppsUseLightTheme");
            if (val is int i) return i == 0;
        }
        catch { /* default to light */ }
        return false;
    }
}
