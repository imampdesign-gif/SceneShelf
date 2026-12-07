import SwiftUI

extension ProjectStatus {
    var tint: Color {
        switch self {
        case .planning: return .blue
        case .inProgress: return .orange
        case .completed: return .green
        case .archived: return .gray
        }
    }
}

/// Capsule label showing a project's status.
struct StatusBadge: View {
    let status: ProjectStatus

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(status.tint)
                .frame(width: 6, height: 6)
            Text(status.title)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(status.title)")
    }
}

/// Placeholder cover drawn from the project's name until a cover image is set (Phase 2).
struct ProjectCoverView: View {
    let project: Project

    var body: some View {
        let tint = ProjectTint.color(for: project.id)
        ZStack {
            Rectangle()
                .fill(tint.opacity(0.13))
            FilmPerforations(tint: tint)
            Text(project.monogram)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
        .accessibilityHidden(true)
    }
}

/// Subtle film-strip perforations along the top and bottom edges.
private struct FilmPerforations: View {
    let tint: Color

    var body: some View {
        VStack {
            row
            Spacer()
            row
        }
        .padding(.vertical, 6)
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(0..<14, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 8, height: 5)
            }
        }
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Project card used on the dashboard and project list.
struct ProjectCard: View {
    let project: Project
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProjectCoverView(project: project)
                .frame(maxWidth: .infinity)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    StatusBadge(status: project.status)
                        .padding(Spacing.s)
                }
                .overlay(alignment: .bottom) {
                    Divider()
                }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(project.summary.isEmpty ? "No description" : project.summary)
                    .font(.callout)
                    .foregroundStyle(project.summary.isEmpty ? HierarchicalShapeStyle.tertiary : HierarchicalShapeStyle.secondary)
                    .lineLimit(2, reservesSpace: true)

                HStack(spacing: Spacing.m) {
                    MetricLabel(value: project.scenes.count, symbolName: "film.stack", label: "scenes")
                    MetricLabel(value: project.characters.count, symbolName: "person.2", label: "characters")
                    MetricLabel(value: project.assets.count, symbolName: "photo", label: "assets")
                    Spacer(minLength: Spacing.xs)
                    Text(project.modifiedAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .help(project.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                }
                .padding(.top, Spacing.xxs)
            }
            .padding(Spacing.m)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .cardSurface(isHighlighted: isHovering)
        .shadow(color: .black.opacity(isHovering ? 0.08 : 0), radius: 10, y: 3)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .accessibilityElement(children: .combine)
    }
}
