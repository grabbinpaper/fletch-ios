import Foundation

// MARK: - User/Auth Models

struct UserAccount: Codable {
    let userId: UUID
    let organizationId: UUID
    let staffId: UUID
    let email: String
    let authProviderId: String?
    let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case organizationId = "organization_id"
        case staffId = "staff_id"
        case email
        case authProviderId = "auth_provider_id"
        case isActive = "is_active"
    }
}

struct Staff: Codable {
    let staffId: UUID
    let organizationId: UUID
    let firstName: String
    let lastName: String
    let preferredName: String?
    let email: String?
    let phone: String?
    let mobile: String?
    let title: String?

    enum CodingKeys: String, CodingKey {
        case staffId = "staff_id"
        case organizationId = "organization_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case preferredName = "preferred_name"
        case email, phone, mobile, title
    }
}

struct CrewMember: Codable {
    let crewMemberId: UUID
    let crewId: UUID
    let staffId: UUID?
    let firstName: String
    let lastName: String
    let isLead: Bool?
    let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case crewMemberId = "crew_member_id"
        case crewId = "crew_id"
        case staffId = "staff_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case isLead = "is_lead"
        case isActive = "is_active"
    }
}

// MARK: - Schedule RPC Response

struct ScheduleResponse: Codable {
    let crewId: UUID?
    let bookings: [ScheduleBooking]

    enum CodingKeys: String, CodingKey {
        case crewId = "crew_id"
        case bookings
    }
}

struct ScheduleBooking: Codable, Identifiable {
    var id: UUID { bookingId }

    let bookingId: UUID
    let scheduledDate: String
    let startDatetime: String
    let endDatetime: String
    /// The office's place for this visit in the day (Scheduling → day map); nil = by booked time.
    let stopOrder: Int?
    let arrivalWindowStart: String?
    let arrivalWindowEnd: String?
    let status: String
    let priority: String
    let siteAddress: String?
    let siteLatitude: Double?
    let siteLongitude: Double?
    let notes: String?
    let internalNotes: String?
    /// Helpers going with the person responsible (they carry and lift; no app). Names are optional.
    let helperCount: Int?
    let helperNames: String?
    let service: ScheduleService
    let jobService: ScheduleJobService?
    let job: ScheduleJob?
    let customer: ScheduleCustomer?
    let contact: ScheduleContact?
    let surfaces: [ScheduleSurface]
    let visit: ScheduleVisit?

    enum CodingKeys: String, CodingKey {
        case bookingId = "booking_id"
        case scheduledDate = "scheduled_date"
        case startDatetime = "start_datetime"
        case endDatetime = "end_datetime"
        case stopOrder = "stop_order"
        case arrivalWindowStart = "arrival_window_start"
        case arrivalWindowEnd = "arrival_window_end"
        case status, priority
        case siteAddress = "site_address"
        case siteLatitude = "site_latitude"
        case siteLongitude = "site_longitude"
        case notes
        case internalNotes = "internal_notes"
        case helperCount = "helper_count"
        case helperNames = "helper_names"
        case service
        case jobService = "job_service"
        case job, customer, contact, surfaces, visit
    }

    /// Whether the customer signs off: the visit's own setting once it has started, else the customer's.
    var signatureRequired: Bool {
        visit?.signatureRequired ?? customer?.signatureRequired ?? false
    }
}

struct ScheduleService: Codable {
    let serviceId: UUID
    let name: String
    let code: String?
    /// What kind of visit this is: the service's visit type (TMPL, INST, …), set per shop in Settings.
    let visitTypeCode: String?
    /// Install visits: another install day is still booked for this job after this one.
    let moreInstallDays: Bool?
    /// Template visits: "tape" (sizes typed here) or "laser" (sizes come from the laser files the tech adds on the web).
    let measuredWith: String?

    enum CodingKeys: String, CodingKey {
        case serviceId = "service_id"
        case name, code
        case visitTypeCode = "visit_type_code"
        case moreInstallDays = "more_install_days"
        case measuredWith = "measured_with"
    }
}

struct ScheduleJobService: Codable {
    let jobServiceId: UUID
    let status: String
    let sequenceOrder: Int

    enum CodingKeys: String, CodingKey {
        case jobServiceId = "job_service_id"
        case status
        case sequenceOrder = "sequence_order"
    }
}

struct ScheduleJob: Codable {
    let jobId: UUID
    let jobNumber: String
    let status: String
    let priority: String
    let constructionType: String?
    let tearoutRequired: Bool?
    let tearoutNotes: String?
    let plumbingDisconnect: Bool?
    let siteAddressLine1: String?
    let siteAddressLine2: String?
    let siteCity: String?
    let siteState: String?
    let siteZip: String?
    /// New builds: the lot ("14") and the project, i.e. the builder's subdivision ("Willow Creek")
    let siteLotNumber: String?
    let projectName: String?
    let siteLatitude: Double?
    let siteLongitude: Double?
    let siteContactName: String?
    let siteContactPhone: String?
    let siteAccessNotes: String?
    let specialInstructions: String?
    let totalSqft: Double?
    let numPieces: Int?
    let salespersonName: String?
    let salespersonPhone: String?
    let salespersonEmail: String?

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case jobNumber = "job_number"
        case status, priority
        case constructionType = "construction_type"
        case tearoutRequired = "tearout_required"
        case tearoutNotes = "tearout_notes"
        case plumbingDisconnect = "plumbing_disconnect"
        case siteAddressLine1 = "site_address_line1"
        case siteAddressLine2 = "site_address_line2"
        case siteCity = "site_city"
        case siteState = "site_state"
        case siteZip = "site_zip"
        case siteLotNumber = "site_lot_number"
        case projectName = "project_name"
        case siteLatitude = "site_latitude"
        case siteLongitude = "site_longitude"
        case siteContactName = "site_contact_name"
        case siteContactPhone = "site_contact_phone"
        case siteAccessNotes = "site_access_notes"
        case specialInstructions = "special_instructions"
        case totalSqft = "total_sqft"
        case numPieces = "num_pieces"
        case salespersonName = "salesperson_name"
        case salespersonPhone = "salesperson_phone"
        case salespersonEmail = "salesperson_email"
    }

    var fullAddress: String {
        [siteAddressLine1, siteAddressLine2, siteCity, siteState, siteZip]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

struct ScheduleCustomer: Codable {
    let customerId: UUID
    let name: String
    let firstName: String?
    let lastName: String?
    let phone: String?
    let email: String?
    let accountNumber: String?
    let customerType: String?
    let signatureRequired: Bool?

    enum CodingKeys: String, CodingKey {
        case customerId = "customer_id"
        case name
        case firstName = "first_name"
        case lastName = "last_name"
        case phone, email
        case accountNumber = "account_number"
        case customerType = "customer_type"
        case signatureRequired = "signature_required"
    }

    var displayName: String {
        if let first = firstName, let last = lastName, !first.isEmpty {
            return "\(first) \(last)"
        }
        return name
    }
}

struct ScheduleContact: Codable {
    let contactId: UUID
    let firstName: String
    let lastName: String
    let phone: String?
    let mobile: String?
    let email: String?

    enum CodingKeys: String, CodingKey {
        case contactId = "contact_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case phone, mobile, email
    }

    var fullName: String { "\(firstName) \(lastName)" }
    var bestPhone: String? { mobile ?? phone }
}

struct ScheduleSurface: Codable, Identifiable {
    var id: UUID { surfaceId }

    let surfaceId: UUID
    let name: String?
    let roomName: String?
    let roomQualifier: String?
    let displayOrder: Int?
    let estimatedSqft: Double?
    let estimatedLengthInches: Double?
    let estimatedWidthInches: Double?
    let actualSqft: Double?
    let actualLengthInches: Double?
    let actualWidthInches: Double?
    let templateNotes: String?
    let templatedAt: String?
    let hasBacksplash: Bool?
    let material: ScheduleMaterial?
    let edgeProfile: ScheduleEdgeProfile?
    let backsplashPieces: [ScheduleBacksplash]
    /// Install visits: the status from an earlier, finished install day (multi-day installs).
    let installStatus: String?

    enum CodingKeys: String, CodingKey {
        case installStatus = "install_status"
        case surfaceId = "surface_id"
        case name
        case roomName = "room_name"
        case roomQualifier = "room_qualifier"
        case displayOrder = "display_order"
        case estimatedSqft = "estimated_sqft"
        case estimatedLengthInches = "estimated_length_inches"
        case estimatedWidthInches = "estimated_width_inches"
        case actualSqft = "actual_sqft"
        case actualLengthInches = "actual_length_inches"
        case actualWidthInches = "actual_width_inches"
        case templateNotes = "template_notes"
        case templatedAt = "templated_at"
        case hasBacksplash = "has_backsplash"
        case material
        case edgeProfile = "edge_profile"
        case backsplashPieces = "backsplash_pieces"
    }

    var displayName: String {
        let room = roomName ?? ""
        let qualifier = roomQualifier
            .flatMap { $0.isEmpty || $0.caseInsensitiveCompare(room) == .orderedSame ? nil : " (\($0))" } ?? ""
        let surfaceName = name ?? "Surface"
        return "\(room)\(qualifier) — \(surfaceName)"
    }

    var isTemplated: Bool { templatedAt != nil }
}

struct ScheduleMaterial: Codable {
    let materialId: UUID
    let name: String
    let manufacturer: String?
    let colorCode: String?

    enum CodingKeys: String, CodingKey {
        case materialId = "material_id"
        case name, manufacturer
        case colorCode = "color_code"
    }

    var displayName: String {
        if let mfr = manufacturer, !mfr.isEmpty {
            return "\(mfr) \(name)"
        }
        return name
    }
}

struct ScheduleEdgeProfile: Codable {
    let edgeProfileId: UUID
    let name: String
    let code: String?

    enum CodingKeys: String, CodingKey {
        case edgeProfileId = "edge_profile_id"
        case name, code
    }
}

struct ScheduleBacksplash: Codable, Identifiable {
    var id: UUID { surfaceBacksplashId }

    let surfaceBacksplashId: UUID
    let displayOrder: Int?
    let heightInches: Double
    let lengthInches: Double
    let finishedEnds: Int
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case surfaceBacksplashId = "surface_backsplash_id"
        case displayOrder = "display_order"
        case heightInches = "height_inches"
        case lengthInches = "length_inches"
        case finishedEnds = "finished_ends"
        case notes
    }
}

struct ScheduleVisit: Codable {
    let visitId: UUID
    let status: String
    let outcome: String?
    let departedAt: String?
    let arrivedAt: String?
    let workStartedAt: String?
    let completedAt: String?
    let fieldNotes: String?
    let signatureRequired: Bool?
    let signatureCaptured: Bool?
    let startingAddress: String?
    let calculatedMiles: Double?
    let travelTimeMinutes: Int?
    let measurements: [ScheduleVisitMeasurement]?

    enum CodingKeys: String, CodingKey {
        case visitId = "visit_id"
        case status, outcome
        case departedAt = "departed_at"
        case arrivedAt = "arrived_at"
        case workStartedAt = "work_started_at"
        case completedAt = "completed_at"
        case fieldNotes = "field_notes"
        case signatureRequired = "signature_required"
        case signatureCaptured = "signature_captured"
        case startingAddress = "starting_address"
        case calculatedMiles = "calculated_miles"
        case travelTimeMinutes = "travel_time_minutes"
        case measurements
    }
}

struct ScheduleVisitMeasurement: Codable, Identifiable {
    var id: UUID { measurementId }

    let measurementId: UUID
    let surfaceId: UUID
    let quotedLengthIn: Double?
    let quotedWidthIn: Double?
    let quotedSqft: Double?
    let quotedEdgeProfileId: UUID?
    let actualLengthIn: Double?
    let actualWidthIn: Double?
    let actualSqft: Double?
    let edgeProfileId: UUID?
    let edgeChanged: Bool?
    let overhangDepthIn: Double?
    let backsplashIncluded: Bool?
    let backsplashHeightIn: Double?
    let seamLocationsJson: String?
    let finishedEnds: String?
    let finishedEdges: String?
    let templateNotes: String?
    let status: String
    let skipReason: String?
    let isFieldAdded: Bool?
    let backsplashMeasurements: [ScheduleBacksplashMeasurement]?
    let cutouts: [ScheduleCutout]?
    /// An L, U, peninsula, angled L or bow front is measured piece by piece (visit_surface_piece).
    let shape: String?
    let cornerCountedTwice: Bool?
    let pieces: [ScheduleVisitPiece]?

    enum CodingKeys: String, CodingKey {
        case measurementId = "measurement_id"
        case surfaceId = "surface_id"
        case quotedLengthIn = "quoted_length_in"
        case quotedWidthIn = "quoted_width_in"
        case quotedSqft = "quoted_sqft"
        case quotedEdgeProfileId = "quoted_edge_profile_id"
        case actualLengthIn = "actual_length_in"
        case actualWidthIn = "actual_width_in"
        case actualSqft = "actual_sqft"
        case edgeProfileId = "edge_profile_id"
        case edgeChanged = "edge_changed"
        case overhangDepthIn = "overhang_depth_in"
        case backsplashIncluded = "backsplash_included"
        case backsplashHeightIn = "backsplash_height_in"
        case seamLocationsJson = "seam_locations_json"
        case finishedEnds = "finished_ends"
        case finishedEdges = "finished_edges"
        case templateNotes = "template_notes"
        case status
        case skipReason = "skip_reason"
        case isFieldAdded = "is_field_added"
        case backsplashMeasurements = "backsplash_measurements"
        case cutouts
        case shape
        case cornerCountedTwice = "corner_counted_twice"
        case pieces
    }
}

/// One piece of a shaped surface on a template visit: the quoted size (none when sized by sq ft) and the measured one.
struct ScheduleVisitPiece: Codable {
    let visitPieceId: UUID
    let surfacePieceId: UUID?
    let label: String?
    let quotedLengthIn: Double?
    let quotedWidthIn: Double?
    let quotedEndDepthIn: Double?
    let actualLengthIn: Double?
    let actualWidthIn: Double?
    let actualEndDepthIn: Double?
    let displayOrder: Int?
    let isFieldAdded: Bool?

    enum CodingKeys: String, CodingKey {
        case visitPieceId = "visit_piece_id"
        case surfacePieceId = "surface_piece_id"
        case label
        case quotedLengthIn = "quoted_length_in"
        case quotedWidthIn = "quoted_width_in"
        case quotedEndDepthIn = "quoted_end_depth_in"
        case actualLengthIn = "actual_length_in"
        case actualWidthIn = "actual_width_in"
        case actualEndDepthIn = "actual_end_depth_in"
        case displayOrder = "display_order"
        case isFieldAdded = "is_field_added"
    }
}

/// A cutout on a surface (visit_cutout): a quoted sink from the sink & faucet sheet, or one the tech added.
struct ScheduleCutout: Codable, Identifiable {
    var id: UUID { cutoutId }

    let cutoutId: UUID
    let cutoutType: String
    let source: String
    let make: String?
    let model: String?
    let sinkInstallType: String?
    let faucetHoles: Int?
    let bringToShop: Bool?
    let cooktopOnsite: Bool?
    let count: Int?
    let locationNote: String?
    let changedFromQuote: Bool?
    let sinkSheetId: UUID?
    let sinkSheetVersion: Int?
    let quoted: QuotedSinkSheet?
    let faucetMake: String?
    let faucetModel: String?
    let holes: [SheetHole]?
    let measuredCutoutWidth: Double?
    let measuredCutoutDepth: Double?
    let sinkOnSite: Bool?
    let faucetOnSite: Bool?
    let checkedAt: String?
    let differences: [String]?
    let photoCategories: [String]?
    let sinkPicked: Bool?
    let sinkProductId: UUID?
    let sinkSuppliedBy: String?
    let faucetProductId: UUID?
    let faucetSuppliedBy: String?
    let faucetHoleSpacing: Double?
    let cabinetWidth: Double?
    let sheetResult: String?

    enum CodingKeys: String, CodingKey {
        case source, make, model, count, quoted, holes, differences
        case cabinetWidth = "cabinet_width"
        case cutoutId = "cutout_id"
        case cutoutType = "cutout_type"
        case sinkInstallType = "sink_install_type"
        case faucetHoles = "faucet_holes"
        case bringToShop = "bring_to_shop"
        case cooktopOnsite = "cooktop_onsite"
        case locationNote = "location_note"
        case changedFromQuote = "changed_from_quote"
        case sinkSheetId = "sink_sheet_id"
        case sinkSheetVersion = "sink_sheet_version"
        case faucetMake = "faucet_make"
        case faucetModel = "faucet_model"
        case measuredCutoutWidth = "measured_cutout_width"
        case measuredCutoutDepth = "measured_cutout_depth"
        case sinkOnSite = "sink_on_site"
        case faucetOnSite = "faucet_on_site"
        case checkedAt = "checked_at"
        case photoCategories = "photo_categories"
        case sinkPicked = "sink_picked"
        case sinkProductId = "sink_product_id"
        case sinkSuppliedBy = "sink_supplied_by"
        case faucetProductId = "faucet_product_id"
        case faucetSuppliedBy = "faucet_supplied_by"
        case faucetHoleSpacing = "faucet_hole_spacing"
        case sheetResult = "sheet_result"
    }

    private static func json<T: Encodable>(_ v: T?) -> String? {
        v.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) }
    }
    var quotedJson: String? { Self.json(quoted) }
    var holesJson: String? { Self.json(holes) }
}

struct ScheduleBacksplashMeasurement: Codable, Identifiable {
    var id: UUID { backsplashMeasurementId }

    let backsplashMeasurementId: UUID
    let surfaceBacksplashId: UUID?
    let location: String
    let quotedHeightIn: Double?
    let quotedLengthIn: Double?
    let actualHeightIn: Double?
    let actualLengthIn: Double?
    let finishedEnds: Int
    let source: String
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case backsplashMeasurementId = "backsplash_measurement_id"
        case surfaceBacksplashId = "surface_backsplash_id"
        case location
        case quotedHeightIn = "quoted_height_in"
        case quotedLengthIn = "quoted_length_in"
        case actualHeightIn = "actual_height_in"
        case actualLengthIn = "actual_length_in"
        case finishedEnds = "finished_ends"
        case source, notes
    }
}

// MARK: - Checklist Models

struct ChecklistItemResponse: Codable, Identifiable {
    var id: UUID { visitChecklistItemId }

    let visitChecklistItemId: UUID
    let visitChecklistId: UUID
    let templateItemId: UUID?
    let label: String
    let displayOrder: Int
    let section: String?
    let status: String
    let notes: String?
    let checkedAt: String?
    let fieldType: String?
    let responseValue: String?
    let requiresPhoto: Bool?
    let photoCount: Int?

    enum CodingKeys: String, CodingKey {
        case visitChecklistItemId = "visit_checklist_item_id"
        case visitChecklistId = "visit_checklist_id"
        case templateItemId = "template_item_id"
        case label
        case displayOrder = "display_order"
        case section, status, notes
        case checkedAt = "checked_at"
        case fieldType = "field_type"
        case responseValue = "response_value"
        case requiresPhoto = "requires_photo"
        case photoCount = "photo_count"
    }
}
