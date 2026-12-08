using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using SceneShelf.Core.Models;

namespace SceneShelf.App.Helpers;

/// <summary>
/// Shared UI builders ensuring consistent spacing, typography, badges and colors across all views.
/// </summary>
public static class UiHelpers
{
    private static readonly Color[] TintPalette =
    [
        Color.FromRgb(91, 91, 214),   // Indigo
        Color.FromRgb(13, 148, 136),  // Teal
        Color.FromRgb(234, 88, 12),   // Orange
        Color.FromRgb(219, 39, 119),  // Pink
        Color.FromRgb(37, 99, 235),   // Blue
        Color.FromRgb(22, 163, 74),   // Green
        Color.FromRgb(147, 51, 234),  // Purple
        Color.FromRgb(161, 98, 7)     // Amber-brown
    ];

    public static Color TintForId(Guid id)
    {
        var b = id.ToByteArray();
        int idx = (b[0] ^ b[7] ^ b[15]) % TintPalette.Length;
        return TintPalette[idx];
    }

    public static Brush ResourceBrush(string key) =>
        (Brush)Application.Current.FindResource(key);

    public static Style ResourceStyle(string key) =>
        (Style)Application.Current.FindResource(key);

    public static Color StatusColor(ProjectStatus status) => status switch
    {
        ProjectStatus.Planning => Color.FromRgb(59, 130, 246),
        ProjectStatus.InProgress => Color.FromRgb(249, 115, 22),
        ProjectStatus.Completed => Color.FromRgb(34, 197, 94),
        ProjectStatus.Archived => Color.FromRgb(148, 163, 184),
        _ => Color.FromRgb(59, 130, 246)
    };

    public static Color SceneStatusColor(SceneStatus status) => status switch
    {
        SceneStatus.Draft => Color.FromRgb(148, 163, 184),
        SceneStatus.Ready => Color.FromRgb(59, 130, 246),
        SceneStatus.Generated => Color.FromRgb(249, 115, 22),
        SceneStatus.Approved => Color.FromRgb(34, 197, 94),
        _ => Color.FromRgb(148, 163, 184)
    };

    public static Color PromptTypeColor(PromptType type) => type switch
    {
        PromptType.Image => Color.FromRgb(59, 130, 246),
        PromptType.Video => Color.FromRgb(147, 51, 234),
        PromptType.Negative => Color.FromRgb(249, 115, 22),
        PromptType.Voiceover => Color.FromRgb(20, 184, 166),
        _ => Color.FromRgb(59, 130, 246)
    };

    public static Border CreateBadge(string text, Color dotColor)
    {
        var stack = new StackPanel { Orientation = Orientation.Horizontal };
        stack.Children.Add(new System.Windows.Shapes.Ellipse
        {
            Width = 7,
            Height = 7,
            Fill = new SolidColorBrush(dotColor),
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 0, 5, 0)
        });
        stack.Children.Add(new TextBlock
        {
            Text = text,
            FontSize = 11,
            FontWeight = FontWeights.SemiBold,
            Foreground = ResourceBrush("PrimaryTextBrush")
        });

        var border = new Border
        {
            CornerRadius = new CornerRadius(99),
            Padding = new Thickness(8, 3, 8, 3),
            Background = ResourceBrush("CardBgBrush"),
            BorderBrush = ResourceBrush("BorderBrushColor"),
            BorderThickness = new Thickness(1),
            Child = stack
        };
        return border;
    }

    public static Border CreateStatTile(string title, int value, Color accentColor, Action? onClick = null)
    {
        var root = new Border
        {
            Style = ResourceStyle("CardBorderStyle"),
            Padding = new Thickness(14),
            MinWidth = 175,
            Margin = new Thickness(0, 0, 12, 12),
            Cursor = onClick != null ? System.Windows.Input.Cursors.Hand : System.Windows.Input.Cursors.Arrow
        };

        var row = new DockPanel();
        var iconPill = new Border
        {
            Width = 34,
            Height = 34,
            CornerRadius = new CornerRadius(8),
            Background = new SolidColorBrush(Color.FromArgb(30, accentColor.R, accentColor.G, accentColor.B)),
            Margin = new Thickness(0, 0, 12, 0),
            Child = new TextBlock
            {
                Text = title[..1].ToUpperInvariant(),
                FontWeight = FontWeights.Bold,
                FontSize = 14,
                Foreground = new SolidColorBrush(accentColor),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            }
        };
        DockPanel.SetDock(iconPill, Dock.Left);
        row.Children.Add(iconPill);

        var textCol = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        textCol.Children.Add(new TextBlock
        {
            Text = value.ToString(),
            FontSize = 20,
            FontWeight = FontWeights.SemiBold,
            Foreground = ResourceBrush("PrimaryTextBrush")
        });
        textCol.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 12,
            Foreground = ResourceBrush("SecondaryTextBrush")
        });
        row.Children.Add(textCol);
        root.Child = row;

        if (onClick != null)
        {
            root.MouseLeftButtonUp += (_, _) => onClick();
        }
        return root;
    }

    public static UIElement CreateSectionHeader(string title, string? subtitle = null, UIElement? trailing = null)
    {
        var dock = new DockPanel { Margin = new Thickness(0, 0, 0, 10) };
        if (trailing != null)
        {
            DockPanel.SetDock(trailing, Dock.Right);
            dock.Children.Add(trailing);
        }

        var left = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        left.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 17,
            FontWeight = FontWeights.SemiBold,
            Foreground = ResourceBrush("PrimaryTextBrush")
        });
        if (!string.IsNullOrWhiteSpace(subtitle))
        {
            left.Children.Add(new TextBlock
            {
                Text = subtitle,
                FontSize = 13,
                Foreground = ResourceBrush("SecondaryTextBrush"),
                Margin = new Thickness(10, 3, 0, 0)
            });
        }
        dock.Children.Add(left);
        return dock;
    }

    public static UIElement CreateEmptyPanel(string title, string description, string? buttonText = null, Action? onAction = null)
    {
        var card = new Border
        {
            Style = ResourceStyle("CardBorderStyle"),
            Padding = new Thickness(28),
            HorizontalAlignment = HorizontalAlignment.Stretch
        };
        var stack = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, MaxWidth = 480 };
        stack.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 18,
            FontWeight = FontWeights.SemiBold,
            Foreground = ResourceBrush("PrimaryTextBrush"),
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 0, 0, 6)
        });
        stack.Children.Add(new TextBlock
        {
            Text = description,
            FontSize = 13,
            TextWrapping = TextWrapping.Wrap,
            TextAlignment = TextAlignment.Center,
            Foreground = ResourceBrush("SecondaryTextBrush"),
            Margin = new Thickness(0, 0, 0, buttonText != null ? 16 : 0)
        });
        if (buttonText != null && onAction != null)
        {
            var btn = new Button
            {
                Content = buttonText,
                Style = ResourceStyle("PrimaryButtonStyle"),
                HorizontalAlignment = HorizontalAlignment.Center
            };
            btn.Click += (_, _) => onAction();
            stack.Children.Add(btn);
        }
        card.Child = stack;
        return card;
    }

    public static bool ConfirmDelete(string title, string message)
    {
        return MessageBox.Show(
            message,
            title,
            MessageBoxButton.YesNo,
            MessageBoxImage.Warning,
            MessageBoxResult.No) == MessageBoxResult.Yes;
    }

    public static void ShowError(string title, Exception ex)
    {
        MessageBox.Show(ex.Message, title, MessageBoxButton.OK, MessageBoxImage.Error);
    }
}
