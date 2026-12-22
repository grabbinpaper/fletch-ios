import SwiftUI

// MARK: - Status Badge

/// A short state or label: ink on gray, with a colored dot when the color means something.
struct StatusBadge: View {
    let text: String
    var color: Color? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let color {
                Circle().fill(color).frame(width: 6, height: 6)
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.sfInk)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.sfSurface300)
        .clipShape(Capsule())
    }
}

// MARK: - Navigate Button

struct NavigateButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Navigate", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.subheadline)
        }
        .buttonStyle(.bordered)
        .tint(.sfInk)
    }
}

// MARK: - Offline Banner

struct OfflineBanner: View {
    var body: some View {
        HStack {
            Image(systemName: "wifi.slash")
                .font(.caption)
            Text("Offline — changes will sync when connected")
                .font(.caption)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.sfSurface300)
        .foregroundStyle(Color.sfInk)
    }
}

// MARK: - Sync Status Indicator

struct SyncStatusIndicator: View {
    let syncEngine: SyncEngine
    @State private var pendingCount = 0

    var body: some View {
        Group {
            if pendingCount > 0 {
                HStack(spacing: 2) {
                    Circle()
                        .fill(.sfWarning)
                        .frame(width: 8, height: 8)
                    Text("\(pendingCount)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Circle()
                    .fill(.sfSuccess)
                    .frame(width: 8, height: 8)
            }
        }
        .task {
            pendingCount = await syncEngine.pendingCount
        }
    }
}
