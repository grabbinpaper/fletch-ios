import SwiftUI

/// Tells the tech when FieldWork can't record where they are (location off, or approximate only),
/// with a button straight to FieldWork's page in Settings. Shown on Home and the visit screens.
/// Nothing is blocked (Matt, Dec 5); the visit records "no location" and the office sees it.
struct LocationBanner: View {
    @Environment(AppState.self) private var appState
    /// One line, for the visit screens (Home has room for the full explanation).
    var compact = false

    var body: some View {
        let location = appState.locationManager
        if location.needsAttention && compact {
            HStack(spacing: 10) {
                Image(systemName: location.isOff ? "location.slash.fill" : "location.circle")
                    .foregroundStyle(Color.sfDanger)
                Text(location.isOff ? "Location is off" : "Location is approximate")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.sfInk)
                Spacer(minLength: 8)
                Button("Turn On") { LocationManager.openSettings() }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("openLocationSettings")
            }
            .padding(.horizontal, 14)
            .background(Color.sfDanger.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.sfDanger.opacity(0.3), lineWidth: 1))
        } else if location.needsAttention {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: location.isOff ? "location.slash.fill" : "location.circle")
                    .font(.title2)
                    .foregroundStyle(Color.sfDanger)
                VStack(alignment: .leading, spacing: 8) {
                    Text(location.isOff ? "Location is off for FieldWork" : "Location is set to approximate")
                        .font(.headline)
                        .foregroundStyle(Color.sfInk)
                    Text(location.isOff
                         ? "Each visit records where it happened. Turn on Location (While Using the App) for FieldWork."
                         : "Each visit records where it happened. Turn on Precise Location for FieldWork.")
                        .font(.subheadline)
                        .foregroundStyle(Color.sfInkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Settings") { LocationManager.openSettings() }
                        .font(.headline)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("openLocationSettings")
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Color.sfDanger.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.sfDanger.opacity(0.3), lineWidth: 1))
        }
    }
}

extension View {
    /// A visit screen: keeps the phone's location fresh while it's open (for photos and checks) and
    /// shows the banner when location is off or approximate.
    func visitLocation() -> some View { modifier(VisitLocation()) }

    /// Once, at the app's root: after a visit step was recorded with location turned off, say so
    /// and offer Settings. The step itself has gone through.
    func locationOffAlert() -> some View { modifier(LocationOffAlert()) }
}

private struct VisitLocation: ViewModifier {
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                LocationBanner(compact: true).padding(.horizontal).padding(.top, 4)
            }
            .onAppear {
                if appState.locationManager.authorizationStatus == .notDetermined { appState.locationManager.requestPermission() }
                appState.locationManager.startUpdating()
            }
            .onDisappear { appState.locationManager.stopUpdating() }
    }
}

private struct LocationOffAlert: ViewModifier {
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        @Bindable var location = appState.locationManager
        content.alert("Turn on Location", isPresented: $location.offAlertPending) {
            Button("Open Settings") { LocationManager.openSettings() }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("That step was saved without your location, and the office will see \"no location\" on the visit. FieldWork needs Location (While Using the App) to record where each visit happens.")
        }
    }
}
