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
        self.cutouts = []
        self.backsplashMeasurements = []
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

    func update(from remote: ScheduleVisitMeasurement) {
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
    }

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
        guard let qL = quotedLengthIn, let qW = quotedWidthIn,
              let aL = actualLengthIn, let aW = actualWidthIn else { return false }
        return abs(qL - aL) > 0.01 || abs(qW - aW) > 0.01
    }

    var isMeasured: Bool {
        actualLengthIn != nil && actualWidthIn != nil
    }
}
