import Foundation
import SwiftData

@Model
final class CachedMeasurement {
    @Attribute(.unique) var measurementId: UUID
    var visitId: UUID
    var surfaceId: UUID

    // Quoted values (snapshot from surface at visit start)
    var quotedLengthIn: Double?
    var quotedWidthIn: Double?
    var quotedSqft: Double?
    var quotedEdgeProfileId: UUID?

    // Actuals (field-measured)
    var actualLengthIn: Double?
    var actualWidthIn: Double?
    var actualSqft: Double?

    // Edge
    var edgeProfileId: UUID?
    var edgeChanged: Bool

    // Overhang & backsplash
    var overhangDepthIn: Double?
    var backsplashIncluded: Bool?
    var backsplashHeightIn: Double?

    // Seams & finished ends
    var seamLocationsJson: String?
    var finishedEnds: String

    // Notes & status
    var templateNotes: String?
    var status: String
    var skipReason: String?
    var isFieldAdded: Bool

    // Finished edges (comma-separated: "front,right" etc.)
    var finishedEdges: String = ""

    /// An L, U, G, peninsula, angled L or bow front: measured piece by piece (`pieces`), not length × width.
    var shape: String?
    /// The shop's corner rule copied from the surface: the corner square billed twice instead of once.
    var cornerCountedTwice: Bool = false
    @Relationship(deleteRule: .cascade) var pieces: [CachedVisitPiece] = []

    @Relationship var booking: CachedBooking?
    @Relationship(deleteRule: .cascade) var cutouts: [CachedCutout]
    @Relationship(deleteRule: .cascade) var backsplashMeasurements: [CachedBacksplashMeasurement]

    init(from remote: ScheduleVisitMeasurement, visitId: UUID) {
        self.measurementId = remote.measurementId
        self.visitId = visitId
        self.surfaceId = remote.surfaceId
        self.quotedLengthIn = remote.quotedLengthIn
        self.quotedWidthIn = remote.quotedWidthIn
        self.quotedSqft = remote.quotedSqft
        self.quotedEdgeProfileId = remote.quotedEdgeProfileId
        self.actualLengthIn = remote.actualLengthIn
        self.actualWidthIn = remote.actualWidthIn
        self.actualSqft = remote.actualSqft
        self.edgeProfileId = remote.edgeProfileId
        self.edgeChanged = remote.edgeChanged ?? false
        self.overhangDepthIn = remote.overhangDepthIn
        self.backsplashIncluded = remote.backsplashIncluded
        self.backsplashHeightIn = remote.backsplashHeightIn
        self.seamLocationsJson = remote.seamLocationsJson
        self.finishedEnds = remote.finishedEnds ?? "none"
        self.finishedEdges = remote.finishedEdges ?? ""
        self.templateNotes = remote.templateNotes
        self.status = remote.status
        self.skipReason = remote.skipReason
        self.isFieldAdded = remote.isFieldAdded ?? false
        self.shape = remote.shape
        self.cornerCountedTwice = remote.cornerCountedTwice ?? false
        self.cutouts = []
        self.backsplashMeasurements = []
        self.pieces = []
        mergePieces(remote.pieces, visitId: visitId)
    }

    /// Creates a measurement for a field-added surface
    init(fieldAdded measurementId: UUID, visitId: UUID, surfaceId: UUID) {
        self.measurementId = measurementId
        self.visitId = visitId
        self.surfaceId = surfaceId
        self.quotedLengthIn = nil
        self.quotedWidthIn = nil
        self.quotedSqft = nil
        self.quotedEdgeProfileId = nil
        self.actualLengthIn = nil
        self.actualWidthIn = nil
        self.actualSqft = nil
        self.edgeProfileId = nil
        self.edgeChanged = false
        self.overhangDepthIn = nil
        self.backsplashIncluded = nil
        self.backsplashHeightIn = nil
        self.seamLocationsJson = nil
        self.finishedEnds = "none"
        self.finishedEdges = ""
        self.templateNotes = nil
        self.status = "pending"
        self.skipReason = nil
        self.isFieldAdded = true
        self.cutouts = []
        self.backsplashMeasurements = []
    }

    func update(from remote: ScheduleVisitMeasurement, visitId: UUID) {
        self.quotedLengthIn = remote.quotedLengthIn
        self.quotedWidthIn = remote.quotedWidthIn
        self.quotedSqft = remote.quotedSqft
        self.quotedEdgeProfileId = remote.quotedEdgeProfileId
        self.actualLengthIn = remote.actualLengthIn
        self.actualWidthIn = remote.actualWidthIn
        self.actualSqft = remote.actualSqft
        self.edgeProfileId = remote.edgeProfileId
        self.edgeChanged = remote.edgeChanged ?? false
        self.overhangDepthIn = remote.overhangDepthIn
        self.backsplashIncluded = remote.backsplashIncluded
        self.backsplashHeightIn = remote.backsplashHeightIn
        self.seamLocationsJson = remote.seamLocationsJson
        self.finishedEnds = remote.finishedEnds ?? "none"
        self.finishedEdges = remote.finishedEdges ?? ""
        self.templateNotes = remote.templateNotes
        self.status = remote.status
        self.skipReason = remote.skipReason
        self.isFieldAdded = remote.isFieldAdded ?? false
        self.shape = remote.shape
        self.cornerCountedTwice = remote.cornerCountedTwice ?? false
        mergePieces(remote.pieces, visitId: visitId)
    }

    /// Pieces from the office: adds the ones the phone doesn't have yet and refreshes what was quoted.
    /// The tech's measured sizes on the phone win (they may still be uploading).
    func mergePieces(_ remote: [ScheduleVisitPiece]?, visitId: UUID) {
        for r in remote ?? [] {
            if let local = pieces.first(where: { $0.visitPieceId == r.visitPieceId }) {
                local.label = r.label
                local.quotedLengthIn = r.quotedLengthIn
                local.quotedWidthIn = r.quotedWidthIn
                local.displayOrder = r.displayOrder ?? local.displayOrder
                if local.actualLengthIn == nil { local.actualLengthIn = r.actualLengthIn }
                if local.actualWidthIn == nil { local.actualWidthIn = r.actualWidthIn }
                if local.actualEndDepthIn == nil { local.actualEndDepthIn = r.actualEndDepthIn }
                continue
            }
            pieces.append(CachedVisitPiece(
                visitPieceId: r.visitPieceId, visitId: visitId, measurementId: measurementId,
                label: r.label, quotedLengthIn: r.quotedLengthIn, quotedWidthIn: r.quotedWidthIn,
                actualLengthIn: r.actualLengthIn, actualWidthIn: r.actualWidthIn, actualEndDepthIn: r.actualEndDepthIn,
                displayOrder: r.displayOrder ?? pieces.count, isFieldAdded: r.isFieldAdded ?? false
            ))
        }
    }

    /// The pieces in order (as the office drew them).
    var orderedPieces: [CachedVisitPiece] { pieces.sorted { $0.displayOrder < $1.displayOrder } }

    /// Measured piece by piece (an L, U…), rather than one length × width.
    var isByPieces: Bool { !pieces.isEmpty }

    /// Cutouts from the office: adds the ones the phone doesn't have yet (e.g. the quoted sinks on a
    /// visit just started). Once the tech has checked a quoted sink, the phone's answers win (they may
    /// still be uploading); only which evidence photos the office has is refreshed.
    func mergeCutouts(_ remote: [ScheduleCutout]?, visitId: UUID) {
        for r in remote ?? [] {
            if let local = cutouts.first(where: { $0.cutoutId == r.cutoutId }) {
                if local.isQuotedSink {
                    if local.checkedAt == nil { local.applyRemote(r) } else {
                        local.serverPhotoCategories = r.photoCategories ?? []
                        local.sheetResult = r.sheetResult
                    }
                }
                continue
            }
            let c = CachedCutout(cutoutId: r.cutoutId, visitId: visitId, measurementId: measurementId,
                                 cutoutType: r.cutoutType, source: r.source, cooktopOnsite: r.cooktopOnsite)
            c.applyRemote(r)
            cutouts.append(c)
        }
    }

    /// Whether actual dimensions differ from quoted
    var hasDimensionChange: Bool {
        if isByPieces { return pieces.contains { $0.isFieldAdded || $0.isChanged } }
        guard let qL = quotedLengthIn, let qW = quotedWidthIn,
              let aL = actualLengthIn, let aW = actualWidthIn else { return false }
        return abs(qL - aL) > 0.01 || abs(qW - aW) > 0.01
    }

    var isMeasured: Bool {
        if isByPieces { return pieces.allSatisfy(\.isMeasured) }
        return actualLengthIn != nil && actualWidthIn != nil
    }

    /// Measured sq ft: length × width, or the pieces the way the quote counts them (corner once or
    /// twice, an angled L from its outline). The office works it out again from the pieces.
    var measuredSqft: Double? {
        if isByPieces {
            guard isMeasured else { return nil }
            return PieceArea.sqft(shape: shape, pieces: orderedPieces.map { ($0.actualLengthIn ?? 0, $0.actualWidthIn ?? 0) },
                                  cornerCountedTwice: cornerCountedTwice)
        }
        guard let l = actualLengthIn, let w = actualWidthIn else { return nil }
        return (l * w) / 144.0
    }
}

/// One piece of a shaped surface on a template visit (visit_surface_piece).
@Model
final class CachedVisitPiece {
    @Attribute(.unique) var visitPieceId: UUID
    var visitId: UUID
    var measurementId: UUID
    var label: String?
    var quotedLengthIn: Double?
    var quotedWidthIn: Double?
    var actualLengthIn: Double?
    var actualWidthIn: Double?
    var actualEndDepthIn: Double?
    var displayOrder: Int
    var isFieldAdded: Bool

    @Relationship var measurement: CachedMeasurement?

    init(visitPieceId: UUID = UUID(), visitId: UUID, measurementId: UUID, label: String?, quotedLengthIn: Double? = nil,
         quotedWidthIn: Double? = nil, actualLengthIn: Double? = nil, actualWidthIn: Double? = nil,
         actualEndDepthIn: Double? = nil, displayOrder: Int, isFieldAdded: Bool) {
        self.visitPieceId = visitPieceId
        self.visitId = visitId
        self.measurementId = measurementId
        self.label = label
        self.quotedLengthIn = quotedLengthIn
        self.quotedWidthIn = quotedWidthIn
        self.actualLengthIn = actualLengthIn
        self.actualWidthIn = actualWidthIn
        self.actualEndDepthIn = actualEndDepthIn
        self.displayOrder = displayOrder
        self.isFieldAdded = isFieldAdded
    }

    var isMeasured: Bool { (actualLengthIn ?? 0) > 0 && (actualWidthIn ?? 0) > 0 }

    /// Measured differently from its quoted size (a piece with no quoted size never counts).
    var isChanged: Bool {
        guard let qL = quotedLengthIn, let qW = quotedWidthIn, let aL = actualLengthIn, let aW = actualWidthIn else { return false }
        return abs(qL - aL) > 0.01 || abs(qW - aW) > 0.01
    }
}

/// The quote's area rule (app/lib/surface-shape.ts surfaceArea), for showing the sq ft as the tech
/// measures. Pieces meet at corners in order: L and peninsula one corner, U and angled L two, G three.
enum PieceArea {
    static func corners(_ shape: String?, _ count: Int) -> Int {
        let c = (shape == "l" || shape == "peninsula") ? 1 : (shape == "u" || shape == "angled") ? 2 : shape == "g" ? 3 : 0
        return max(0, min(c, count - 1))
    }

    static func sqft(shape: String?, pieces: [(Double, Double)], cornerCountedTwice: Bool) -> Double {
        let measured = pieces.filter { $0.0 > 0 && $0.1 > 0 }
        let total = measured.reduce(0) { $0 + $1.0 * $1.1 } / 144
        let corner = cornerCountedTwice ? 0 : overlap(shape, pieces)
        return max(0, total - corner)
    }

    /// Sq ft counted twice where pieces measured to the wall meet.
    static func overlap(_ shape: String?, _ p: [(Double, Double)]) -> Double {
        if shape == "angled" {
            guard p.count >= 3, let outline = angledOutline(p) else { return 0 }
            let pieces = p.prefix(3).reduce(0) { $0 + $1.0 * $1.1 }
            return max(0, pieces - polygonArea(outline)) / 144
        }
        var total = 0.0
        for i in 0..<corners(shape, p.count) where p[i].0 > 0 && p[i].1 > 0 && p[i + 1].0 > 0 && p[i + 1].1 > 0 {
            total += p[i].1 * p[i + 1].1 / 144
        }
        return total
    }

    /// The angled L's outline: Leg A along the back wall, the Angle at 45°, Leg B down the left wall.
    static func angledOutline(_ p: [(Double, Double)]) -> [(Double, Double)]? {
        let a = p[0], d = p[1], b = p[2]
        guard [a, d, b].allSatisfy({ $0.0 > 0 && $0.1 > 0 }) else { return nil }
        let c = d.0 / 2.0.squareRoot()
        let f = c + d.1 * 2.0.squareRoot()
        let frontA = (f - a.1, a.1), frontB = (b.1, f - b.1)
        guard frontA.0 > frontB.0, frontA.0 < c + a.0, frontB.1 < c + b.0 else { return nil }
        return [(c + a.0, 0), (c, 0), (0, c), (0, c + b.0), (b.1, c + b.0), frontB, frontA, (c + a.0, a.1)]
    }

    static func polygonArea(_ pts: [(Double, Double)]) -> Double {
        var twice = 0.0
        for i in pts.indices {
            let q = pts[(i + 1) % pts.count]
            twice += pts[i].0 * q.1 - q.0 * pts[i].1
        }
        return abs(twice) / 2
    }
}
