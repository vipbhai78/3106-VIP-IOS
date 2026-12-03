import SwiftUI
import CryptoKit

private struct RemotePatchCatalog: Decodable {
    let add_enabled: Bool
    let global_lock: Bool
    let sections: [RemotePatchSection]
}

private struct RemotePatchSection: Decodable, Identifiable {
    let id: Int
    let name: String
    let enabled: Bool
    let patches: [RemotePatchItem]
}

private struct RemotePatchItem: Decodable, Identifiable {
    let slot: Int
    let name: String
    let description: String
    let available: Bool
    let enabled: Bool
    let download_url: String?

    var id: Int { slot }
}

private struct RemotePatchLocalState: Codable {
    var projectID: UUID?
    var isOn: Bool
    var digest: String?
}

private struct LegacyQuickPatchSlot: Decodable {
    let id: Int
    let title: String
    let projectID: UUID?
    let isOn: Bool
}

struct QuickPatchSlotsView: View {
    @EnvironmentObject private var store: PatchProjectStore
    @State private var sections: [RemotePatchSection] = (1...3).map {
        RemotePatchSection(
            id: $0,
            name: "Section \($0)",
            enabled: true,
            patches: (1...5).map {
                RemotePatchItem(
                    slot: $0,
                    name: "Patch \($0)",
                    description: "",
                    available: false,
                    enabled: false,
                    download_url: nil
                )
            }
        )
    }
    @State private var assignments: [String: RemotePatchLocalState] = Self.loadAssignments()
    @State private var globalLock = true
    @State private var remoteSyncRunning = false
    @State private var syncMessage: String?

    private let remoteBaseURL = "https://api.panelreseller.shop"
    private static let storageKey = "vip.remotePatch.assignments.v2"

    private static func loadAssignments() -> [String: RemotePatchLocalState] {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let value = try? JSONDecoder().decode([String: RemotePatchLocalState].self, from: data) {
            return value
        }

        // Migrate the previous five-slot local state into Section 1.
        guard let legacyData = UserDefaults.standard.data(forKey: "vip.quickPatchSlots.v1"),
              let legacy = try? JSONDecoder().decode([LegacyQuickPatchSlot].self, from: legacyData) else {
            return [:]
        }
        var migrated: [String: RemotePatchLocalState] = [:]
        for slot in legacy where (1...5).contains(slot.id) {
            let digest = UserDefaults.standard.string(forKey: "vip.remotePatch.digest.\(slot.id)")
            migrated["1-\(slot.id)"] = RemotePatchLocalState(
                projectID: slot.projectID,
                isOn: slot.isOn,
                digest: digest
            )
        }
        if let data = try? JSONEncoder().encode(migrated) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        return migrated
    }

    private func saveAssignments() {
        guard let data = try? JSONEncoder().encode(assignments) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    private func key(sectionID: Int, slot: Int) -> String {
        "\(sectionID)-\(slot)"
    }

    private func sectionAccent(_ id: Int) -> Color {
        switch id {
        case 1: return Color(red: 0.78, green: 0.60, blue: 1.0)
        case 2: return Color(red: 0.62, green: 0.72, blue: 1.0)
        default: return Color(red: 0.84, green: 0.66, blue: 0.94)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("PATCH SECTIONS")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("3 SECTIONS · 15 SLOTS")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ForEach(sections) { section in
                NavigationLink {
                    RemotePatchSectionDetailView(
                        section: section,
                        assignments: $assignments,
                        saveAssignments: saveAssignments,
                        stateKey: key,
                        store: store
                    )
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.stack.3d.up.fill")
                            .font(.title3)
                            .foregroundStyle(Color(red: 0.78, green: 0.48, blue: 1.0))
                            .frame(width: 48, height: 48)
                            .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(sectionAccent(section.id))
                                .lineLimit(1)
                            Text(section.enabled
                                 ? "\(section.patches.filter { $0.available && $0.enabled }.count) patches available"
                                 : "Temporarily unavailable")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.66))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        if !section.enabled {
                            Text("OFF")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("ONLINE")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.green.opacity(0.9))
                        }

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(remoteSyncRunning && sections.isEmpty)
            }

            if let syncMessage {
                Text(syncMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(red: 0.075, green: 0.085, blue: 0.15))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.purple.opacity(0.32), lineWidth: 1)
        )
        .task { await syncRemotePatches() }
    }

    @MainActor
    private func syncRemotePatches() async {
        guard !remoteSyncRunning else { return }
        remoteSyncRunning = true
        defer { remoteSyncRunning = false }

        do {
            guard let catalogURL = URL(string: remoteBaseURL + "/v1/patches") else { return }
            var request = URLRequest(url: catalogURL)
            request.timeoutInterval = 20
            let (catalogData, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                syncMessage = "Unable to refresh online patches."
                return
            }
            let catalog = try JSONDecoder().decode(RemotePatchCatalog.self, from: catalogData)
            sections = catalog.sections.sorted { $0.id < $1.id }
            globalLock = catalog.global_lock
            syncMessage = nil

            for section in catalog.sections {
                for remote in section.patches where remote.available && remote.enabled {
                    guard let path = remote.download_url,
                          let baseURL = URL(string: remoteBaseURL),
                          let downloadURL = URL(string: path, relativeTo: baseURL)?.absoluteURL,
                          downloadURL.scheme == baseURL.scheme,
                          downloadURL.host == baseURL.host,
                          downloadURL.path.hasPrefix("/v1/patches/") else { continue }

                    var downloadRequest = URLRequest(url: downloadURL)
                    downloadRequest.timeoutInterval = 45
                    let (data, downloadResponse) = try await URLSession.shared.data(for: downloadRequest)
                    guard (downloadResponse as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { continue }

                    let stateKey = key(sectionID: section.id, slot: remote.slot)
                    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    let currentState = assignments[stateKey]
                    if currentState?.digest == digest,
                       let projectID = currentState?.projectID,
                       store.items.contains(where: { $0.id == projectID }) {
                        continue
                    }

                    let packageID = try? PatchPackageCodec.inspect(data).packageID
                    let before = Set(store.items.map(\.id))
                    guard store.importPackage(data: data) else { continue }
                    while store.isBusy {
                        try await Task.sleep(nanoseconds: 250_000_000)
                    }
                    store.reload()

                    // Imports may update an existing package instead of creating a new
                    // library item. Resolve by the package's stable ID first; only use
                    // the newly-added item fallback for older package formats.
                    let imported = packageID.flatMap { id in
                        store.items.first(where: { $0.id == id && !$0.isLocked })
                    } ?? store.items.first(where: {
                        !before.contains($0.id) && $0.project?.name == remote.name && !$0.isLocked
                    }) ?? store.items.first(where: {
                        !before.contains($0.id) && !$0.isLocked
                    })

                    if let imported {
                        if let oldID = currentState?.projectID, oldID != imported.id,
                           let oldItem = store.items.first(where: { $0.id == oldID }) {
                            _ = store.deleteRemoteManagedItem(oldItem)
                        }
                        assignments[stateKey] = RemotePatchLocalState(
                            projectID: imported.id,
                            isOn: currentState?.projectID == imported.id ? (currentState?.isOn ?? false) : false,
                            digest: digest
                        )
                        saveAssignments()
                    }
                }
            }

            // Remove locally managed projects whose remote slot was deleted.
            for section in catalog.sections {
                for remote in section.patches where !remote.available {
                    let stateKey = key(sectionID: section.id, slot: remote.slot)
                    if let projectID = assignments[stateKey]?.projectID,
                       let item = store.items.first(where: { $0.id == projectID }) {
                        _ = store.deleteRemoteManagedItem(item)
                    }
                    assignments.removeValue(forKey: stateKey)
                }
            }
            saveAssignments()
            store.reload()
        } catch {
            syncMessage = "Using the last synced patch information."
        }
    }
}

private struct RemotePatchSectionDetailView: View {
    let section: RemotePatchSection
    @Binding var assignments: [String: RemotePatchLocalState]
    let saveAssignments: () -> Void
    let stateKey: (Int, Int) -> String
    @ObservedObject var store: PatchProjectStore

    @State private var workingKey: String?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VexoraBrandAnimationView()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 154)
                    .padding(.horizontal, 2)
                    .padding(.bottom, 2)

                HStack(spacing: 12) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.title2)
                        .foregroundStyle(Color(red: 0.78, green: 0.48, blue: 1.0))
                        .frame(width: 54, height: 54)
                        .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(section.name)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(sectionAccent(section.id))
                        Text(section.enabled ? "\(section.patches.filter { $0.available && $0.enabled }.count) patches available" : "Temporarily unavailable")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer()
                    Text(section.enabled ? "ONLINE" : "OFF")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(section.enabled ? Color.green : Color.secondary)
                }
                .padding(14)
                .background(Color(red: 0.075, green: 0.085, blue: 0.15), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.purple.opacity(0.32), lineWidth: 1))

                VStack(spacing: 10) {
                    ForEach(section.patches) { patch in
                        patchRow(patch)
                    }
                }
                .padding(12)
                .background(Color(red: 0.075, green: 0.085, blue: 0.15), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.purple.opacity(0.32), lineWidth: 1))

                if let message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(Color.black)
        .navigationTitle(section.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(section.name)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func sectionAccent(_ id: Int) -> Color {
        switch id {
        case 1: return Color(red: 0.78, green: 0.60, blue: 1.0)
        case 2: return Color(red: 0.62, green: 0.72, blue: 1.0)
        default: return Color(red: 0.84, green: 0.66, blue: 0.94)
        }
    }

    @ViewBuilder
    private func patchRow(_ patch: RemotePatchItem) -> some View {
        let stateKey = stateKey(section.id, patch.slot)
        let localState = assignments[stateKey]
        let selected = localState?.projectID.flatMap { id in store.items.first(where: { $0.id == id }) }
        let isAvailable = section.enabled && patch.available && patch.enabled

        HStack(spacing: 10) {
            Image(systemName: "gamecontroller.fill")
                .font(.title3)
                .foregroundStyle(Color(red: 0.78, green: 0.48, blue: 1.0))
                .frame(width: 42, height: 42)
                .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))

            VStack(alignment: .leading, spacing: 4) {
                Text(patch.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !patch.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(patch.description)
                        .font(.caption)
                        .foregroundStyle(Color(red: 0.72, green: 0.66, blue: 0.98))
                        .fixedSize(horizontal: false, vertical: true)
                } else if !patch.available {
                    Text("Not available")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if !section.enabled || !patch.enabled {
                    Text("Temporarily unavailable")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            if workingKey == stateKey {
                ProgressView().tint(.purple)
            } else {
                Toggle(patch.name, isOn: Binding(
                    get: { assignments[stateKey]?.isOn ?? false },
                    set: { setEnabled($0, patch: patch, key: stateKey) }
                ))
                .labelsHidden()
                .tint(.green)
                .disabled(!isAvailable || selected?.project == nil || store.isBusy)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }

    private func setEnabled(_ enabled: Bool, patch: RemotePatchItem, key: String) {
        guard workingKey == nil,
              let projectID = assignments[key]?.projectID,
              let item = store.items.first(where: { $0.id == projectID }),
              let project = item.project,
              !item.isLocked else {
            message = "This patch is not ready yet. Please try again after it syncs."
            return
        }

        workingKey = key
        Task.detached(priority: .userInitiated) {
            do {
                if enabled {
                    let currentProject = item.summary.schemaVersion >= 2 && item.canInspectContents
                        ? try PatchProjectLibrary.synchronizeWorkspace(item: item)
                        : project
                    _ = try DevicePatchService.apply(project: currentProject)
                } else {
                    guard let receipt = DevicePatchService.latestReceipt(projectID: projectID) else {
                        throw PatchPackageError.restoreFailed
                    }
                    let inspection = try DevicePatchService.inspectRestore(receipt: receipt)
                    guard inspection.changedTargets.isEmpty else {
                        throw PatchPackageError.restoreTargetsChanged(inspection.changedTargets.map(\.displayPath))
                    }
                    try DevicePatchService.restore(receipt: receipt)
                }
                await MainActor.run {
                    assignments[key] = RemotePatchLocalState(
                        projectID: projectID,
                        isOn: enabled,
                        digest: assignments[key]?.digest
                    )
                    saveAssignments()
                    workingKey = nil
                    store.reload()
                }
            } catch {
                await MainActor.run {
                    workingKey = nil
                    var state = assignments[key] ?? RemotePatchLocalState(projectID: projectID, isOn: false, digest: nil)
                    state.isOn = !enabled
                    assignments[key] = state
                    message = error.localizedDescription
                }
            }
        }
    }
}
