import Foundation

// The sink & faucet sheet (Fletch Plan 2c) as FieldWork sees it on a template visit: one per sink
// cutout, made in the office and signed by the customer. The tech confirms it against the real
// sink and faucet on site, or records what's different. Same rules as the database's
// visit_cutout_differences (the office's copy of "what changed" is worked out there).

/// A hole to drill: at one of the sink's positions (inches from the cutout's center line,
/// minus = left), for the faucet or an extra ("extra:<id>").
struct SheetHole: Codable, Hashable {
    var x: Double
    var use: String
}

struct SheetExtra: Codable, Hashable {
    let id: String
    let type: String?
    let makeModel: String?
    let holeSize: Double?
    let suppliedBy: String?

    enum CodingKeys: String, CodingKey {
        case id, type
        case makeModel = "make_model"
        case holeSize = "hole_size"
        case suppliedBy = "supplied_by"
    }

    var label: String {
        switch type {
        case "soap_dispenser": return "Soap dispenser"
        case "reverse_osmosis": return "Reverse osmosis"
        case "air_gap": return "Air gap"
        default: return "Extra"
        }
    }
}

/// The sheet as it was when the visit started (visit_cutout.quoted).
struct QuotedSinkSheet: Codable {
    let version: Int?
    let sinkProductId: UUID?
    let faucetProductId: UUID?
    let sinkName: String?
    let sinkMake: String?
    let sinkModel: String?
    let sinkMount: String?
    let sinkShape: String?
    let sinkSuppliedBy: String?
    var sinkCutoutWidth: Double?
    var sinkCutoutDepth: Double?
    var sinkHolePositions: [Double]?
    let sinkMaxHoles: Int?
    let faucetName: String?
    let faucetMake: String?
    let faucetModel: String?
    let faucetSuppliedBy: String?
    let faucetHoleCount: Int?
    let faucetHoleSpacing: Double?
    let faucetHoleSize: Double?
    let extras: [SheetExtra]?
    var holes: [SheetHole]?
    let note: String?
    let cutoutTolerance: Double?
    /// The sink base cabinet's width, when the office knew it.
    let cabinetWidth: Double?
    /// The sheet's sink, from the shop's product list (for the cabinet check).
    let sinkMinBaseCabinet: Double?
    let sinkOutsideWidth: Double?
    /// Where the stone's edge sits against an undermount or farmhouse bowl: negative / flush /
    /// positive (null: the sink takes none). The sheet's cutout is the sink's flush line.
    let reveal: String?
    /// Reveal per side, inches (ignored when flush).
    let revealInches: Double?

    enum CodingKeys: String, CodingKey {
        case version, extras, holes, note, reveal
        case revealInches = "reveal_inches"
        case cabinetWidth = "cabinet_width"
        case sinkMinBaseCabinet = "sink_min_base_cabinet"
        case sinkOutsideWidth = "sink_outside_width"
        case sinkProductId = "sink_product_id"
        case faucetProductId = "faucet_product_id"
        case sinkName = "sink_name"
        case sinkMake = "sink_make"
        case sinkModel = "sink_model"
        case sinkMount = "sink_mount"
        case sinkShape = "sink_shape"
        case sinkSuppliedBy = "sink_supplied_by"
        case sinkCutoutWidth = "sink_cutout_width"
        case sinkCutoutDepth = "sink_cutout_depth"
        case sinkHolePositions = "sink_hole_positions"
        case sinkMaxHoles = "sink_max_holes"
        case faucetName = "faucet_name"
        case faucetMake = "faucet_make"
        case faucetModel = "faucet_model"
        case faucetSuppliedBy = "faucet_supplied_by"
        case faucetHoleCount = "faucet_hole_count"
        case faucetHoleSpacing = "faucet_hole_spacing"
        case faucetHoleSize = "faucet_hole_size"
        case cutoutTolerance = "cutout_tolerance"
    }

    /// No sink was picked when the visit started: the tech records it instead of checking it.
    var needsSink: Bool { sinkProductId == nil }

    var sinkTitle: String { [sinkMake, sinkModel].compactMap { $0 }.joined(separator: " ").nonEmpty ?? sinkName ?? "Sink" }
    var faucetTitle: String? { [faucetMake, faucetModel].compactMap { $0 }.joined(separator: " ").nonEmpty ?? faucetName }
    var hasFaucet: Bool { faucetTitle != nil || (faucetHoleCount ?? 0) > 0 }
    var tolerance: Double { cutoutTolerance ?? 0.125 }
    var positions: [Double] { (sinkHolePositions ?? []).sorted() }

    /// The reveal the customer signed: "Positive, 1/8" each side" / "Flush (zero reveal)"; nil when the sink takes none.
    var revealText: String? {
        guard let reveal else { return nil }
        guard reveal != "flush", let per = revealInches, per > 0 else { return "Flush (zero reveal)" }
        return "\(reveal == "positive" ? "Positive" : "Negative"), \(Inches.format(per)) each side"
    }

    /// The hole cut in the stone: the sink's flush cutout made bigger (positive) or smaller (negative)
    /// by the reveal on each side. Nil when it's the same as the sink's cutout (flush or no reveal).
    var cutInStone: (width: Double, depth: Double)? {
        guard let w = sinkCutoutWidth, let d = sinkCutoutDepth, let per = revealInches, per > 0,
              reveal == "positive" || reveal == "negative" else { return nil }
        let side = reveal == "positive" ? per : -per
        return (w + 2 * side, d + 2 * side)
    }

    /// What each hole can be for, in order: the faucet (up to `faucetHoles`), then extras with a hole.
    func holeUses(faucetHoles: Int?) -> [(use: String, label: String, max: Int)] {
        var uses: [(String, String, Int)] = []
        let n = faucetHoles ?? faucetHoleCount ?? 0
        if n > 0 { uses.append(("faucet", "Faucet", n)) }
        for e in extras ?? [] where (e.holeSize ?? 0) > 0 { uses.append(("extra:\(e.id)", e.label, 1)) }
        return uses
    }

    func label(forUse use: String) -> String {
        if use == "faucet" { return "Faucet" }
        return extras?.first { "extra:\($0.id)" == use }?.label ?? "Extra"
    }

    /// "Faucet: 4" left, center, 4" right; Soap dispenser: 12" right" — like the office's sheet.
    func holesInWords(_ holes: [SheetHole]) -> String {
        let uses = Set(holes.map(\.use))
        let ordered = holeUses(faucetHoles: 6).map(\.use).filter { uses.contains($0) }
            + uses.filter { u in !holeUses(faucetHoles: 6).contains { $0.use == u } }.sorted()
        let words = ordered.map { use -> String in
            let xs = holes.filter { $0.use == use }.map(\.x).sorted()
            return "\(label(forUse: use)): " + xs.map(Inches.position).joined(separator: ", ")
        }
        return words.isEmpty ? "no holes" : words.joined(separator: "; ")
    }
}

/// What the tech found on site for one quoted sink.
struct SinkCheck: Equatable {
    var make: String?
    var model: String?
    var mount: String?
    var measuredWidth: Double?
    var measuredDepth: Double?
    var faucetMake: String?
    var faucetModel: String?
    var faucetHoles: Int?
    var holes: [SheetHole]
    var sinkOnSite: Bool?
    var faucetOnSite: Bool?
    // Only on a sheet with no sink (`needsSink`), where the tech records it.
    var sinkPicked: Bool? = nil
    var sinkProductId: UUID? = nil
    var sinkSuppliedBy: String? = nil
    var faucetProductId: UUID? = nil
    var faucetSuppliedBy: String? = nil
    var faucetSpacing: Double? = nil
    /// The sink base cabinet's width, inches (from the sheet, or what the tech found).
    var cabinetWidth: Double? = nil

    private static func norm(_ parts: String?...) -> String {
        parts.compactMap { $0 }.joined().lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func sortedHoles(_ h: [SheetHole]) -> [SheetHole] {
        h.sorted { ($0.use, $0.x) < ($1.use, $1.x) }
    }

    /// What differs from the sheet — the same keys and rules as the database: sink, mount, cutout,
    /// faucet, faucet_holes, holes, cabinet. Something the sheet didn't say isn't a difference.
    func differences(from q: QuotedSinkSheet) -> [String] {
        var out: [String] = []
        if q.needsSink { return out }
        let qSink = Self.norm(q.sinkMake, q.sinkModel)
        if !qSink.isEmpty && qSink != Self.norm(make, model) { out.append("sink") }
        if let qm = q.sinkMount, mount != qm { out.append("mount") }
        if let w = measuredWidth, let d = measuredDepth, let qw = q.sinkCutoutWidth, let qd = q.sinkCutoutDepth,
           abs(w - qw) > q.tolerance || abs(d - qd) > q.tolerance { out.append("cutout") }
        let qFaucet = Self.norm(q.faucetMake, q.faucetModel)
        if !qFaucet.isEmpty && qFaucet != Self.norm(faucetMake, faucetModel) { out.append("faucet") }
        if let qn = q.faucetHoleCount, faucetHoles != qn { out.append("faucet_holes") }
        if Self.sortedHoles(holes) != Self.sortedHoles(q.holes ?? []) { out.append("holes") }
        if let c = cabinetWidth, let qc = q.cabinetWidth, abs(c - qc) > 0.0625 { out.append("cabinet") }
        return out
    }

    /// Old → new for each difference, in plain words for the tech.
    func changeLines(from q: QuotedSinkSheet) -> [String] {
        differences(from: q).map { key in
            switch key {
            case "sink": return "Sink: \(q.sinkTitle) → \([make, model].compactMap { $0 }.joined(separator: " ").nonEmpty ?? "none")"
            case "mount": return "Mount: \(SinkCheck.mountLabel(q.sinkMount)) → \(SinkCheck.mountLabel(mount))"
            case "cutout": return "Cutout: \(Inches.size(q.sinkCutoutWidth, q.sinkCutoutDepth)) → \(Inches.size(measuredWidth, measuredDepth))"
            case "faucet": return "Faucet: \(q.faucetTitle ?? "none") → \([faucetMake, faucetModel].compactMap { $0 }.joined(separator: " ").nonEmpty ?? "none")"
            case "faucet_holes": return "Faucet holes: \(q.faucetHoleCount.map(String.init) ?? "not set") → \(faucetHoles.map(String.init) ?? "not set")"
            case "holes": return "Holes: \(q.holesInWords(q.holes ?? [])) → \(q.holesInWords(holes))"
            case "cabinet": return "Sink base cabinet: \(q.cabinetWidth.map(Inches.format) ?? "not set") → \(cabinetWidth.map(Inches.format) ?? "not set")"
            default: return key
            }
        }
    }

    /// What's still needed before this sink counts as checked (same as the office's
    /// visit_cutout_missing_evidence). Photos are counted by the caller.
    /// `laser`: the laser captures the cutout, so it isn't measured by hand.
    func missingEvidence(quoted q: QuotedSinkSheet, hasSinkPhoto: Bool, hasFaucetPhoto: Bool, laser: Bool = false) -> [String] {
        var out: [String] = []
        if sinkOnSite == nil { out.append("Say whether the sink is on site") }
        if sinkOnSite == true {
            if !hasSinkPhoto { out.append("Photo of the sink's box label or model number") }
            if !laser && (measuredWidth == nil || measuredDepth == nil) { out.append("Measure the sink's cutout") }
        }
        if q.hasFaucet && !hasFaucetPhoto { out.append("Photo of the faucet or its spec sheet") }
        return out
    }

    /// Two ¾" cabinet sides: what a cabinet loses inside (same as the office's sheet warnings).
    static let cabinetSides = 1.5

    /// The sink against its base cabinet, in the same words as the office's sheet: the maker's
    /// minimum base cabinet, else for a sink that hangs under the stone its outside width against
    /// the inside of the cabinet. Nil when it fits or there's nothing to compare.
    static func cabinetWarning(cabinet: Double?, mount: String?, outsideWidth: Double?, minBaseCabinet: Double?) -> String? {
        guard let cab = cabinet else { return nil }
        if let min = minBaseCabinet, min > 0 {
            return cab < min ? "This sink needs at least a \(Inches.format(min)) base cabinet; the cabinet is \(Inches.format(cab))." : nil
        }
        let m = mount?.lowercased().replacingOccurrences(of: "-", with: "_")
        if ["undermount", "farmhouse"].contains(m), let w = outsideWidth, w > cab - cabinetSides {
            return "This sink is \(Inches.format(w)) wide outside; a \(Inches.format(cab)) cabinet has about \(Inches.format(cab - cabinetSides)) inside, so it won't fit between the sides."
        }
        return nil
    }

    static let mounts: [(String, String)] = [
        ("undermount", "Undermount"), ("drop_in", "Drop-in"), ("farmhouse", "Farmhouse"), ("vessel", "Vessel"),
    ]
    static func mountLabel(_ m: String?) -> String { mounts.first { $0.0 == m }?.1 ?? "not set" }
}

/// Inches as shops write them: 29 1/2", read from "29 1/2", "29-1/2", "29½" or "29.5".
enum Inches {
    static func format(_ v: Double) -> String {
        let sixteenths = Int((v * 16).rounded())
        let whole = sixteenths / 16
        var num = sixteenths % 16
        var den = 16
        while num > 0 && num % 2 == 0 { num /= 2; den /= 2 }
        if num == 0 { return "\(whole)\"" }
        return whole == 0 ? "\(num)/\(den)\"" : "\(whole) \(num)/\(den)\""
    }

    static func size(_ w: Double?, _ d: Double?) -> String {
        guard let w, let d else { return "not measured" }
        return "\(format(w)) × \(format(d))"
    }

    static func position(_ x: Double) -> String {
        x == 0 ? "center" : "\(format(abs(x))) \(x < 0 ? "left" : "right")"
    }

    static func parse(_ text: String) -> Double? {
        let vulgar: [Character: String] = ["¼": " 1/4", "½": " 1/2", "¾": " 3/4", "⅛": " 1/8", "⅜": " 3/8", "⅝": " 5/8", "⅞": " 7/8"]
        var s = ""
        for c in text { s += vulgar[c] ?? String(c) }
        s = s.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "-", with: " ").trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if let d = Double(s) { return d > 0 ? d : nil }
        let parts = s.split(separator: " ").map(String.init)
        var total = 0.0
        for p in parts {
            if p.contains("/") {
                let nd = p.split(separator: "/").compactMap { Double($0) }
                guard nd.count == 2, nd[1] != 0 else { return nil }
                total += nd[0] / nd[1]
            } else if let d = Double(p) {
                total += d
            } else {
                return nil
            }
        }
        return total > 0 ? total : nil
    }
}

extension String {
    var nonEmpty: String? {
        let t = trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }
}
