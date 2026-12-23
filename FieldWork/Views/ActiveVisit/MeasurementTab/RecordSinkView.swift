import SwiftUI
import SwiftData

/// The sink & faucet sheet got here with no sink picked, so the tech records it on site: who supplies
/// it, which sink, and the faucet if known. "Not picked yet" is an honest answer: the visit can finish
/// and the job just can't go to fabrication. Same evidence as checking a quoted sink. It goes to the
/// job's sheet, or to a change order if it adds something we sell. A listed sink keeps the list's size
/// and a measurement that differs is flagged for the office; a sink with no box and no known model is
/// measured, and that measurement is its size (Matt, Nov 6).
struct RecordSinkView: View {
    let cutout: CachedCutout
    let quoted: QuotedSinkSheet
    @Bindable var viewModel: ActiveVisitViewModel
    let isReadOnly: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var check: SinkCheck
    @State private var widthText: String
    @State private var depthText: String
    @State private var spacingText: String
    @State private var note: String
    @State private var fixtures = ShopFixtures.cached
    @State private var loading = true
    @State private var placing = "faucet"
    @State private var modelKnown: Bool?

    init(cutout: CachedCutout, quoted: QuotedSinkSheet, viewModel: ActiveVisitViewModel, isReadOnly: Bool) {
        self.cutout = cutout
        self.quoted = quoted
        self.viewModel = viewModel
        self.isReadOnly = isReadOnly
        var start = cutout.sinkCheck
        if cutout.checkedAt == nil {
            // Whatever the office already knew. "builder" isn't a choice any more.
            start.sinkSuppliedBy = ["shop", "customer"].contains(quoted.sinkSuppliedBy) ? quoted.sinkSuppliedBy : nil
            start.faucetProductId = quoted.faucetProductId
            start.faucetSuppliedBy = ["shop", "customer"].contains(quoted.faucetSuppliedBy) ? quoted.faucetSuppliedBy : nil
            start.faucetSpacing = quoted.faucetHoleSpacing
        }
        _check = State(initialValue: start)
        let inches: (Double?) -> String = { $0.map { Inches.format($0).replacingOccurrences(of: "\"", with: "") } ?? "" }
        _widthText = State(initialValue: inches(start.measuredWidth))
        _depthText = State(initialValue: inches(start.measuredDepth))
        _spacingText = State(initialValue: inches(start.faucetSpacing))
        _note = State(initialValue: cutout.locationNote ?? "")
        _modelKnown = State(initialValue: cutout.checkedAt == nil || start.sinkPicked != true ? nil
                            : start.make?.nonEmpty != nil || start.model?.nonEmpty != nil)
    }

    private var sink: ShopFixtures.Sink? { fixtures?.sinks.first { $0.id == check.sinkProductId } }
    private var faucet: ShopFixtures.Faucet? { fixtures?.faucets.first { $0.id == check.faucetProductId } }
    private var ours: Bool { check.sinkSuppliedBy == "shop" }
    private var typedFaucet: Bool { check.faucetMake?.nonEmpty != nil || check.faucetModel?.nonEmpty != nil }
    private var hasFaucet: Bool { check.faucetProductId != nil || typedFaucet }
    private var faucetHoles: Int { faucet?.holeCount ?? check.faucetHoles ?? 0 }
    /// A size has to come from the tape unless the list has it.
    private var needsMeasuring: Bool { sink.map { $0.isGeneric || $0.cutoutWidth == nil || $0.cutoutDepth == nil } ?? false }
    private var noKnownModel: Bool { sink?.isGeneric == true && modelKnown == false }
    /// A tech's measurement outside the shop's tolerance of the list's size.
    private var offTheList: Bool {
        guard let sink, let lw = sink.cutoutWidth, let ld = sink.cutoutDepth, !sink.isGeneric,
              let w = check.measuredWidth, let d = check.measuredDepth else { return false }
        return abs(w - lw) > quoted.tolerance || abs(d - ld) > quoted.tolerance
    }
    private var addsPrice: Bool {
        (ours && sink?.offered == true) || (check.faucetSuppliedBy == "shop" && faucet?.offered == true)
    }

    var body: some View {
        let hasSinkPhoto = viewModel.hasEvidencePhoto(cutout, category: "sink_label")
        let hasFaucetPhoto = viewModel.hasEvidencePhoto(cutout, category: "faucet")
        let missing = missingAnswers(hasSinkPhoto: hasSinkPhoto, hasFaucetPhoto: hasFaucetPhoto)

        Form {
            Section("Sink & faucet sheet") {
                Text("No sink was picked for this sheet. Record it here and it goes to the job's sheet.")
                    .font(.subheadline)
                if let n = quoted.note?.nonEmpty { Text(n).font(.caption).foregroundStyle(.secondary) }
                YesNo(title: "Has the customer picked a sink?", yes: "Yes", no: "Not yet",
                      value: $check.sinkPicked, disabled: isReadOnly)
                if check.sinkPicked == false {
                    Text("You can finish the visit. The job can't go to fabrication until the office has the sink.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if check.sinkPicked == true {
                sinkSection(hasPhoto: hasSinkPhoto)
                faucetSection(hasPhoto: hasFaucetPhoto)
                if sink != nil && faucetHoles > 0 { holesSection }
            }

            Section("Note for the office") {
                TextField("e.g. customer is choosing between two sinks", text: $note, axis: .vertical)
                    .disabled(isReadOnly)
            }

            if addsPrice && check.sinkPicked == true {
                Section {
                    Label("We sell this, so the office sends the customer a change order. The sheet updates when they approve it.",
                          systemImage: "dollarsign.circle").font(.subheadline)
                }
            }

            if !isReadOnly && !missing.isEmpty {
                Section("Still needed") {
                    ForEach(missing, id: \.self) { Label($0, systemImage: "circle").font(.subheadline) }
                }
            }
        }
        .navigationTitle("Record the sink")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            fixtures = await viewModel.loadShopFixtures()
            loading = false
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(isReadOnly ? "Close" : "Cancel") { dismiss() }
            }
            if !isReadOnly {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        viewModel.saveSinkCheck(cutout, check: answers(), note: note.nonEmpty, context: modelContext)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!missing.isEmpty)
                    .accessibilityIdentifier("saveRecordedSink")
                }
            }
        }
    }

    // MARK: - The sink

    private func sinkSection(hasPhoto: Bool) -> some View {
        Section("Sink") {
            YesNo(title: "Who supplies the sink?", yes: "Us", no: "Customer",
                  value: supplier(\.sinkSuppliedBy), disabled: isReadOnly)
            if check.sinkSuppliedBy != nil {
                if let fixtures {
                    Picker("Sink", selection: $check.sinkProductId) {
                        Text("Choose").tag(UUID?.none)
                        ForEach(fixtures.sinks(suppliedBy: check.sinkSuppliedBy)) { Text($0.title).tag(Optional($0.id)) }
                    }
                    .disabled(isReadOnly)
                    .accessibilityIdentifier("sinkPicker")
                    .onChange(of: check.sinkProductId) { old, _ in
                        // A listed sink's make and model aren't this one's.
                        if fixtures.sinks.contains(where: { $0.id == old && !$0.isGeneric }) {
                            check.make = nil
                            check.model = nil
                            modelKnown = nil
                        }
                        dropHolesOffTheSink()
                    }
                } else {
                    Text(loading ? "Loading the shop's sinks…" : "The shop's sinks need signal the first time. Save \"Not yet\" with a note, or try again when you have signal.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if sink?.isGeneric == true {
                YesNo(title: "Do you know the make and model?", yes: "Yes", no: "No box, unknown",
                      value: $modelKnown, disabled: isReadOnly)
                if modelKnown == true {
                    TextField("Make", text: binding(\.make)).autocorrectionDisabled().disabled(isReadOnly).accessibilityIdentifier("sinkMake")
                    TextField("Model", text: binding(\.model)).autocorrectionDisabled().disabled(isReadOnly).accessibilityIdentifier("sinkModel")
                }
                Picker("Mount", selection: $check.mount) {
                    Text("Not set").tag(String?.none)
                    ForEach(SinkCheck.mounts, id: \.0) { Text($0.1).tag(Optional($0.0)) }
                }
                .disabled(isReadOnly)
            }
            if let sink {
                CabinetField(value: $check.cabinetWidth, minBaseCabinet: sink.minBaseCabinet, fromSheet: false,
                             warning: SinkCheck.cabinetWarning(cabinet: check.cabinetWidth, mount: sink.isGeneric ? check.mount : sink.mount,
                                                               outsideWidth: sink.outsideWidth, minBaseCabinet: sink.minBaseCabinet),
                             disabled: isReadOnly)
            }
            if sink != nil && !ours {
                YesNo(title: "Is the sink here?", yes: "Yes, it's here", no: "Not here",
                      value: $check.sinkOnSite, disabled: isReadOnly)
                if check.sinkOnSite == true {
                    EvidencePhotoButton(title: noKnownModel ? "Photo of the sink" : "Photo of the box label or model number", done: hasPhoto, disabled: isReadOnly) { image in
                        viewModel.saveEvidencePhoto(image, cutout: cutout, category: "sink_label", context: modelContext)
                    }
                }
                if check.sinkOnSite == false {
                    Text("Marked **bring to shop**. If you have its spec sheet, type the cutout from it.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if sink != nil && (check.sinkOnSite == true || needsMeasuring) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(check.sinkOnSite == true ? "Measure the sink's cutout" : "The sink's cutout").font(.subheadline)
                    HStack {
                        TextField("Side to side", text: $widthText)
                            .keyboardType(.numbersAndPunctuation)
                            .accessibilityIdentifier("cutoutWidth")
                        Text("×")
                        TextField("Front to back", text: $depthText)
                            .keyboardType(.numbersAndPunctuation)
                            .accessibilityIdentifier("cutoutDepth")
                    }
                    .textFieldStyle(SFTextFieldStyle())
                    .disabled(isReadOnly)
                    .onChange(of: widthText) { check.measuredWidth = Inches.parse(widthText) }
                    .onChange(of: depthText) { check.measuredDepth = Inches.parse(depthText) }
                    if (check.measuredWidth == nil && !widthText.isEmpty) || (check.measuredDepth == nil && !depthText.isEmpty) {
                        Text("Type inches like 29 1/2 or 29.5").font(.caption).foregroundStyle(.secondary)
                    }
                    if let sink, offTheList {
                        Label("Different from the list (\(Inches.size(sink.cutoutWidth, sink.cutoutDepth))). The sheet keeps the list's size and the office checks this sink.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.sfDanger)
                    }
                }
            }
        }
    }

    // MARK: - The faucet

    private func faucetSection(hasPhoto: Bool) -> some View {
        Section("Faucet, if known") {
            YesNo(title: "Who supplies the faucet?", yes: "Us", no: "Customer",
                  value: supplier(\.faucetSuppliedBy), disabled: isReadOnly)
            if let fixtures, check.faucetSuppliedBy != nil {
                Picker("Faucet", selection: $check.faucetProductId) {
                    Text(check.faucetSuppliedBy == "shop" ? "Choose" : "Not in the list").tag(UUID?.none)
                    ForEach(fixtures.faucets(suppliedBy: check.faucetSuppliedBy)) { Text($0.title).tag(Optional($0.id)) }
                }
                .disabled(isReadOnly)
                .onChange(of: check.faucetProductId) { dropHolesOffTheSink() }
            }
            if check.faucetSuppliedBy == "customer" && check.faucetProductId == nil {
                TextField("Make", text: binding(\.faucetMake)).autocorrectionDisabled().disabled(isReadOnly)
                TextField("Model", text: binding(\.faucetModel)).autocorrectionDisabled().disabled(isReadOnly)
                if typedFaucet {
                    Stepper(check.faucetHoles.map { "Faucet holes: \($0)" } ?? "Faucet holes: not set", value: Binding(
                        get: { check.faucetHoles ?? 0 },
                        set: { check.faucetHoles = $0; dropHolesOffTheSink() }), in: 0...6)
                    .disabled(isReadOnly)
                    if (check.faucetHoles ?? 0) > 1 {
                        TextField("Distance between the outer holes", text: $spacingText)
                            .keyboardType(.numbersAndPunctuation)
                            .disabled(isReadOnly)
                            .onChange(of: spacingText) { check.faucetSpacing = Inches.parse(spacingText) }
                    }
                }
            }
            if hasFaucet {
                EvidencePhotoButton(title: "Photo of the faucet (or its spec sheet)", done: hasPhoto, disabled: isReadOnly) { image in
                    viewModel.saveEvidencePhoto(image, cutout: cutout, category: "faucet", context: modelContext)
                }
            }
        }
    }

    // MARK: - Where the holes go

    private var holesSection: some View {
        var layout = quoted
        layout.sinkHolePositions = sink?.positions
        layout.sinkCutoutWidth = check.measuredWidth ?? sink?.cutoutWidth
        layout.sinkCutoutDepth = check.measuredDepth ?? sink?.cutoutDepth
        layout.holes = nil
        let uses = layout.holeUses(faucetHoles: faucetHoles)
        return Section("Where the holes go") {
            if uses.count > 1 && !isReadOnly {
                Picker("Placing", selection: $placing) {
                    ForEach(uses, id: \.use) { Text($0.label).tag($0.use) }
                }
                .pickerStyle(.segmented)
            }
            HoleLayout(quoted: layout, holes: $check.holes, uses: uses,
                       placing: uses.contains { $0.use == placing } ? placing : uses.first?.use, disabled: isReadOnly)
                .frame(height: 150)
            Text(check.holes.isEmpty ? "None placed: they'll go centred behind the sink." : layout.holesInWords(check.holes)).font(.caption)
        }
    }

    /// A sink with other positions, or a faucet with fewer holes, can't keep the old holes.
    private func dropHolesOffTheSink() {
        if let positions = sink?.positions { check.holes.removeAll { !positions.contains($0.x) } }
        let faucet = check.holes.filter { $0.use == "faucet" }.sorted { $0.x < $1.x }
        if faucet.count > faucetHoles {
            let drop = Set(faucet.suffix(faucet.count - faucetHoles).map(\.x))
            check.holes.removeAll { $0.use == "faucet" && drop.contains($0.x) }
        }
    }

    // MARK: - Saving

    private func missingAnswers(hasSinkPhoto: Bool, hasFaucetPhoto: Bool) -> [String] {
        guard let picked = check.sinkPicked else { return ["Say whether the customer has picked a sink"] }
        guard picked else { return [] }
        var out: [String] = []
        if check.sinkSuppliedBy == nil { out.append("Who supplies the sink") }
        if sink == nil { out.append("Which sink") }
        if sink?.isGeneric == true {
            if modelKnown == nil { out.append("Say whether you know the make and model") }
            if modelKnown == true && check.make?.nonEmpty == nil && check.model?.nonEmpty == nil { out.append("The sink's make and model") }
        }
        if sink != nil && !ours {
            if check.sinkOnSite == nil { out.append("Say whether the sink is on site") }
            if check.sinkOnSite == true {
                if !hasSinkPhoto { out.append(noKnownModel ? "Photo of the sink" : "Photo of the sink's box label or model number") }
                if check.measuredWidth == nil || check.measuredDepth == nil { out.append("Measure the sink's cutout") }
            }
            // With no model there's no spec to look up later, so the measurement is the only size.
            if noKnownModel && check.sinkOnSite == false { out.append("Measure the sink: with no known model, it has to be here") }
        }
        if hasFaucet {
            if !hasFaucetPhoto { out.append("Photo of the faucet or its spec sheet") }
            if check.faucetProductId == nil {
                if check.faucetHoles == nil { out.append("How many faucet holes") }
                if (check.faucetHoles ?? 0) > 1 && check.faucetSpacing == nil { out.append("Distance between the faucet holes") }
            }
        }
        return out
    }

    /// What's saved: only what the answers on screen still say.
    private func answers() -> SinkCheck {
        guard check.sinkPicked == true else {
            return SinkCheck(holes: [], sinkOnSite: false, sinkPicked: false)
        }
        var a = check
        if let sink, !sink.isGeneric {
            a.make = sink.make.nonEmpty
            a.model = sink.model.nonEmpty ?? sink.name
        }
        if noKnownModel {
            a.make = nil
            a.model = nil
        }
        if ours { a.sinkOnSite = false }
        if let faucet {
            a.faucetMake = faucet.make.nonEmpty
            a.faucetModel = faucet.model.nonEmpty ?? faucet.name
            a.faucetHoles = faucet.holeCount
            a.faucetSpacing = faucet.holeSpacing
        }
        if !hasFaucet {
            a.faucetSuppliedBy = nil
            a.faucetHoles = nil
            a.faucetSpacing = nil
        }
        return a
    }

    private func supplier(_ key: WritableKeyPath<SinkCheck, String?>) -> Binding<Bool?> {
        Binding(get: { check[keyPath: key].map { $0 == "shop" } },
                set: { check[keyPath: key] = $0.map { $0 ? "shop" : "customer" } })
    }

    private func binding(_ key: WritableKeyPath<SinkCheck, String?>) -> Binding<String> {
        Binding(get: { check[keyPath: key] ?? "" }, set: { check[keyPath: key] = $0.nonEmpty })
    }
}
