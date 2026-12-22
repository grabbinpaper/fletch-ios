import SwiftUI
import SwiftData

enum AppTab: String {
    case home
    case schedule
    case activeVisit
    case settings
}

struct MainTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var appState = appState

        // Line icons, solid when selected (Tab… and Tab…On in the asset catalog).
        TabView(selection: $appState.selectedTab) {
            Tab("Home", image: icon("TabHome", .home), value: AppTab.home) {
                HomeView()
                    .tint(.sfInk)
            }

            Tab("Schedule", image: icon("TabSchedule", .schedule), value: AppTab.schedule) {
                ScheduleView()
                    .tint(.sfInk)
            }

            Tab("Visit", image: icon("TabVisit", .activeVisit), value: AppTab.activeVisit) {
                activeVisitContent
                    .tint(.sfInk)
            }
            .badge(appState.activeBooking != nil ? 1 : 0)

            Tab("Settings", image: icon("TabSettings", .settings), value: AppTab.settings) {
                SettingsView()
                    .tint(.sfInk)
            }
        }
    }

    private func icon(_ name: String, _ tab: AppTab) -> String {
        appState.selectedTab == tab ? name + "On" : name
    }

    @ViewBuilder
    private var activeVisitContent: some View {
        if let booking = appState.activeBooking {
            NavigationStack {
                if booking.isInstallVisit {
                    ActiveInstallView(booking: booking)
                } else {
                    ActiveVisitView(booking: booking)
                }
            }
        } else {
            NavigationStack {
                SFEmptyState(
                    title: "No visit in progress",
                    message: "Start a visit from the schedule to begin working."
                )
                .frame(maxHeight: .infinity)
                .background(Color.sfSurface100.ignoresSafeArea())
                .navigationTitle("Visit")
                .sfBrandBar()
            }
        }
    }
}
