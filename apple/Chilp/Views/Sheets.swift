import SwiftUI

/// Settings rises from the bottom as a sheet. Only settings that already work are shown.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Settings").font(Face.serif(26, bold: true)).foregroundStyle(Ink.ink)
                Spacer()
                Button { dismiss() } label: { ChipIcon(systemName: "xmark") }.buttonStyle(Press()).accessibilityLabel("Close")
            }
            .padding(.bottom, 14)

            SectionHeading(icon: "mic", text: "Voice").padding(.leading, 4).padding(.bottom, 6)
            VStack(spacing: 0) {
                row("Language", "English")
                divider
                row("Speech", speechStatus)
                divider
                row("Language model", model.modelStatus)
            }
            .frost(18)

            SectionHeading(icon: "tray.full", text: "Your notes").padding(.leading, 4).padding(.top, 18).padding(.bottom, 6)
            VStack(spacing: 0) {
                ShareLink(item: exportText) {
                    HStack {
                        Text("Export all notes").font(Face.ui(15)).foregroundStyle(Ink.ink)
                        Spacer()
                        Image(systemName: "square.and.arrow.up").font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.chevron)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 48)
                }
                divider
                Button { confirmDelete = true } label: {
                    HStack {
                        Text("Delete all notes").font(Face.ui(15)).foregroundStyle(Ink.live)
                        Spacer()
                    }
                    .padding(.horizontal, 16).frame(minHeight: 48)
                }
            }
            .frost(18)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Ink.paper)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(28)
        .presentationDragIndicator(.visible)
        .presentationBackground(Ink.paper)
        .alert("Delete every note?", isPresented: $confirmDelete) {
            Button("Delete all", role: .destructive) { model.deleteAll(); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This removes all notes from this phone and cannot be undone.") }
    }

    var divider: some View { Rectangle().fill(Ink.ink.opacity(0.08)).frame(height: 1) }

    var speechStatus: String {
        if case .error(let e) = model.phase { return e }
        return model.phase == .booting ? "Getting ready" : "Ready"
    }

    var exportText: String {
        model.notes.map { n in
            "# " + n.title + " (" + n.folder + ")\n" + n.list.items.map { ($0.checked ? "[x] " : "[ ] ") + $0.name }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(Face.ui(15)).foregroundStyle(Ink.ink)
            Spacer()
            Text(value).font(Face.ui(13.5)).foregroundStyle(Ink.soft).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 48)
    }
}

/// New folder: the drawn folder opens as the sheet comes up and stays open.
struct NewFolderSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var opened = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("New folder").font(Face.serif(26, bold: true)).foregroundStyle(Ink.ink)
                Spacer()
                Button { dismiss() } label: { ChipIcon(systemName: "xmark") }.buttonStyle(Press()).accessibilityLabel("Close")
            }
            FolderGlyph(cards: [], count: 0, size: 120, open: opened).padding(.top, 10)
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.leading, 4)
                TextField("Recipes", text: $name)
                    .font(Face.ui(17)).foregroundStyle(Ink.ink)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(create)
                    .padding(.horizontal, 16).frame(height: 50)
                    .frost(16)
            }
            .padding(.top, 14)
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text("Cancel").font(Face.ui(16, .semibold)).foregroundStyle(Ink.ink)
                        .frame(maxWidth: .infinity).frame(height: 52).frost(26)
                }
                Button(action: create) {
                    Text("Create").font(Face.ui(16, .semibold)).foregroundStyle(Ink.paper)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(Ink.ink.opacity(trimmed.isEmpty ? 0.4 : 1), in: Capsule())
                }
                .disabled(trimmed.isEmpty)
            }
            .buttonStyle(Press(scale: 0.97))
            .padding(.top, 18)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Ink.paper)
        .presentationDetents([.height(420)])
        .presentationCornerRadius(28)
        .presentationDragIndicator(.visible)
        .presentationBackground(Ink.paper)
        .onAppear { opened = true; focused = true }
    }

    var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    func create() {
        guard !trimmed.isEmpty else { return }
        model.addFolder(trimmed)
        dismiss()
    }
}
