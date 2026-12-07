import SwiftUI
import SwiftData

/// Dedicated Prompt Manager workspace: filterable prompt list, large verbatim
/// editor and collapsible version history inspector.
struct PromptsWorkspaceView: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @Query private var prompts: [Prompt]
    @Query(sort: \Project.name) private var projects: [Project]

    @State private var searchText = ""
    @State private var projectFilterID: UUID?
    @State private var typeFilter: PromptType?
    @State private var sortOrder: PromptSortOrder = .lastModified
    @State private var isCreatingPrompt = false
    @State private var promptToDelete: Prompt?
    @State private var isHistoryPresented = true
    @State private var errorMessage: String?

    var body: some View {
        @Bindable var navigation = navigation
        let filter = PromptListFilter(
            searchText: searchText,
            projectID: projectFilterID,
            type: typeFilter,
            sortOrder: sortOrder
        )
        let visiblePrompts = filter.apply(to: prompts)
        let selectedPrompt = visiblePrompts.first { $0.id == navigation.selectedPromptID }
            ?? prompts.first { $0.id == navigation.selectedPromptID }

        Group {
            if projects.isEmpty {
                ContentUnavailableView {
                    Label("Create a Project First", systemImage: "folder.badge.plus")
                } description: {
                    Text("Prompts are linked to a project and optionally to a scene, with full version history.")
                } actions: {
                    Button("New Project") { navigation.isPresentingNewProject = true }
                        .buttonStyle(.borderedProminent)
                }
            } else if prompts.isEmpty {
                ContentUnavailableView {
                    Label("No Prompts Yet", systemImage: "text.quote")
                } description: {
                    Text("Create image, video, negative or voiceover prompts and track every revision.")
                } actions: {
                    Button("New Prompt") { isCreatingPrompt = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                HSplitView {
                    promptListPane(visiblePrompts: visiblePrompts, selection: $navigation.selectedPromptID)
                        .frame(minWidth: 250, idealWidth: 300, maxWidth: 380)

                    editorPane(selectedPrompt: selectedPrompt)
                        .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .navigationTitle("Prompts")
        .navigationSubtitle(subtitle(visible: visiblePrompts.count))
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search prompts")
        .toolbar {
            ToolbarItem {
                filterMenu
            }
            ToolbarItem {
                Button {
                    isHistoryPresented.toggle()
                } label: {
                    Label("Version History", systemImage: "clock.arrow.circlepath")
                }
                .disabled(selectedPrompt == nil)
                .help("Toggle version history inspector")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isCreatingPrompt = true
                } label: {
                    Label("New Prompt", systemImage: "plus")
                }
                .disabled(projects.isEmpty)
                .help("Create a new prompt")
            }
        }
        .inspector(isPresented: $isHistoryPresented) {
            PromptVersionHistoryPane(prompt: selectedPrompt) { version in
                guard let selectedPrompt else { return }
                restore(version: version, on: selectedPrompt)
            }
            .inspectorColumnWidth(min: 250, ideal: 290, max: 360)
        }
        .sheet(isPresented: $isCreatingPrompt) {
            NewPromptSheet(preselectedProject: selectedFilterProject, preselectedType: typeFilter ?? .image) { created in
                navigation.selectedPromptID = created.id
            }
        }
        .deletePromptConfirmation(prompt: $promptToDelete) { deleted in
            if navigation.selectedPromptID == deleted.id {
                navigation.selectedPromptID = nil
            }
        }
        .onAppear {
            if navigation.selectedPromptID == nil, let first = visiblePrompts.first {
                navigation.selectedPromptID = first.id
            }
        }
        .alert(
            "Action Failed",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func promptListPane(visiblePrompts: [Prompt], selection: Binding<UUID?>) -> some View {
        if visiblePrompts.isEmpty {
            ContentUnavailableView {
                Label("No Matching Prompts", systemImage: "magnifyingglass")
            } description: {
                Text("Try clearing search or filter criteria.")
            } actions: {
                Button("Clear Filters") {
                    searchText = ""
                    projectFilterID = nil
                    typeFilter = nil
                }
            }
        } else {
            List(visiblePrompts, selection: selection) { prompt in
                PromptListRow(prompt: prompt)
                    .tag(prompt.id)
                    .contextMenu {
                        Button("Copy Prompt Text", systemImage: "doc.on.doc") {
                            ClipboardHelper.copy(prompt.text)
                        }
                        Divider()
                        Button("Delete Prompt…", systemImage: "trash", role: .destructive) {
                            promptToDelete = prompt
                        }
                    }
            }
            .listStyle(.inset)
        }
    }

    @ViewBuilder
    private func editorPane(selectedPrompt: Prompt?) -> some View {
        if let selectedPrompt, selectedPrompt.modelContext != nil {
            PromptEditorPane(
                prompt: selectedPrompt,
                isHistoryPresented: $isHistoryPresented,
                onDelete: { promptToDelete = selectedPrompt }
            )
        } else {
            ContentUnavailableView {
                Label("Select a Prompt", systemImage: "text.quote")
            } description: {
                Text("Choose a prompt from the list to edit text, copy to clipboard or restore an earlier version.")
            }
        }
    }

    private var selectedFilterProject: Project? {
        guard let projectFilterID else { return nil }
        return projects.first { $0.id == projectFilterID }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(PromptSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)

            Picker("Type", selection: $typeFilter) {
                Text("All Types").tag(PromptType?.none)
                ForEach(PromptType.allCases) { item in
                    Label(item.title, systemImage: item.symbolName).tag(PromptType?.some(item))
                }
            }
            .pickerStyle(.inline)

            Picker("Project", selection: $projectFilterID) {
                Text("All Projects").tag(UUID?.none)
                ForEach(projects) { project in
                    Text(project.name).tag(UUID?.some(project.id))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Filter & Sort", systemImage: (projectFilterID == nil && typeFilter == nil)
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .help("Filter by type or project and sort")
    }

    private func restore(version: PromptVersion, on prompt: Prompt) {
        do {
            try PromptService(context: modelContext).restoreVersion(version, on: prompt)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func subtitle(visible: Int) -> String {
        if visible == prompts.count {
            return "\(prompts.count) \(prompts.count == 1 ? "prompt" : "prompts")"
        }
        return "\(visible) of \(prompts.count) prompts"
    }
}
