import Foundation
import SwiftData
import Supabase

extension Notification.Name {
    /// Posted on the main thread after a photo finishes uploading.
    static let photoUploaded = Notification.Name("FieldWorkPhotoUploaded")
}

actor SyncEngine {
    private let supabase: SupabaseManager
    private let modelContainer: ModelContainer
    private let networkMonitor: NetworkMonitor

    private var isProcessing = false
    /// Something was queued during a run, after that run picked what to do.
    private var runAgain = false
    private var retryCount = 0
    private let maxRetries = 5

    enum SyncStatus: Sendable {
        case idle
        case syncing
        case error(String)
    }

    private(set) var status: SyncStatus = .idle

    init(supabase: SupabaseManager, modelContainer: ModelContainer, networkMonitor: NetworkMonitor) {
        self.supabase = supabase
        self.modelContainer = modelContainer
        self.networkMonitor = networkMonitor
    }

    func processPendingOperations() async {
        guard !isProcessing else {
            runAgain = true
            return
        }
        guard networkMonitor.isConnected else {
            status = .error("Offline")
            return
        }

        isProcessing = true
        status = .syncing

        let context = ModelContext(modelContainer)

        do {
            let descriptor = FetchDescriptor<SyncOperation>(
                predicate: #Predicate { $0.status == "pending" },
                sortBy: [SortDescriptor(\.createdAt)]
            )
            let operations = try context.fetch(descriptor)

            for operation in operations {
                do {
                    try await executeOperation(operation)
                    operation.status = "completed"
                    operation.completedAt = Date()
                    retryCount = 0
                } catch {
                    operation.retryCount += 1
                    operation.lastError = error.localizedDescription

                    if operation.retryCount >= maxRetries {
                        operation.status = "failed"
                    }
                    print("Sync operation failed: \(error)")
                }
            }

            try context.save()
            status = .idle
        } catch {
            status = .error(error.localizedDescription)
        }

        isProcessing = false
        if runAgain {
            runAgain = false
            await processPendingOperations()
        }
    }

    func queueOperation(
        type: String,
        entityType: String,
        entityId: String,
        payload: Data,
        in context: ModelContext
    ) {
        let op = SyncOperation(
            operationType: type,
            entityType: entityType,
            entityId: entityId,
            payload: payload
        )
        context.insert(op)
        try? context.save()

        Task {
            await processPendingOperations()
        }
    }

    /// Send everything queued now and wait for it, up to `timeout` seconds. Returns how many are
    /// still waiting (0 = all sent): offline, or the server kept refusing one for now.
    func sendAll(timeout: Double) async -> Int {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if !isProcessing { await processPendingOperations() }
            let left = await pendingCount
            if (left == 0 && !isProcessing) || !networkMonitor.isConnected || Date() >= deadline { return left }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    var pendingCount: Int {
        get async {
            let context = ModelContext(modelContainer)
            let descriptor = FetchDescriptor<SyncOperation>(
                predicate: #Predicate { $0.status == "pending" }
            )
            return (try? context.fetchCount(descriptor)) ?? 0
        }
    }

    var failedCount: Int {
        get async {
            let context = ModelContext(modelContainer)
            let descriptor = FetchDescriptor<SyncOperation>(
                predicate: #Predicate { $0.status == "failed" }
            )
            return (try? context.fetchCount(descriptor)) ?? 0
        }
    }

    private func executeOperation(_ operation: SyncOperation) async throws {
        switch operation.operationType {
        case "update_surface_measurements":
            try await syncSurfaceMeasurements(operation)
        case "update_visit_measurement":
            try await syncVisitMeasurement(operation)
        case "upload_photo":
            try await syncPhotoUpload(operation)
        case "update_checklist_item":
            try await syncChecklistItem(operation)
        case "upload_signature":
            try await syncSignatureUpload(operation)
        case "rpc":
            try await syncRPCCall(operation)
        case "insert_cutout":
            try await syncCutoutInsert(operation)
        case "delete_cutout":
            try await syncCutoutDelete(operation)
        case "update_cutout_check":
            try await syncCutoutCheck(operation)
        case "record_sink_on_site":
            let p = try JSONDecoder().decode(CutoutDeletePayload.self, from: operation.payload)
            try await FieldworkWebAPI.recordSink(cutoutId: p.cutoutId)
        case "template_finished":
            let p = try JSONDecoder().decode(VisitIdPayload.self, from: operation.payload)
            try await FieldworkWebAPI.templateFinished(visitId: p.visitId)
        case "insert_visit_piece":
            try await syncPieceInsert(operation)
        case "update_visit_piece":
            try await syncPieceUpdate(operation)
        case "delete_visit_piece":
            let p = try JSONDecoder().decode(VisitPieceDeletePayload.self, from: operation.payload)
            try await supabase.client.from("visit_surface_piece").delete()
                .eq("visit_piece_id", value: p.visitPieceId.uuidString).execute()
        case "insert_backsplash_measurement":
            try await syncBacksplashInsert(operation)
        case "delete_backsplash_measurement":
            try await syncBacksplashDelete(operation)
        case "update_backsplash_measurement":
            try await syncBacksplashUpdate(operation)
        default:
            print("Unknown operation type: \(operation.operationType)")
        }
    }

    private func syncSurfaceMeasurements(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(SurfaceMeasurementPayload.self, from: operation.payload)

        struct SurfaceUpdate: Encodable {
            let actual_length_inches: Double?
            let actual_width_inches: Double?
            let actual_sqft: Double?
            let template_notes: String?
        }

        try await supabase.client
            .from("surface")
            .update(SurfaceUpdate(
                actual_length_inches: payload.actualLengthInches,
                actual_width_inches: payload.actualWidthInches,
                actual_sqft: payload.actualSqft,
                template_notes: payload.templateNotes
            ))
            .eq("surface_id", value: payload.surfaceId.uuidString)
            .execute()
    }

    private func syncVisitMeasurement(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(VisitMeasurementPayload.self, from: operation.payload)

        struct MeasurementUpdate: Encodable {
            let actual_length_in: Double?
            let actual_width_in: Double?
            let actual_sqft: Double?
            let edge_profile_id: String?
            let edge_changed: Bool
            let overhang_depth_in: Double?
            let backsplash_included: Bool?
            let backsplash_height_in: Double?
            let seam_locations_json: String?
            let finished_ends: String
            let finished_edges: String
            let template_notes: String?
            let status: String
            let skip_reason: String?
        }

        try await supabase.client
            .from("visit_surface_measurement")
            .update(MeasurementUpdate(
                actual_length_in: payload.actualLengthIn,
                actual_width_in: payload.actualWidthIn,
                actual_sqft: payload.actualSqft,
                edge_profile_id: payload.edgeProfileId?.uuidString,
                edge_changed: payload.edgeChanged,
                overhang_depth_in: payload.overhangDepthIn,
                backsplash_included: payload.backsplashIncluded,
                backsplash_height_in: payload.backsplashHeightIn,
                seam_locations_json: payload.seamLocationsJson,
                finished_ends: payload.finishedEnds,
                finished_edges: payload.finishedEdges,
                template_notes: payload.templateNotes,
                status: payload.status,
                skip_reason: payload.skipReason
            ))
            .eq("measurement_id", value: payload.measurementId.uuidString)
            .execute()
    }

    private func syncPhotoUpload(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(PhotoUploadPayload.self, from: operation.payload)
        let filePath = documentsPath(for: payload.localFilePath)
        let fileURL = URL(fileURLWithPath: filePath)

        guard FileManager.default.fileExists(atPath: filePath) else {
            throw SyncError.fileNotFound(filePath)
        }

        let fileData = try Data(contentsOf: fileURL)

        // Upload compressed photo to storage
        try await uploadFile(bucket: "job-attachments", path: payload.storagePath, data: fileData, contentType: payload.mimeType)

        // Upload thumbnail if available
        var uploadedThumbPath: String?
        if let thumbLocal = payload.thumbnailLocalPath.map({ documentsPath(for: $0) }),
           let thumbStorage = payload.thumbnailStoragePath,
           FileManager.default.fileExists(atPath: thumbLocal) {
            let thumbData = try Data(contentsOf: URL(fileURLWithPath: thumbLocal))
            try await uploadFile(bucket: "job-attachments", path: thumbStorage, data: thumbData, contentType: "image/jpeg")
            uploadedThumbPath = thumbStorage
        }

        // Create job_attachment record
        struct AttachmentInsert: Encodable {
            let organization_id: String
            let job_id: String
            let category: String
            let file_name: String
            let file_path: String
            let file_size_bytes: Int
            let mime_type: String
            let uploaded_by: String
            let notes: String
        }

        try await supabase.client
            .from("job_attachment")
            .insert(AttachmentInsert(
                organization_id: payload.organizationId.uuidString,
                job_id: payload.jobId.uuidString,
                category: "template_photo",
                file_name: payload.fileName,
                file_path: payload.storagePath,
                file_size_bytes: payload.fileSizeBytes,
                mime_type: payload.mimeType,
                uploaded_by: payload.uploadedBy.uuidString,
                notes: payload.caption ?? ""
            ))
            .execute()

        // If associated with a visit, also create visit_media
        if let visitId = payload.visitId {
            struct VisitMediaInsert: Encodable {
                let visit_id: String
                let media_type: String
                let file_path: String
                let file_name: String
                let file_size_bytes: Int
                let mime_type: String
                let captured_lat: Double?
                let captured_lng: Double?
                let captured_accuracy_m: Double?
                let caption: String?
                let uploaded_by: String
                let surface_id: String?
                let thumbnail_path: String?
                let has_annotations: Bool
                let site_condition_key: String?
                let category: String
                let cutout_id: String?
                let checklist_item_id: String?
            }

            try await supabase.client
                .from("visit_media")
                .insert(VisitMediaInsert(
                    visit_id: visitId.uuidString,
                    media_type: "photo",
                    file_path: payload.storagePath,
                    file_name: payload.fileName,
                    file_size_bytes: payload.fileSizeBytes,
                    mime_type: payload.mimeType,
                    captured_lat: payload.latitude,
                    captured_lng: payload.longitude,
                    captured_accuracy_m: payload.accuracy,
                    caption: payload.caption,
                    uploaded_by: payload.uploadedBy.uuidString,
                    surface_id: payload.surfaceId?.uuidString,
                    thumbnail_path: uploadedThumbPath,
                    has_annotations: payload.hasAnnotations,
                    site_condition_key: payload.siteConditionKey,
                    category: payload.category,
                    cutout_id: payload.cutoutId?.uuidString,
                    checklist_item_id: payload.checklistItemId?.uuidString
                ))
                .execute()
        }

        // Mark photo as synced in SwiftData
        if let photoUUID = UUID(uuidString: operation.entityId) {
            let context = ModelContext(modelContainer)
            let descriptor = FetchDescriptor<CachedPhoto>(
                predicate: #Predicate { $0.localId == photoUUID }
            )
            if let photo = try? context.fetch(descriptor).first {
                photo.isSynced = true
                try? context.save()
            }
        }
        // Screens holding their own list of photos (the visit's Photos tab) re-read it.
        await MainActor.run { NotificationCenter.default.post(name: .photoUploaded, object: nil) }
    }

    private func syncChecklistItem(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(ChecklistItemPayload.self, from: operation.payload)

        struct ChecklistItemUpdate: Encodable {
            let status: String
            let notes: String?
            let checked_at: String?
            let checked_by: String?
            let response_value: String?
        }

        try await supabase.client
            .from("visit_checklist_item")
            .update(ChecklistItemUpdate(
                status: payload.status,
                notes: payload.notes,
                checked_at: payload.checkedAt?.ISO8601Format(),
                checked_by: payload.checkedBy?.uuidString,
                response_value: payload.responseValue
            ))
            .eq("visit_checklist_item_id", value: payload.itemId.uuidString)
            .execute()
    }

    private func syncSignatureUpload(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(SignatureUploadPayload.self, from: operation.payload)
        let filePath = documentsPath(for: payload.localFilePath)
        let fileURL = URL(fileURLWithPath: filePath)

        guard FileManager.default.fileExists(atPath: filePath) else {
            throw SyncError.fileNotFound(filePath)
        }

        let fileData = try Data(contentsOf: fileURL)

        // Upload to visit-media bucket
        try await uploadFile(bucket: "visit-media", path: payload.storagePath, data: fileData, contentType: "image/png")

        // Create visit_media record
        struct SignatureMediaInsert: Encodable {
            let visit_id: String
            let media_type: String
            let file_path: String
            let file_name: String
            let signed_by_name: String
            let uploaded_by: String
        }

        try await supabase.client
            .from("visit_media")
            .insert(SignatureMediaInsert(
                visit_id: payload.visitId.uuidString,
                media_type: "signature",
                file_path: payload.storagePath,
                file_name: payload.fileName,
                signed_by_name: payload.signerName,
                uploaded_by: payload.uploadedBy.uuidString
            ))
            .execute()

        // Update visit signature fields
        struct SignatureVisitUpdate: Encodable {
            let signature_captured: Bool
            let signed_by_name: String
            let signed_at: String
        }

        try await supabase.client
            .from("field_service_visit")
            .update(SignatureVisitUpdate(
                signature_captured: true,
                signed_by_name: payload.signerName,
                signed_at: Date().ISO8601Format()
            ))
            .eq("visit_id", value: payload.visitId.uuidString)
            .execute()
    }

    /// Uploads a file to storage. If it's already there, this is a retry of an earlier attempt
    /// whose upload worked but whose database step didn't (e.g. the signal dropped in between),
    /// so carry on with the database step instead of failing the same way on every retry.
    private func uploadFile(bucket: String, path: String, data: Data, contentType: String) async throws {
        do {
            try await supabase.client.storage
                .from(bucket)
                .upload(path: path, file: data, options: .init(contentType: contentType))
        } catch let error as StorageError where error.statusCode == "409" {
            NSLog("[FieldWork] %@/%@ already uploaded, continuing", bucket, path)
        }
    }

    private func syncRPCCall(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(RPCPayload.self, from: operation.payload)

        try await supabase.client
            .rpc(payload.functionName, params: payload.params)
            .execute()
    }

    private func syncCutoutInsert(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(CutoutInsertPayload.self, from: operation.payload)

        struct CutoutInsert: Encodable {
            let cutout_id: String
            let visit_id: String
            let measurement_id: String
            let cutout_type: String
            let source: String
            let make: String?
            let model: String?
            let sink_install_type: String?
            let faucet_holes: Int?
            let bring_to_shop: Bool
            let cooktop_onsite: Bool?
            let count: Int
            let location_note: String?
            let changed_from_quote: Bool
        }

        try await supabase.client
            .from("visit_cutout")
            .insert(CutoutInsert(
                cutout_id: payload.cutoutId.uuidString,
                visit_id: payload.visitId.uuidString,
                measurement_id: payload.measurementId.uuidString,
                cutout_type: payload.cutoutType,
                source: payload.source,
                make: payload.make,
                model: payload.modelName,
                sink_install_type: payload.sinkInstallType,
                faucet_holes: payload.faucetHoles,
                bring_to_shop: payload.bringToShop,
                cooktop_onsite: payload.cooktopOnsite,
                count: payload.count,
                location_note: payload.locationNote,
                changed_from_quote: payload.changedFromQuote
            ))
            .execute()
    }

    /// The tech's check of a quoted sink. The office works out what differs from the sheet and
    /// records who checked it (the signed-in tech).
    private func syncCutoutCheck(_ operation: SyncOperation) async throws {
        let p = try JSONDecoder().decode(CutoutCheckPayload.self, from: operation.payload)

        struct CheckUpdate: Encodable {
            let make: String?
            let model: String?
            let sink_install_type: String?
            let faucet_make: String?
            let faucet_model: String?
            let faucet_holes: Int?
            let holes: [SheetHole]
            let measured_cutout_width: Double?
            let measured_cutout_depth: Double?
            let sink_on_site: Bool?
            let faucet_on_site: Bool?
            let bring_to_shop: Bool
            let location_note: String?
            let checked_at: String
            let checked_lat: Double?
            let checked_lng: Double?
            let checked_accuracy_m: Double?
            let sink_picked: Bool?
            let sink_product_id: String?
            let sink_supplied_by: String?
            let faucet_product_id: String?
            let faucet_supplied_by: String?
            let faucet_hole_spacing: Double?
            let cabinet_width: Double?

            enum CodingKeys: String, CodingKey {
                case cabinet_width
                case make, model, sink_install_type, faucet_make, faucet_model, faucet_holes, holes
                case measured_cutout_width, measured_cutout_depth, sink_on_site, faucet_on_site, bring_to_shop
                case location_note, checked_at, checked_lat, checked_lng, checked_accuracy_m, sink_picked, sink_product_id
                case sink_supplied_by, faucet_product_id, faucet_supplied_by, faucet_hole_spacing
            }

            // Blanks are sent as blanks, so an answer the tech took back is cleared.
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(make, forKey: .make)
                try c.encode(model, forKey: .model)
                try c.encode(sink_install_type, forKey: .sink_install_type)
                try c.encode(faucet_make, forKey: .faucet_make)
                try c.encode(faucet_model, forKey: .faucet_model)
                try c.encode(faucet_holes, forKey: .faucet_holes)
                try c.encode(holes, forKey: .holes)
                try c.encode(measured_cutout_width, forKey: .measured_cutout_width)
                try c.encode(measured_cutout_depth, forKey: .measured_cutout_depth)
                try c.encode(sink_on_site, forKey: .sink_on_site)
                try c.encode(faucet_on_site, forKey: .faucet_on_site)
                try c.encode(bring_to_shop, forKey: .bring_to_shop)
                try c.encode(location_note, forKey: .location_note)
                try c.encode(checked_at, forKey: .checked_at)
                try c.encode(checked_lat, forKey: .checked_lat)
                try c.encode(checked_lng, forKey: .checked_lng)
                try c.encode(checked_accuracy_m, forKey: .checked_accuracy_m)
                try c.encode(sink_picked, forKey: .sink_picked)
                try c.encode(sink_product_id, forKey: .sink_product_id)
                try c.encode(sink_supplied_by, forKey: .sink_supplied_by)
                try c.encode(faucet_product_id, forKey: .faucet_product_id)
                try c.encode(faucet_supplied_by, forKey: .faucet_supplied_by)
                try c.encode(faucet_hole_spacing, forKey: .faucet_hole_spacing)
                try c.encode(cabinet_width, forKey: .cabinet_width)
            }
        }

        try await supabase.client
            .from("visit_cutout")
            .update(CheckUpdate(
                make: p.make, model: p.model, sink_install_type: p.mount,
                faucet_make: p.faucetMake, faucet_model: p.faucetModel, faucet_holes: p.faucetHoles,
                holes: p.holes, measured_cutout_width: p.measuredWidth, measured_cutout_depth: p.measuredDepth,
                sink_on_site: p.sinkOnSite, faucet_on_site: p.faucetOnSite, bring_to_shop: p.bringToShop ?? (p.sinkOnSite == false),
                location_note: p.note, checked_at: p.checkedAt.ISO8601Format(), checked_lat: p.latitude, checked_lng: p.longitude, checked_accuracy_m: p.accuracy,
                sink_picked: p.sinkPicked, sink_product_id: p.sinkProductId?.uuidString, sink_supplied_by: p.sinkSuppliedBy,
                faucet_product_id: p.faucetProductId?.uuidString, faucet_supplied_by: p.faucetSuppliedBy, faucet_hole_spacing: p.faucetSpacing,
                cabinet_width: p.cabinetWidth
            ))
            .eq("cutout_id", value: p.cutoutId.uuidString)
            .execute()
    }

    private func syncCutoutDelete(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(CutoutDeletePayload.self, from: operation.payload)

        try await supabase.client
            .from("visit_cutout")
            .delete()
            .eq("cutout_id", value: payload.cutoutId.uuidString)
            .execute()
    }

    private func syncBacksplashInsert(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(BacksplashInsertPayload.self, from: operation.payload)

        struct BacksplashInsert: Encodable {
            let backsplash_measurement_id: String
            let visit_id: String
            let measurement_id: String
            let surface_backsplash_id: String?
            let location: String
            let quoted_height_in: Double?
            let quoted_length_in: Double?
            let actual_height_in: Double?
            let actual_length_in: Double?
            let finished_ends: Int
            let source: String
            let notes: String?
        }

        try await supabase.client
            .from("visit_backsplash_measurement")
            .insert(BacksplashInsert(
                backsplash_measurement_id: payload.backsplashMeasurementId.uuidString,
                visit_id: payload.visitId.uuidString,
                measurement_id: payload.measurementId.uuidString,
                surface_backsplash_id: payload.surfaceBacksplashId?.uuidString,
                location: payload.location,
                quoted_height_in: payload.quotedHeightIn,
                quoted_length_in: payload.quotedLengthIn,
                actual_height_in: payload.actualHeightIn,
                actual_length_in: payload.actualLengthIn,
                finished_ends: payload.finishedEnds,
                source: payload.source,
                notes: payload.notes
            ))
            .execute()
    }

    /// The tech's measured size for a splash piece (quoted pieces are created on the server when
    /// the visit starts; completion needs their height and length).
    private func syncBacksplashUpdate(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(BacksplashUpdatePayload.self, from: operation.payload)

        struct BacksplashUpdate: Encodable {
            let actual_height_in: Double?
            let actual_length_in: Double?
            let finished_ends: Int
            let notes: String?
        }

        try await supabase.client
            .from("visit_backsplash_measurement")
            .update(BacksplashUpdate(
                actual_height_in: payload.actualHeightIn,
                actual_length_in: payload.actualLengthIn,
                finished_ends: payload.finishedEnds,
                notes: payload.notes
            ))
            .eq("backsplash_measurement_id", value: payload.backsplashMeasurementId.uuidString)
            .execute()
    }

    private func syncBacksplashDelete(_ operation: SyncOperation) async throws {
        let payload = try JSONDecoder().decode(BacksplashDeletePayload.self, from: operation.payload)

        try await supabase.client
            .from("visit_backsplash_measurement")
            .delete()
            .eq("backsplash_measurement_id", value: payload.backsplashMeasurementId.uuidString)
            .execute()
    }
}

extension SyncEngine {
    /// A piece the tech added to a shaped surface (the quoted ones are made when the visit starts).
    fileprivate func syncPieceInsert(_ operation: SyncOperation) async throws {
        let p = try JSONDecoder().decode(VisitPiecePayload.self, from: operation.payload)
        struct Insert: Encodable {
            let visit_piece_id: String, visit_id: String, measurement_id: String, label: String?
            let actual_length_in: Double?, actual_width_in: Double?, actual_end_depth_in: Double?
            let display_order: Int, is_field_added: Bool
        }
        try await supabase.client.from("visit_surface_piece").insert(Insert(
            visit_piece_id: p.visitPieceId.uuidString, visit_id: p.visitId.uuidString, measurement_id: p.measurementId.uuidString,
            label: p.label, actual_length_in: p.actualLengthIn, actual_width_in: p.actualWidthIn, actual_end_depth_in: p.actualEndDepthIn,
            display_order: p.displayOrder, is_field_added: true
        )).execute()
    }

    /// The tech's measured size for a piece.
    fileprivate func syncPieceUpdate(_ operation: SyncOperation) async throws {
        let p = try JSONDecoder().decode(VisitPiecePayload.self, from: operation.payload)
        struct Update: Encodable { let label: String?, actual_length_in: Double?, actual_width_in: Double?, actual_end_depth_in: Double? }
        try await supabase.client.from("visit_surface_piece")
            .update(Update(label: p.label, actual_length_in: p.actualLengthIn, actual_width_in: p.actualWidthIn, actual_end_depth_in: p.actualEndDepthIn))
            .eq("visit_piece_id", value: p.visitPieceId.uuidString).execute()
    }
}

enum SyncError: LocalizedError {
    case fileNotFound(String)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "File not found: \(path)"
        }
    }
}

// MARK: - Sync Payloads

struct SurfaceMeasurementPayload: Codable {
    let surfaceId: UUID
    let actualLengthInches: Double?
    let actualWidthInches: Double?
    let actualSqft: Double?
    let templateNotes: String?
}

struct PhotoUploadPayload: Codable {
    let localFilePath: String
    let storagePath: String
    let fileName: String
    let mimeType: String
    let fileSizeBytes: Int
    let organizationId: UUID
    let jobId: UUID
    let visitId: UUID?
    let surfaceId: UUID?
    let uploadedBy: UUID
    let caption: String?
    let latitude: Double?
    let longitude: Double?
    let thumbnailLocalPath: String?
    let thumbnailStoragePath: String?
    let hasAnnotations: Bool
    let siteConditionKey: String?
    let category: String
    /// Evidence for a quoted sink (category "sink_label" / "faucet"). Optional so uploads queued by
    /// an older build still decode.
    var cutoutId: UUID? = nil
    /// Taken for a checklist item marked Photo. Optional for the same reason.
    var checklistItemId: UUID? = nil
    /// How sure the photo's spot is, metres. Optional for the same reason.
    var accuracy: Double? = nil
}

struct ChecklistItemPayload: Codable {
    let itemId: UUID
    let status: String
    let notes: String?
    let checkedAt: Date?
    let checkedBy: UUID?
    let responseValue: String?
}

struct SignatureUploadPayload: Codable {
    let visitId: UUID
    let localFilePath: String
    let storagePath: String
    let fileName: String
    let signerName: String
    let uploadedBy: UUID
}

struct RPCPayload: Codable {
    let functionName: String
    let params: [String: String]
}

struct VisitMeasurementPayload: Codable {
    let measurementId: UUID
    let actualLengthIn: Double?
    let actualWidthIn: Double?
    let actualSqft: Double?
    let edgeProfileId: UUID?
    let edgeChanged: Bool
    let overhangDepthIn: Double?
    let backsplashIncluded: Bool?
    let backsplashHeightIn: Double?
    let seamLocationsJson: String?
    let finishedEnds: String
    let finishedEdges: String
    let templateNotes: String?
    let status: String
    let skipReason: String?
}

struct CutoutInsertPayload: Codable {
    let cutoutId: UUID
    let visitId: UUID
    let measurementId: UUID
    let cutoutType: String
    let source: String
    let make: String?
    let modelName: String?
    let sinkInstallType: String?
    let faucetHoles: Int?
    let bringToShop: Bool
    let cooktopOnsite: Bool?
    let count: Int
    let locationNote: String?
    let changedFromQuote: Bool
}

struct CutoutCheckPayload: Codable {
    let cutoutId: UUID
    let make: String?
    let model: String?
    let mount: String?
    let faucetMake: String?
    let faucetModel: String?
    let faucetHoles: Int?
    let holes: [SheetHole]
    let measuredWidth: Double?
    let measuredDepth: Double?
    let sinkOnSite: Bool?
    let faucetOnSite: Bool?
    let note: String?
    let checkedAt: Date
    let latitude: Double?
    let longitude: Double?
    var bringToShop: Bool? = nil
    var sinkPicked: Bool? = nil
    var sinkProductId: UUID? = nil
    var sinkSuppliedBy: String? = nil
    var faucetProductId: UUID? = nil
    var faucetSuppliedBy: String? = nil
    var faucetSpacing: Double? = nil
    var cabinetWidth: Double? = nil
    /// How sure the spot is, metres.
    var accuracy: Double? = nil
}

struct CutoutDeletePayload: Codable {
    let cutoutId: UUID
}

struct VisitPiecePayload: Codable {
    let visitPieceId: UUID
    let visitId: UUID
    let measurementId: UUID
    let label: String?
    let actualLengthIn: Double?
    let actualWidthIn: Double?
    let actualEndDepthIn: Double?
    let displayOrder: Int
}

struct VisitPieceDeletePayload: Codable {
    let visitPieceId: UUID
}

struct VisitIdPayload: Codable {
    let visitId: UUID
}

struct BacksplashInsertPayload: Codable {
    let backsplashMeasurementId: UUID
    let visitId: UUID
    let measurementId: UUID
    let surfaceBacksplashId: UUID?
    let location: String
    let quotedHeightIn: Double?
    let quotedLengthIn: Double?
    let actualHeightIn: Double?
    let actualLengthIn: Double?
    let finishedEnds: Int
    let source: String
    let notes: String?
}

struct BacksplashUpdatePayload: Codable {
    let backsplashMeasurementId: UUID
    let actualHeightIn: Double?
    let actualLengthIn: Double?
    let finishedEnds: Int
    let notes: String?
}

struct BacksplashDeletePayload: Codable {
    let backsplashMeasurementId: UUID
}
