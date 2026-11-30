import SwiftUI
import CryptoKit

/// Five independent shortcuts into the existing patch project library.
/// Each slot stores only a project ID and a display name; package data remains
/// in PatchProjectLibrary, so importing another package never replaces a slot's file.
private struct QuickPatchSlot: Codable, Identifiable {
    var id: Int
    var title: String
    var projectID: UUID?
    var isOn: Bool
}

struct QuickPatchSlotsView: View {
    @EnvironmentObject private var store: PatchProjectStore
    @State private var slots: [QuickPatchSlot] = Self.loadSlots()
    @State private var editingSlot: Int?
    @State private var editedName = ""
    @State private var workingSlot: Int?
    @State private var message: String?
    @State private var showImporter = false
    @State private var importingSlot: Int?
    @State private var previousProjectIDs = Set<UUID>()
    @State private var remoteSyncRunning = false
    @State private var remoteImportName: String?
    @State private var remoteImportSlot: Int?
    @State private var globalLock = false

    private struct RemotePatchCatalog: Decodable {
        let add_enabled: Bool
        let global_lock: Bool
        let patches: [RemotePatch]
    }
    private struct RemotePatch: Decodable {
        let slot: Int
        let name: String
        let enabled: Bool
        let download_url: String
    }
    private let remoteBaseURL = "https://api.panelreseller.shop"

    private static let storageKey = "vip.quickPatchSlots.v1"

    private static func loadSlots() -> [QuickPatchSlot] {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([QuickPatchSlot].self, from: data),
           saved.count == 5 {
            return saved
        }
        return (1...5).map {
            QuickPatchSlot(id: $0, title: "Patch \($0)", projectID: nil, isOn: false)
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(slots) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("QUICK PATCHES")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("5 SLOTS")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ForEach(slots.indices, id: \.self) { index in
                slotRow(index)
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
        .alert("Rename slot", isPresented: Binding(
            get: { editingSlot != nil },
            set: { if !$0 { editingSlot = nil } }
        )) {
            TextField("Slot name", text: $editedName)
            Button("Save") {
                if let index = editingSlot {
                    let trimmed = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { slots[index].title = trimmed }
                    save()
                }
                editingSlot = nil
            }
            Button("Cancel", role: .cancel) { editingSlot = nil }
        }
        .alert("Quick Patch", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            guard let index = importingSlot else { return }
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                previousProjectIDs = Set(store.items.map(\.id))
                store.importPackage(at: url)
                importingSlot = index
            case .failure(let error):
                message = error.localizedDescription
                importingSlot = nil
            }
        }
        .onChange(of: store.isBusy) { busy in
            guard !busy else { return }
            store.reload()
            if let index = importingSlot {
                if let imported = store.items.first(where: { !previousProjectIDs.contains($0.id) && !$0.isLocked }) {
                    slots[index].projectID = imported.id
                    slots[index].isOn = false
                    save()
                }
                importingSlot = nil
            }
            if let remoteSlot = remoteImportSlot, let remoteName = remoteImportName {
                if let imported = store.items.first(where: { $0.project?.name == remoteName && !$0.isLocked }) {
                    slots[remoteSlot - 1].projectID = imported.id
                    slots[remoteSlot - 1].title = remoteName
                    slots[remoteSlot - 1].isOn = false
                    save()
                }
                remoteImportSlot = nil
                remoteImportName = nil
            }
        }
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
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return }
            let catalog = try JSONDecoder().decode(RemotePatchCatalog.self, from: catalogData)
            globalLock = catalog.global_lock

            // A missing/disabled server slot means the admin removed or disabled it.
            // Remove the corresponding locally managed package and restore its default label.
            let activeRemoteSlots = Set(catalog.patches.filter { $0.enabled }.map(\.slot))
            for slotNumber in 1...5 where !activeRemoteSlots.contains(slotNumber) {
                let index = slotNumber - 1
                if UserDefaults.standard.bool(forKey: "vip.remotePatch.managed.\(slotNumber)")
                    || UserDefaults.standard.string(forKey: "vip.remotePatch.digest.\(slotNumber)") != nil {
                    if let oldID = slots[index].projectID,
                       let oldItem = store.items.first(where: { $0.id == oldID }) {
                        _ = store.deleteRemoteManagedItem(oldItem)
                    }
                    slots[index] = QuickPatchSlot(id: slotNumber, title: "Patch \(slotNumber)", projectID: nil, isOn: false)
                    UserDefaults.standard.removeObject(forKey: "vip.remotePatch.digest.\(slotNumber)")
                    UserDefaults.standard.set(false, forKey: "vip.remotePatch.managed.\(slotNumber)")
                }
            }
            save()
            for remote in catalog.patches where remote.enabled && (1...5).contains(remote.slot) {
                guard let baseURL = URL(string: remoteBaseURL),
                      let downloadURL = URL(string: remote.download_url, relativeTo: baseURL)?.absoluteURL,
                      downloadURL.scheme == baseURL.scheme,
                      downloadURL.host == baseURL.host,
                      downloadURL.path.hasPrefix("/v1/patches/") else { continue }
                var downloadRequest = URLRequest(url: downloadURL)
                downloadRequest.timeoutInterval = 45
                let (data, downloadResponse) = try await URLSession.shared.data(for: downloadRequest)
                guard (downloadResponse as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { continue }
                let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                let digestKey = "vip.remotePatch.digest.\(remote.slot)"
                if UserDefaults.standard.string(forKey: digestKey) == digest,
                   let currentID = slots[remote.slot - 1].projectID,
                   store.items.contains(where: { $0.id == currentID }) {
                    slots[remote.slot - 1].title = remote.name
                    UserDefaults.standard.set(true, forKey: "vip.remotePatch.managed.\(remote.slot)")
                    save()
                    continue
                }
                let before = Set(store.items.map(\.id))
                remoteImportSlot = remote.slot
                remoteImportName = remote.name
                guard store.importPackage(data: data) else {
                    remoteImportSlot = nil
                    remoteImportName = nil
                    continue
                }
                while store.isBusy { try await Task.sleep(nanoseconds: 300_000_000) }
                store.reload()
                if let imported = store.items.first(where: {
                    !before.contains($0.id) && $0.project?.name == remote.name && !$0.isLocked
                }) ?? store.items.first(where: { !before.contains($0.id) && !$0.isLocked }) ??
                    store.items.first(where: { $0.project?.name == remote.name && !$0.isLocked }) {
                    let slotIndex = remote.slot - 1
                    let previousID = slots[slotIndex].projectID
                    if let previousID, previousID != imported.id,
                       let previousItem = store.items.first(where: { $0.id == previousID }) {
                        _ = store.deleteRemoteManagedItem(previousItem)
                    }
                    slots[slotIndex].projectID = imported.id
                    slots[slotIndex].title = remote.name
                    slots[slotIndex].isOn = false
                    UserDefaults.standard.set(digest, forKey: digestKey)
                    UserDefaults.standard.set(true, forKey: "vip.remotePatch.managed.\(remote.slot)")
                    save()
                }
                remoteImportSlot = nil
                remoteImportName = nil
            }
        } catch {
            // Keep the existing local patch slots usable when the network is unavailable.
        }
    }

    @ViewBuilder
    private func slotRow(_ index: Int) -> some View {
        let slot = slots[index]
        let selected = store.items.first(where: { $0.id == slot.projectID })
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(slot.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !globalLock {
                        Button {
                            editedName = slot.title
                            editingSlot = index
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Rename \\(slot.title)")
                    }
                }

                if globalLock {
                    Text(selected?.project?.name ?? slot.title)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                } else {
                    Menu {
                    Button {
                        importingSlot = index
                        showImporter = true
                    } label: {
                        Label("Import project file…", systemImage: "square.and.arrow.down")
                    }
                    if store.items.isEmpty {
                        Text("Import a project using the + button first")
                    }
                    ForEach(store.items) { item in
                        Button {
                            guard !item.isLocked else {
                                message = "Unlock this project before assigning it to a slot."
                                return
                            }
                            slots[index].projectID = item.id
                            slots[index].isOn = false
                            save()
                        } label: {
                            Label(
                                item.project?.name ?? "Locked project",
                                systemImage: slots[index].projectID == item.id
                                    ? "checkmark.circle.fill" : "shippingbox"
                            )
                        }
                    }
                    if slot.projectID != nil {
                        Button("Remove project from slot", role: .destructive) {
                            slots[index].projectID = nil
                            slots[index].isOn = false
                            save()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.badge.plus")
                        Text(selected?.project?.name ?? "Choose imported project")
                            .lineLimit(1)
                    }
                    .font(.caption)
                    .foregroundStyle(Color(red: 0.78, green: 0.48, blue: 1.0))
                }
                    .disabled(workingSlot == index)
                }
            }

            Spacer(minLength: 4)

            if workingSlot == index {
                ProgressView().tint(.purple)
            } else {
                Toggle(slot.title, isOn: Binding(
                    get: { slots[index].isOn },
                    set: { newValue in setEnabled(newValue, at: index) }
                ))
                .labelsHidden()
                .tint(.green)
                .disabled(selected?.project == nil || store.isBusy)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }

    private func setEnabled(_ enabled: Bool, at index: Int) {
        guard workingSlot == nil,
              let projectID = slots[index].projectID,
              let item = store.items.first(where: { $0.id == projectID }),
              let project = item.project,
              !item.isLocked else {
            message = "Choose an unlocked project for this slot first."
            return
        }

        workingSlot = index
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
                    slots[index].isOn = enabled
                    save()
                    workingSlot = nil
                    store.reload()
                }
            } catch {
                await MainActor.run {
                    workingSlot = nil
                    slots[index].isOn = !enabled
                    message = error.localizedDescription
                }
            }
        }
    }
}
