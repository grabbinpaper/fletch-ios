import Foundation
import CoreLocation
import UIKit

/// Where the phone is when a visit step happens (Start, I'm here, Complete, photos, the sink check).
/// The office uses it as proof the visit happened. Apple doesn't let a company force location on,
/// so FieldWork tells the tech when it's off or approximate (LocationBanner) and records the step
/// as "no location" with the reason instead of leaving it blank. It never blocks the job
/// (Matt, Dec 5). Asks for "While Using the App" only, never "Always".
@Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    var currentLocation: CLLocation?
    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    /// Precise or approximate (iOS lets people share only an approximate spot).
    var accuracyAuthorization: CLAccuracyAuthorization = .fullAccuracy
    /// A visit step was just recorded with location turned off: the app says so (locationOffAlert).
    var offAlertPending = false

    var latitude: Double? { recentLocation?.coordinate.latitude }
    var longitude: Double? { recentLocation?.coordinate.longitude }
    /// How sure the reading is, in metres (nil without one).
    var accuracy: Double? { recentLocation.map { max(0, $0.horizontalAccuracy) } }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Location can't be recorded: turned off for FieldWork (or not answered yet).
    var isOff: Bool { !isAuthorized }
    /// On, but only an approximate spot (Precise Location turned off for FieldWork).
    var isApproximate: Bool { isAuthorized && accuracyAuthorization == .reducedAccuracy }
    /// Something the tech should fix in Settings.
    var needsAttention: Bool { isOff || isApproximate }

    /// A reading from the last two minutes; older ones don't say where the phone is now.
    private var recentLocation: CLLocation? {
        guard let loc = currentLocation, -loc.timestamp.timeIntervalSinceNow < 120 else { return nil }
        return loc
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 15   // while a visit is open: enough for photos, easy on the battery
        authorizationStatus = manager.authorizationStatus
        accuracyAuthorization = manager.accuracyAuthorization
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation() {
        manager.requestLocation()
    }

    func startUpdating() {
        manager.startUpdatingLocation()
    }

    func stopUpdating() {
        manager.stopUpdatingLocation()
    }

    /// FieldWork's page in the Settings app (Location → While Using, Precise Location on).
    @MainActor
    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    // MARK: - A reading for a visit step

    /// Where the phone is right now, for a visit step: a reading taken in the last 30 seconds, or a
    /// new one (waiting up to `timeout`). With only approximate location it asks once for the precise
    /// spot (iOS shows the tech a prompt). No reading → why: location off, or no signal.
    @MainActor
    func freshFix(timeout: TimeInterval = 6) async -> LocationFix {
        guard isAuthorized else {
            if authorizationStatus == .notDetermined { requestPermission() } else { offAlertPending = true }
            return LocationFix(missing: .off)
        }
        if isApproximate {
            try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "VisitProof")
        }
        if let loc = currentLocation, -loc.timestamp.timeIntervalSinceNow < 30 { return LocationFix(loc) }
        let asked = Date()
        manager.requestLocation()
        while Date().timeIntervalSince(asked) < timeout {
            if let loc = currentLocation, loc.timestamp >= asked.addingTimeInterval(-1) { return LocationFix(loc) }
            try? await Task.sleep(for: .milliseconds(200))
        }
        if let loc = recentLocation { return LocationFix(loc) }
        return LocationFix(missing: .noFix)
    }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        currentLocation = locations.last
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error.localizedDescription)")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        accuracyAuthorization = manager.accuracyAuthorization
        if isAuthorized { manager.requestLocation() }
    }
}

/// The phone's spot for one visit step, or why there isn't one.
struct LocationFix {
    enum Missing: String { case off, noFix = "no_fix" }

    var latitude: Double?
    var longitude: Double?
    /// Metres (iOS horizontalAccuracy).
    var accuracy: Double?
    var missing: Missing?

    init(_ loc: CLLocation) {
        latitude = loc.coordinate.latitude
        longitude = loc.coordinate.longitude
        accuracy = max(0, loc.horizontalAccuracy)
    }

    init(missing: Missing) { self.missing = missing }

    /// `p_lat` / `p_lng` / `p_accuracy` for a visit function, or `p_location_missing` without a spot.
    /// (Coordinates are left out rather than sent as "": the database rejects "" as a number.)
    var rpcParams: [String: String] {
        guard let latitude, let longitude else { return ["p_location_missing": (missing ?? .noFix).rawValue] }
        var p = ["p_lat": "\(latitude)", "p_lng": "\(longitude)"]
        if let accuracy { p["p_accuracy"] = String(format: "%.1f", accuracy) }
        return p
    }
}
