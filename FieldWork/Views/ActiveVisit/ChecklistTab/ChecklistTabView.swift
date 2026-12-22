import SwiftUI
import SwiftData
import PhotosUI

struct ChecklistTabView: View {
    @Bindable var viewModel: ActiveVisitViewModel
    @Environment(\.modelContext) private var modelContext
    @State private var photoItem: CachedChecklistItem?

    var body: some View {
        ScrollView {
            if viewModel.checklistItems.isEmpty {
                ContentUnavailableView(
                    "No Checklist",
                    systemImage: "checklist",
                    description: Text("No checklist template configured for this service.")
                )
                .padding(.top, 60)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(groupedSections, id: \.0) { section, items in
                        if let section {
                            Text(section)
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal)
                                .padding(.top, 16)
                                .padding(.bottom, 4)
                        }

                        ForEach(items, id: \.itemId) { item in
                            checklistRow(for: item)
                            Divider()
                                .padding(.leading)
                        }
                    }
                }
                .padding(.vertical)
            }
        }
        .checklistPhotoCapture(item: $photoItem) { image, item in
            viewModel.saveChecklistPhoto(image, item: item, context: modelContext)
        }
    }

    @ViewBuilder
    private func checklistRow(for item: CachedChecklistItem) -> some View {
        let isReadOnly = viewModel.booking.visitStatus == "completed"
        let isPassFail = !["toggle", "checkbox", "single_select", "text"].contains(item.fieldType)

        VStack(alignment: .leading, spacing: 0) {
            fieldRow(for: item, isReadOnly: isReadOnly)
            // The pass/fail row has the chip next to its buttons; every other type gets it underneath
            if item.requiresPhoto && !isPassFail {
                photoChip(for: item, isReadOnly: isReadOnly)
                    .padding(.horizontal)
                    .padding(.bottom, 10)
            }
        }
    }

    private func photoChip(for item: CachedChecklistItem, isReadOnly: Bool) -> some View {
        ChecklistPhotoChip(
            photoCount: viewModel.checklistPhotoCount(item),
            isRequired: item.requiresPhoto,
            onTap: { if !isReadOnly { photoItem = item } }
        )
    }

    @ViewBuilder
    private func fieldRow(for item: CachedChecklistItem, isReadOnly: Bool) -> some View {
        switch item.fieldType {
        case "toggle", "checkbox":
            ChecklistToggleRow(
                item: item,
                isReadOnly: isReadOnly,
                onUpdate: { status, responseValue in
                    viewModel.updateChecklistItem(
                        item,
                        status: status,
                        responseValue: responseValue,
                        context: modelContext
                    )
                }
            )

        case "single_select":
            ChecklistPickerRow(
                item: item,
                isReadOnly: isReadOnly,
                onUpdate: { status, responseValue in
                    viewModel.updateChecklistItem(
                        item,
                        status: status,
                        responseValue: responseValue,
                        context: modelContext
                    )
                }
            )

        case "text":
            ChecklistTextRow(
                item: item,
                isReadOnly: isReadOnly,
                onUpdate: { status, responseValue in
                    viewModel.updateChecklistItem(
                        item,
                        status: status,
                        responseValue: responseValue,
                        context: modelContext
                    )
                }
            )

        default: // "pass_fail" and any unknown types
            ChecklistPassFailRow(
                item: item,
                isReadOnly: isReadOnly,
                onStatusChange: { status in
                    viewModel.updateChecklistItem(
                        item,
                        status: status,
                        context: modelContext
                    )
                },
                onNotesChange: { notes in
                    viewModel.updateChecklistItem(
                        item,
                        status: item.status,
                        notes: notes,
                        context: modelContext
                    )
                },
                photoChip: item.requiresPhoto ? AnyView(photoChip(for: item, isReadOnly: isReadOnly)) : nil,
                onTakePhoto: isReadOnly ? nil : { photoItem = item }
            )
        }
    }

    private var groupedSections: [(String?, [CachedChecklistItem])] {
        let grouped = Dictionary(grouping: viewModel.checklistItems) { $0.section }
        let sortedKeys = grouped.keys.sorted { ($0 ?? "") < ($1 ?? "") }
        return sortedKeys.map { key in (key, grouped[key]!.sorted { $0.displayOrder < $1.displayOrder }) }
    }
}

// MARK: - Pass/Fail Row (original behavior, refactored)

struct ChecklistPassFailRow: View {
    let item: CachedChecklistItem
    let isReadOnly: Bool
    let onStatusChange: (String) -> Void
    let onNotesChange: (String) -> Void
    let photoChip: AnyView?
    var onTakePhoto: (() -> Void)? = nil

    @State private var showNotes = false
    @State private var notesText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                // The whole row is the tap target (gloves): tap to tick, tap again to clear.
                // Fail / skip / N/A / notes stay in the menu on the right.
                Button {
                    onStatusChange(item.status == "passed" ? "pending" : "passed")
                } label: {
                    HStack(spacing: 12) {
                        statusIcon
                            .font(.title2)
                            .frame(width: 32)

                        Text(item.label)
                            .font(.body)
                            .strikethrough(item.status == "skipped" || item.status == "not_applicable")
                            .foregroundStyle(item.status == "skipped" ? Color.sfInkMuted : Color.sfInk)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isReadOnly)
                .accessibilityAddTraits(item.status == "passed" ? .isSelected : [])

                if let photoChip {
                    photoChip
                }

                if !isReadOnly {
                    Menu {
                        Button { onStatusChange("passed") } label: {
                            Label("Pass", systemImage: "checkmark.circle.fill")
                        }
                        Button { onStatusChange("failed") } label: {
                            Label("Fail", systemImage: "xmark.circle.fill")
                        }
                        Button { onStatusChange("skipped") } label: {
                            Label("Skip", systemImage: "arrow.right.circle")
                        }
                        Button { onStatusChange("not_applicable") } label: {
                            Label("N/A", systemImage: "minus.circle")
                        }
                        Divider()
                        Button { showNotes.toggle() } label: {
                            Label("Add Note", systemImage: "note.text")
                        }
                        if let onTakePhoto {
                            Button { onTakePhoto() } label: {
                                Label("Take Photo", systemImage: "camera")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title2)
                            .foregroundStyle(Color.sfInkMuted)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("More options")
                }
            }

            if let notes = item.notes, !notes.isEmpty {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 28)
            }

            if showNotes {
                HStack {
                    TextField("Notes...", text: $notesText)
                        .textFieldStyle(SFTextFieldStyle())
                        .font(.caption)
                    Button("Save") {
                        onNotesChange(notesText)
                        showNotes = false
                    }
                    .font(.caption)
                }
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 2)
        .onAppear {
            notesText = item.notes ?? ""
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch item.status {
        case "passed":
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.sfSuccess)
        case "failed":
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.sfDanger)
        case "skipped":
            Image(systemName: "arrow.right.circle")
                .foregroundStyle(.sfWarning)
        case "not_applicable":
            Image(systemName: "minus.circle")
                .foregroundStyle(.sfInkMuted)
        default:
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Text Input Row

struct ChecklistTextRow: View {
    let item: CachedChecklistItem
    let isReadOnly: Bool
    let onUpdate: (String, String?) -> Void

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.label)
                .font(.subheadline)

            if isReadOnly {
                Text(item.responseValue ?? "No response")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                TextField("Enter response...", text: $text, axis: .vertical)
                    .textFieldStyle(SFTextFieldStyle())
                    .font(.caption)
                    .lineLimit(2...4)
                    .focused($isFocused)
                    .onChange(of: isFocused) { _, focused in
                        if !focused && text != (item.responseValue ?? "") {
                            let status = text.isEmpty ? "pending" : "passed"
                            onUpdate(status, text.isEmpty ? nil : text)
                        }
                    }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .onAppear {
            text = item.responseValue ?? ""
        }
    }
}

// MARK: - Photo for a checklist item

/// Opens the camera for the checklist item set in `item`, and hands back the photo with its item.
/// Only the iOS Simulator (no camera) picks from the photo library instead, so on a phone the
/// photo is always taken on site.
struct ChecklistPhotoCapture: ViewModifier {
    @Binding var item: CachedChecklistItem?
    let onImage: (UIImage, CachedChecklistItem) -> Void

    @State private var target: CachedChecklistItem?
    @State private var showPicker = false
    @State private var pick: PhotosPickerItem?

    func body(content: Content) -> some View {
        #if targetEnvironment(simulator)
        content
            .photosPicker(isPresented: $showPicker, selection: $pick, matching: .images)
            .onChange(of: item) {
                if let item { target = item; showPicker = true }
            }
            .onChange(of: showPicker) {
                if !showPicker { item = nil }
            }
            .onChange(of: pick) {
                guard let picked = pick, let target else { return }
                Task {
                    if let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        await MainActor.run { onImage(image, target) }
                    }
                    await MainActor.run { pick = nil }
                }
            }
        #else
        content.sheet(item: $item) { target in
            CameraView { onImage($0, target) }
        }
        #endif
    }
}

extension View {
    func checklistPhotoCapture(item: Binding<CachedChecklistItem?>, onImage: @escaping (UIImage, CachedChecklistItem) -> Void) -> some View {
        modifier(ChecklistPhotoCapture(item: item, onImage: onImage))
    }
}
