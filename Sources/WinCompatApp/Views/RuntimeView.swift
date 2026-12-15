import SwiftUI
import Core

struct RuntimeView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section("Detected Wine Runtimes") {
                ForEach(appState.runtimeValidations, id: \.candidatePath) { validation in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(validation.descriptor?.version ?? validation.candidatePath)
                                .font(.headline)
                            Text(validation.resolvedPath)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(validation.reason)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            statusBadge(validation.status)
                            if validation.requiresRosetta {
                                Text("Rosetta 2")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("Graphics Backends") {
                ForEach(appState.graphicsBackends, id: \.kind) { backend in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(backend.displayName).font(.headline)
                            Text(backend.notes).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(backend.status.rawValue.capitalized)
                            .font(.caption)
                            .foregroundStyle(backend.status == .available ? .green : .secondary)
                    }
                }
            }
        }
        .navigationTitle("Runtime")
        .toolbar {
            Button {
                Task { await appState.refreshRuntimes() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
        }
    }

    private func statusBadge(_ status: RuntimeValidationStatus) -> some View {
        let color: Color = switch status {
        case .available: .green
        case .blocked, .invalid, .incompatible: .red
        case .requiresAttention: .orange
        case .missing: .secondary
        }
        return Text(status.rawValue.capitalized)
            .font(.caption2.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
    }
}
