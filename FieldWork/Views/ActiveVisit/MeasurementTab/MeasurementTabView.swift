import SwiftUI
import SwiftData

struct MeasurementTabView: View {
    @Bindable var viewModel: ActiveVisitViewModel
    @Environment(\.modelContext) private var modelContext
    var onCameraForSurface: ((UUID) -> Void)?
    @State private var checkingCutout: CachedCutout?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if viewModel.booking.isLaserVisit { laserBanner }

                ForEach(viewModel.booking.surfacesInOrder, id: \.surfaceId) { surface in
                    let measurement = viewModel.booking.measurement(for: surface.surfaceId)
                    SurfaceMeasurementCard(
                        surface: surface,
                        measurement: measurement,
                        edgeProfiles: viewModel.edgeProfiles,
                        isReadOnly: viewModel.booking.visitStatus == "completed",
                        isLaser: viewModel.booking.isLaserVisit,
                        onSave: {
                            if let m = measurement {
                                viewModel.saveMeasurement(m, context: modelContext)
                            }
                        },
                        onSavePiece: { piece in
                            if let m = measurement { viewModel.savePiece(piece, measurement: m, context: modelContext) }
                        },
                        onAddPiece: {
                            if let m = measurement { viewModel.addPiece(to: m, context: modelContext) }
                        },
                        onRemovePiece: { piece in
                            if let m = measurement { viewModel.removePiece(piece, from: m, context: modelContext) }
                        },
                        onAddCutout: { data in
                            if let m = measurement {
                                viewModel.addCutout(data: data, measurement: m, context: modelContext)
                            }
                        },
                        onRemoveCutout: { cutout in
                            viewModel.removeCutout(cutout, context: modelContext)
                        },
                        onCheckCutout: { cutout in checkingCutout = cutout },
                        labelPhotos: { cutout in
                            viewModel.labelPhotos(for: cutout).map { need in
                                LabelPhoto(title: need.title,
                                           done: viewModel.hasEvidencePhoto(cutout, category: need.category)) { image in
                                    viewModel.saveEvidencePhoto(image, cutout: cutout, category: need.category, context: modelContext)
                                }
                            }
                        },
                        onSaveBacksplash: { bm in
                            viewModel.saveBacksplash(bm, context: modelContext)
                        },
                        onAddBacksplash: { data in
                            if let m = measurement {
                                viewModel.addBacksplash(data: data, measurement: m, context: modelContext)
                            }
                        },
                        onRemoveBacksplash: { bm in
                            viewModel.removeBacksplash(bm, context: modelContext)
                        },
                        onCamera: onCameraForSurface != nil ? {
                            onCameraForSurface?(surface.surfaceId)
                        } : nil
                    )
                }

                if viewModel.booking.visitStatus != "completed" {
                    Button { viewModel.showAddSurface = true } label: {
                        Label("Add surface", systemImage: "plus.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.sfInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .sfCard()
                    }
                }
            }
            .padding()
        }
        .onAppear { viewModel.loadEdgeProfiles() }
        .sheet(isPresented: $viewModel.showAddSurface) {
            AddSurfaceSheet(rooms: viewModel.availableRooms) { name, roomName in
                Task {
                    await viewModel.addFieldSurface(name: name, roomName: roomName, context: modelContext)
                }
            }
        }
        .sheet(item: $checkingCutout) { cutout in
            QuotedSinkCheckView(cutout: cutout, viewModel: viewModel,
                                isReadOnly: viewModel.booking.visitStatus == "completed")
        }
    }

    /// Laser visits: say plainly what's not needed here, and what still is.
    private var laserBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Measured by laser", systemImage: "scope")
                .font(.headline)
            Text("No sizes to type. Add the laser’s files in Stoneflow on the laser’s computer, under Laser Files. The sizes come from them.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Still needed: photos of each surface, and the brand and model of anything the customer is supplying (sink, faucet, cooktop, soap dispenser) with a photo of its label or box.")
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .sfCard()
    }
}

// MARK: - Helpers

private func formatInchesDisplay(_ value: Double) -> String {
    if value.truncatingRemainder(dividingBy: 1) == 0 {
        return "\(Int(value))\""
    }
    return String(format: "%.2f\"", value)
}

private func formatValue(_ value: Double) -> String {
    if value.truncatingRemainder(dividingBy: 1) == 0 {
        return "\(Int(value))"
    }
    return String(format: "%.2f", value)
}

private func filterNumeric(_ text: String) -> String {
    var result = ""
    var hasDecimal = false
    for char in text {
        if char.isNumber {
            result.append(char)
        } else if char == "." && !hasDecimal {
            hasDecimal = true
            result.append(char)
        }
    }
    return result
}

private func parseSeamLocations(_ json: String?) -> [String] {
    guard let json, let data = json.data(using: .utf8),
          let arr = try? JSONDecoder().decode([String].self, from: data) else { return [] }
    return arr
}

private func encodeSeamLocations(_ locations: [String]) -> String? {
    guard !locations.isEmpty else { return nil }
    guard let data = try? JSONEncoder().encode(locations) else { return nil }
    return String(data: data, encoding: .utf8)
}

// MARK: - Surface Measurement Card

struct SurfaceMeasurementCard: View {
    let surface: CachedSurface
    let measurement: CachedMeasurement?
    let edgeProfiles: [EdgeProfileOption]
    let isReadOnly: Bool
    /// Laser visit: no size, edge, seam or splash fields; fixtures, photos and notes stay.
    var isLaser: Bool = false
    let onSave: () -> Void
    /// An L, U, peninsula…: a piece was measured, added or taken off.
    var onSavePiece: (CachedVisitPiece) -> Void = { _ in }
    var onAddPiece: () -> Void = {}
    var onRemovePiece: (CachedVisitPiece) -> Void = { _ in }
    let onAddCutout: (CutoutFormData) -> Void
    let onRemoveCutout: (CachedCutout) -> Void
    var onCheckCutout: ((CachedCutout) -> Void)? = nil
    var labelPhotos: (CachedCutout) -> [LabelPhoto] = { _ in [] }
    let onSaveBacksplash: (CachedBacksplashMeasurement) -> Void
    let onAddBacksplash: (BacksplashFormData) -> Void
    let onRemoveBacksplash: (CachedBacksplashMeasurement) -> Void
    var onCamera: (() -> Void)?

    // Dimensions
    @State private var lengthText = ""
    @State private var widthText = ""

    // Overhang
    @State private var overhangText = ""

    // Seams
    @State private var seamLocations: [String] = []

    // Finished edges
    @State private var finishedEdges = ""

    // Notes
    @State private var notesText = ""

    // UI state
    @State private var isExpanded = false
    @State private var showEdgeSheet = false
    @State private var showSkipPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardHeader

            if isExpanded {
                VStack(alignment: .leading, spacing: 12) {
                    quotedDimensions
                    if !isLaser {
                        if let measurement, measurement.isByPieces {
                            PiecesSection(measurement: measurement, isReadOnly: isReadOnly,
                                          onSave: onSavePiece, onAdd: onAddPiece, onRemove: onRemovePiece)
                        } else {
                            actualDimensions
                        }

                        Divider()

                        edgeProfileSection
                    }

                    // Cutouts (on a laser visit: what the customer supplies, with its brand and model)
                    if let measurement {
                        Divider()
                        CutoutSection(
                            cutouts: measurement.cutouts,
                            isReadOnly: isReadOnly,
                            onAdd: onAddCutout,
                            onRemove: onRemoveCutout,
                            onCheck: onCheckCutout,
                            labelPhotos: labelPhotos
                        )
                    }

                    if !isLaser {
                        Divider()

                        overhangSection

                        Divider()

                        finishedEdgesSection

                        Divider()

                        // Backsplash per-piece measurements
                        if let measurement {
                            BacksplashSection(
                                backsplashMeasurements: measurement.backsplashMeasurements,
                                isReadOnly: isReadOnly,
                                onSave: onSaveBacksplash,
                                onAdd: onAddBacksplash,
                                onRemove: onRemoveBacksplash
                            )
                        }

                        Divider()

                        seamSection
                    }

                    Divider()

                    notesSection

                    // Rare, so it lives inside the card in words rather than as an icon on every header.
                    if !isReadOnly && !isLaser && measurement?.isMeasured == false && !isSkipped {
                        Button { showSkipPicker = true } label: {
                            Label {
                                Text("Can't measure this surface")
                            } icon: {
                                // Red marks it as the "stop" option; the words stay ink so they read.
                                Image(systemName: "nosign")
                                    .foregroundStyle(Color.sfDanger)
                            }
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                        }
                        .buttonStyle(SFSecondaryButtonStyle())
                        .padding(.top, 4)
                    }
                }
            }
        }
        .padding()
        .sfCard()
        .onAppear(perform: loadFields)
        // Belt and braces: whatever is in the fields is saved when the card closes or scrolls away.
        .onDisappear(perform: commitDimensions)
        .sheet(isPresented: $showEdgeSheet) {
            EdgeProfileListSheet(
                profiles: edgeProfiles,
                currentId: measurement?.edgeProfileId
            ) { profile in
                measurement?.edgeProfileId = profile.id
                measurement?.edgeChanged = (profile.id != measurement?.quotedEdgeProfileId)
                onSave()
            }
        }
        .confirmationDialog("Can't measure this surface", isPresented: $showSkipPicker, titleVisibility: .visible) {
            ForEach(Self.skipReasons, id: \.0) { value, label in
                Button(label) {
                    measurement?.status = "skipped"
                    measurement?.skipReason = value
                    withAnimation { isExpanded = false }
                    onSave()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Why can't this surface be measured?")
        }
    }

    // MARK: - Header

    private var isSkipped: Bool {
        measurement?.status == "skipped"
    }

    private var cardHeader: some View {
        HStack {
            Button { withAnimation { isExpanded.toggle() } } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(surface.displayName)
                                .font(.subheadline.bold())
                            if measurement?.isFieldAdded == true {
                                StatusBadge(text: "Field Added", color: .sfInfo)
                            }
                        }

                        if let material = surface.materialName {
                            Text(material)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        // Skipped reason
                        if isSkipped, let reason = measurement?.skipReason {
                            HStack(spacing: 4) {
                                Image(systemName: "nosign")
                                    .font(.caption2)
                                    .foregroundStyle(.sfDanger)
                                Text(skipReasonLabel(for: reason))
                                    .font(.caption)
                                    .foregroundStyle(.sfDanger)
                            }
                        }

                        // Collapsed summary
                        if !isExpanded && !isSkipped {
                            collapsedSummary
                        }
                    }

                    if isSkipped {
                        Label("Skipped", systemImage: "nosign")
                            .font(.caption)
                            .foregroundStyle(.sfDanger)
                    } else if measurement?.isMeasured == true {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.sfSuccess)
                            .font(.caption)
                    }

                    if measurement?.hasDimensionChange == true {
                        StatusBadge(text: "Changed", color: .sfWarning)
                    }

                    Spacer()
                }
                // The whole row opens and closes the card, not just the words.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isReadOnly {
                if isSkipped {
                    // Undo skip
                    Button {
                        measurement?.status = "pending"
                        measurement?.skipReason = nil
                        onSave()
                    } label: {
                        Text("Undo")
                            .font(.caption.bold())
                            .foregroundStyle(.sfInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.sfSurface300)
                            .clipShape(Capsule())
                    }
                }

                if let onCamera {
                    Button { onCamera() } label: {
                        Image(systemName: "camera.fill")
                            .font(.title3)
                            .foregroundStyle(.sfInk)
                            .frame(width: 44, height: 44)
                            .background(.sfSurface300)
                            .clipShape(Circle())
                    }
                }
            }

            Button { withAnimation { isExpanded.toggle() } } label: {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.headline)
                    .foregroundStyle(Color.sfInk)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Close" : "Open")
        }
    }

    @ViewBuilder
    private var collapsedSummary: some View {
        HStack(spacing: 8) {
            if let measurement, measurement.isByPieces {
                Text("\(PiecesSection.shapeName(measurement.shape)) · \(measurement.measuredSqft.map { String(format: "%.1f sqft", $0) } ?? "\(measurement.pieces.filter(\.isMeasured).count) of \(measurement.pieces.count) pieces")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let l = measurement?.actualLengthIn, let w = measurement?.actualWidthIn {
                Text("\(formatInchesDisplay(l)) \u{00D7} \(formatInchesDisplay(w))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let edgeName = currentEdgeName {
                Text(edgeName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !seamLocations.isEmpty {
                Text("\(seamLocations.count) seam\(seamLocations.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Quoted Dimensions

    @ViewBuilder
    private var quotedDimensions: some View {
        if let measurement, measurement.isByPieces {
            HStack {
                Text("Quoted:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(PiecesSection.shapeName(measurement.shape))
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                if let sqft = measurement.quotedSqft ?? surface.estimatedSqft {
                    Text("(\(String(format: "%.1f", sqft)) sqft)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else if let qL = measurement?.quotedLengthIn, let qW = measurement?.quotedWidthIn {
            HStack {
                Text("Quoted:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(formatInchesDisplay(qL)) \u{00D7} \(formatInchesDisplay(qW))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                if let sqft = measurement?.quotedSqft {
                    Text("(\(String(format: "%.1f", sqft)) sqft)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else if let estL = surface.estimatedLengthInches, let estW = surface.estimatedWidthInches {
            HStack {
                Text("Estimated:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(formatInchesDisplay(estL)) \u{00D7} \(formatInchesDisplay(estW))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                if let sqft = surface.estimatedSqft {
                    Text("(\(String(format: "%.1f", sqft)) sqft)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Actual Dimensions

    private var actualDimensions: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Length (in)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    TextField("0", text: $lengthText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(SFTextFieldStyle())
                        .frame(maxWidth: 80)
                        .disabled(isReadOnly)
                        .onChange(of: lengthText) { _, new in
                            dimensionTextChanged(new, into: $lengthText)
                        }
                    Text("\"")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Width (in)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    TextField("0", text: $widthText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(SFTextFieldStyle())
                        .frame(maxWidth: 80)
                        .disabled(isReadOnly)
                        .onChange(of: widthText) { _, new in
                            dimensionTextChanged(new, into: $widthText)
                        }
                    Text("\"")
                        .foregroundStyle(.secondary)
                }
            }
            // A keystroke's save can still be dropped (typed 22, saved 2): closing the card saves
            // exactly what's on screen
            .onDisappear { if !isReadOnly { commitDimensions() } }

            Spacer()

            if let sqft = calculatedSqft {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Sqft")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(String(format: "%.1f", sqft))
                        .sfDisplay(19, relativeTo: .title3)
                        .foregroundStyle(.primary)
                }
            }
        }
    }

    // MARK: - Edge Profile

    private var edgeProfileSection: some View {
        EdgeProfilePicker(
            currentName: currentEdgeName,
            quotedName: measurement?.edgeChanged == true ? surface.edgeProfileName : nil,
            isChanged: measurement?.edgeChanged == true,
            isReadOnly: isReadOnly
        ) {
            showEdgeSheet = true
        }
    }

    // MARK: - Overhang

    private var overhangSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Overhang Depth")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                TextField("0", text: $overhangText)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(SFTextFieldStyle())
                    .frame(maxWidth: 80)
                    .disabled(isReadOnly)
                    .onChange(of: overhangText) {
                        overhangText = filterNumeric(overhangText)
                        let newValue = Double(overhangText)
                        guard newValue != measurement?.overhangDepthIn else { return }
                        measurement?.overhangDepthIn = newValue
                        onSave()
                    }
                Text("in")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Finished Edges

    private var finishedEdgesSection: some View {
        FinishedEdgesView(
            finishedEdges: $finishedEdges,
            isReadOnly: isReadOnly
        )
        .onChange(of: finishedEdges) {
            guard finishedEdges != measurement?.finishedEdges else { return }
            measurement?.finishedEdges = finishedEdges
            onSave()
        }
    }

    // MARK: - Seams

    private var seamSection: some View {
        SeamLocationEditor(
            seamLocations: $seamLocations,
            isReadOnly: isReadOnly
        )
        .onChange(of: seamLocations) {
            let encoded = encodeSeamLocations(seamLocations)
            guard encoded != measurement?.seamLocationsJson else { return }
            measurement?.seamLocationsJson = encoded
            onSave()
        }
    }

    // MARK: - Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Template Notes")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Notes...", text: $notesText, axis: .vertical)
                .textFieldStyle(SFTextFieldStyle())
                .lineLimit(2...4)
                .disabled(isReadOnly)
                .onChange(of: notesText) {
                    let newNotes = notesText.isEmpty ? nil : notesText
                    guard newNotes != measurement?.templateNotes else { return }
                    measurement?.templateNotes = newNotes
                    onSave()
                }
        }
    }

    // MARK: - Computed

    private var calculatedSqft: Double? {
        guard let l = Double(lengthText), let w = Double(widthText), l > 0, w > 0 else { return nil }
        return (l * w) / 144.0
    }

    private var currentEdgeName: String? {
        if let id = measurement?.edgeProfileId {
            return edgeProfiles.first { $0.id == id }?.name ?? surface.edgeProfileName
        }
        return surface.edgeProfileName
    }

    // MARK: - Actions

    private func loadFields() {
        lengthText = (measurement?.actualLengthIn ?? surface.actualLengthInches).map { formatValue($0) } ?? ""
        widthText = (measurement?.actualWidthIn ?? surface.actualWidthInches).map { formatValue($0) } ?? ""
        overhangText = measurement?.overhangDepthIn.map { formatValue($0) } ?? ""
        seamLocations = parseSeamLocations(measurement?.seamLocationsJson)
        finishedEdges = measurement?.finishedEdges ?? ""
        notesText = measurement?.templateNotes ?? surface.templateNotes ?? ""
    }

    /// Saves as the tech types. Rewriting the text inside its own onChange on every keystroke
    /// could drop the next keystroke's save (typed "67", saved 6), so only rewrite when the filter
    /// actually removed something; that rewrite comes back here and saves the clean value.
    private func dimensionTextChanged(_ text: String, into binding: Binding<String>) {
        let clean = filterNumeric(text)
        if clean != text {
            binding.wrappedValue = clean
            return
        }
        commitDimensions()
    }

    private func commitDimensions() {
        let newLength = Double(lengthText)
        let newWidth = Double(widthText)
        guard newLength != measurement?.actualLengthIn || newWidth != measurement?.actualWidthIn else { return }
        measurement?.actualLengthIn = newLength
        measurement?.actualWidthIn = newWidth
        onSave()
    }

    private static let skipReasons: [(String, String)] = [
        ("denied_access", "Denied access"),
        ("cabinet_not_installed", "Cabinet not installed"),
        ("cabinets_not_level", "Cabinets not level"),
        ("equipment_issue", "Equipment issue"),
        ("other", "Other"),
    ]

    private func skipReasonLabel(for value: String) -> String {
        Self.skipReasons.first { $0.0 == value }?.1 ?? value
    }
}


// MARK: - Pieces (an L, U, peninsula, angled L or bow front)

/// A shaped surface measured piece by piece: each quoted piece (Leg A, Leg B…) gets its length and
/// depth, the sq ft adds up the way the quote counted it, and the tech can add a piece when the room
/// differs from the quote.
struct PiecesSection: View {
    let measurement: CachedMeasurement
    let isReadOnly: Bool
    let onSave: (CachedVisitPiece) -> Void
    let onAdd: () -> Void
    let onRemove: (CachedVisitPiece) -> Void

    static func shapeName(_ shape: String?) -> String {
        switch shape {
        case "l": return "L-shape"
        case "angled": return "Angled L"
        case "u": return "U-shape"
        case "g": return "G-shape"
        case "peninsula": return "Peninsula"
        case "bow": return "Bow Front"
        default: return "Shaped"
        }
    }

    /// Same words as the quote form (SURFACE_SHAPES in the web app).
    private var hint: String? {
        switch measurement.shape {
        case "l": return "Length runs along the wall, all the way into the corner. Depth is front to back."
        case "angled": return "Measure along the wall: each leg from its end to where the angle starts, the angle along its own wall. Depth is front to back."
        case "u": return "Length runs along the wall: each leg into its corner, the back wall to wall. Depth is front to back."
        case "g": return "A U with a peninsula off the right leg. Each leg runs into its corner, the right leg all the way to the far side of the peninsula; the back wall to wall. Peninsula: length from the right wall out to its end, through the right leg. Depth is front to back."
        case "peninsula": return "Run: length along the wall. Peninsula: length from the wall out to its end, through the run. Depth is the other way."
        case "bow": return "Length runs along the straight back. Depth is the deepest point, at the middle of the bow; End depth is at each end."
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(measurement.orderedPieces, id: \.visitPieceId) { piece in
                PieceRow(piece: piece, isBow: measurement.shape == "bow", isReadOnly: isReadOnly,
                         onSave: { onSave(piece) }, onRemove: { onRemove(piece) })
            }
            HStack {
                if !isReadOnly && measurement.shape != "bow" {
                    Button { onAdd() } label: {
                        Label("Add a piece", systemImage: "plus")
                            .font(.subheadline)
                            .frame(minHeight: 44)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Sqft")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(measurement.measuredSqft.map { String(format: "%.1f", $0) } ?? "—")
                        .sfDisplay(19, relativeTo: .title3)
                }
            }
        }
    }
}

private struct PieceRow: View {
    let piece: CachedVisitPiece
    let isBow: Bool
    let isReadOnly: Bool
    let onSave: () -> Void
    let onRemove: () -> Void

    @State private var lengthText = ""
    @State private var widthText = ""
    @State private var endDepthText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(piece.label ?? "Piece")
                    .font(.subheadline.bold())
                if piece.isFieldAdded {
                    StatusBadge(text: "Added on site", color: .sfInfo)
                } else if piece.isChanged {
                    StatusBadge(text: "Changed", color: .sfWarning)
                }
                Spacer()
                if piece.isFieldAdded && !isReadOnly {
                    Button(role: .destructive) { onRemove() } label: {
                        Image(systemName: "trash")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Remove this piece")
                }
            }
            if let qL = piece.quotedLengthIn, let qW = piece.quotedWidthIn {
                Text("Quoted \(formatInchesDisplay(qL)) \u{00D7} \(formatInchesDisplay(qW))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                field("Length", text: $lengthText)
                field(isBow ? "Depth (middle)" : "Depth", text: $widthText)
                if isBow { field("End depth", text: $endDepthText) }
                Spacer()
            }
        }
        .padding(10)
        .background(Color.sfSurface300.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onAppear {
            lengthText = piece.actualLengthIn.map { formatValue($0) } ?? ""
            widthText = piece.actualWidthIn.map { formatValue($0) } ?? ""
            endDepthText = piece.actualEndDepthIn.map { formatValue($0) } ?? ""
        }
        // A keystroke's save can still be dropped; closing the card saves what's on screen
        .onDisappear { if !isReadOnly { commit() } }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title) (in)")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .textFieldStyle(SFTextFieldStyle())
                .frame(maxWidth: 90)
                .disabled(isReadOnly)
                .onChange(of: text.wrappedValue) { _, new in
                    // Same as the length × width fields: only rewrite when the filter removed something
                    let clean = filterNumeric(new)
                    if clean != new { text.wrappedValue = clean; return }
                    commit()
                }
        }
    }

    private func commit() {
        let l = Double(lengthText).flatMap { $0 > 0 ? $0 : nil }
        let w = Double(widthText).flatMap { $0 > 0 ? $0 : nil }
        let e = Double(endDepthText).flatMap { $0 > 0 ? $0 : nil }
        guard l != piece.actualLengthIn || w != piece.actualWidthIn || e != piece.actualEndDepthIn else { return }
        piece.actualLengthIn = l
        piece.actualWidthIn = w
        piece.actualEndDepthIn = e
        onSave()
    }
}
