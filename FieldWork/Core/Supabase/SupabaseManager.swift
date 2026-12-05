import Foundation
import Supabase
import ClerkKit

final class SupabaseManager: Sendable {
    let client: SupabaseClient

    init() {
        guard let host = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_HOST") as? String,
              !host.isEmpty,
              let url = URL(string: "https://\(host)"),
              let anonKey = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String
        else {
            fatalError("Missing SUPABASE_HOST or SUPABASE_ANON_KEY in Info.plist")
        }

        // Every request carries the tech's Clerk sign-in (Supabase trusts Clerk via Third-party auth),
        // so the database security rules know who is asking. Signed out → the public key alone.
        self.client = SupabaseClient(
            supabaseURL: url,
            supabaseKey: anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await Self.clerkSessionToken() }))
        )
    }

    /// The current Clerk session token, or nil when signed out.
    @MainActor
    static func clerkSessionToken() async throws -> String? {
        try await Clerk.shared.auth.getToken()
    }
}

/// Calls to the Fletch website for things the database can't do itself (texting / emailing the
/// customer, updating a job's sink & faucet sheet). The site checks the FieldWork sign-in (`/api/fieldwork/*`).
/// Its address is WEB_APP_URL in Config/Debug.xcconfig (via Info.plist).
enum FieldworkWebAPI {
    struct APIError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static var baseURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "WEB_APP_URL") as? String)
            .flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    /// Text or email the visit's sign-off link to the customer.
    static func sendSignoff(
        visitId: UUID, channel: SignoffChannel, address: String, name: String?, appState: AppState
    ) async throws {
        guard let baseURL else { throw APIError(message: "The website address (WEB_APP_URL) isn't set in this build") }
        guard let token = try await SupabaseManager.clerkSessionToken() else {
            throw APIError(message: "Not signed in")
        }

        var request = URLRequest(url: baseURL.appendingPathComponent("api/fieldwork/send-signoff"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "visitId": visitId.uuidString,
            "channel": channel.rawValue,
            "address": address,
            "name": name ?? NSNull(),
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw APIError(message: message ?? "Couldn't send the sign-off link")
        }
    }

    private static func authorized(_ path: String) async throws -> URLRequest {
        guard let baseURL else { throw APIError(message: "The website address (WEB_APP_URL) isn't set in this build") }
        guard let token = try await SupabaseManager.clerkSessionToken() else {
            throw APIError(message: "Not signed in")
        }
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private static func send(_ request: URLRequest, failure: String) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw APIError(message: message ?? failure)
        }
        return data
    }

    /// Carries a sink the tech recorded to the job's sheet (or a change order). Safe to repeat.
    static func recordSink(cutoutId: UUID) async throws {
        var request = try await authorized("api/fieldwork/record-sink")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["cutoutId": cutoutId.uuidString])
        _ = try await send(request, failure: "Couldn't send the sink to the office")
    }

    /// After a template visit is finished: the office compares the measured sq ft with what was priced
    /// (the over/under rule) and moves the job on. Safe to repeat.
    static func templateFinished(visitId: UUID) async throws {
        var request = try await authorized("api/fieldwork/template-finished")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["visitId": visitId.uuidString])
        _ = try await send(request, failure: "Couldn't tell the office the template is done")
    }

    /// The shop's sinks and faucets.
    static func fixtures() async throws -> Data {
        try await send(authorized("api/fieldwork/fixtures"), failure: "Couldn't load the shop's sinks")
    }
}
