import SwiftUI
import SwiftData

/// Sheet for creating a new project.
struct NewProjectSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var summary = ""
    @State private var status: ProjectStatus = .planning
    @State private var errorMessage: String?
    @FocusState private var isNameFocused: Bool

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            footer
        }
        .frame(width: 500)
        .onAppear { isNameFocused = true }
        .alert(
            "Couldn't Create Project",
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

    private var header: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("New Project")
                    .font(.headline)
                Text("Set up a production workspace. You can change these details later.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var form: some View {
        Form {
            TextField("Name", text: $name, prompt: Text("e.g. Neon Harbor — Episode 1"))
                .focused($isNameFocused)
            TextField("Description", text: $summary, prompt: Text("Logline, visual style or goals"), axis: .vertical)
                .lineLimit(3...6)
            Picker("Status", selection: $status) {
                ForEach(ProjectStatus.allCases) { status in
                    Label(status.title, systemImage: status.symbolName).tag(status)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(minHeight: 230)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Create Project", action: create)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canCreate)
        }
        .padding(Spacing.l)
    }

    private func create() {
        do {
            try ProjectService(context: modelContext).createProject(name: name, summary: summary, status: status)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
