import Foundation

/// The shop's sinks and faucets from Settings → Products, for recording a sink on site. A copy stays
/// on the phone, because plenty of houses have no signal.
struct ShopFixtures: Codable {
    let holeSize: Double
    let holeSpacing: Double
    let sinks: [Sink]
    let faucets: [Faucet]

    struct Sink: Codable, Identifiable, Hashable {
        let id: UUID
        let name: String
        let make: String
        let model: String
        let offered: Bool
        let isGeneric: Bool
        let cutoutWidth: Double?
        let cutoutDepth: Double?
        let positions: [Double]
        // For the cabinet check (missing in a list saved by an older version)
        let mount: String?
        let outsideWidth: Double?
        let minBaseCabinet: Double?

        var title: String { [make, name].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    struct Faucet: Codable, Identifiable, Hashable {
        let id: UUID
        let name: String
        let make: String
        let model: String
        let offered: Bool
        let holeCount: Int?
        let holeSpacing: Double?

        var title: String { [make, name].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    /// We only supply what we sell; a customer's sink can be anything, including one that's not listed.
    func sinks(suppliedBy: String?) -> [Sink] {
        suppliedBy == "shop" ? sinks.filter { $0.offered && !$0.isGeneric } : sinks
    }

    func faucets(suppliedBy: String?) -> [Faucet] {
        suppliedBy == "shop" ? faucets.filter(\.offered) : faucets
    }

    private static let key = "shopFixtures"

    static var cached: ShopFixtures? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ShopFixtures.self, from: $0) }
    }

    static func store(_ data: Data) -> ShopFixtures? {
        guard let fixtures = try? JSONDecoder().decode(ShopFixtures.self, from: data) else { return nil }
        UserDefaults.standard.set(data, forKey: key)
        return fixtures
    }
}
