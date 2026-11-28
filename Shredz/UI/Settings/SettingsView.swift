import SwiftData
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(WorkoutSession.self) private var session
    @Query(sort: \Split.createdAt) private var splits: [Split]
    @AppStorage(StorageKey.activeSplitID) private var activeSplitID = ""
    @AppStorage(StorageKey.selectedDayID) private var selectedDayID = ""
    @State private var pendingRestore: BackupPayload?
    @State private var isConfirmingRestore = false
    @State private var errorMessage = ""
    @State private var isShowingError = false
    @State private var statusMessage: String?
    @State private var successCount = 0

    var body: some View {
        VStack(spacing: 0) {
            GradientHeader {
                HeaderTitle(caption: "SHREDZ", title: "Settings")
            }
            Form {
                Section {
                    Button("Copy Data", systemImage: "doc.on.doc", action: copyData)
                        .disabled(splits.isEmpty)
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.first ?? ""
                        Task { @MainActor in prepareRestore(from: text) }
                    }
                    .buttonBorderShape(.capsule)
                    .labelStyle(.titleAndIcon)
                    .tint(GymColor.accentStrong)
                } header: {
                    Text("Backup")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Copy Data puts all your splits, workouts and exercises on the clipboard as text. Paste it back here, or into the Android app, to restore.")
                        if let statusMessage {
                            Label(statusMessage, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(GymColor.accentText)
                                .transition(.opacity)
                        }
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: Self.appVersion)
                    LabeledContent("Storage", value: "On this iPhone only")
                }
            }
            .scrollContentBackground(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(GymColor.screenBg)
        .headerNavigationStyle()
        .animation(Motion.fade, value: statusMessage)
        .sensoryFeedback(.success, trigger: successCount)
        .task(id: statusMessage) {
            guard statusMessage != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            statusMessage = nil
        }
        .alert("Replace All Data?", isPresented: $isConfirmingRestore, presenting: pendingRestore) { payload in
            Button("Cancel", role: .cancel) { pendingRestore = nil }
            Button("Replace", role: .destructive) { restore(payload) }
        } message: { payload in
            Text("This will replace ALL current data with the backup (\(Self.describe(payload))). A workout in progress will end.")
        }
        .alert("Couldn't Restore", isPresented: $isShowingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private func copyData() {
        do {
            UIPasteboard.general.string = try Backup.exportJSON(from: splits)
            statusMessage = "Copied \(splits.count) \(splits.count == 1 ? "split" : "splits") to the clipboard."
            successCount += 1
        } catch {
            show(error)
        }
    }

    private func prepareRestore(from text: String) {
        do {
            pendingRestore = try Backup.parse(text)
            isConfirmingRestore = true
        } catch {
            show(error)
        }
    }

    private func restore(_ payload: BackupPayload) {
        do {
            let result = try Backup.restore(payload, into: context)
            context.saveChanges()
            session.end()
            activeSplitID = result.oldestSplitID?.uuidString ?? ""
            selectedDayID = ""
            pendingRestore = nil
            statusMessage = "Restored \(Self.describe(payload))."
            successCount += 1
        } catch {
            context.rollback()
            show(error)
        }
    }

    private func show(_ error: Error) {
        errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        isShowingError = true
    }

    private static func describe(_ payload: BackupPayload) -> String {
        let splits = payload.splits.count
        let days = payload.splits.reduce(0) { $0 + $1.days.count }
        let exercises = payload.splits.reduce(0) { total, split in
            total + split.days.reduce(0) { $0 + $1.exercises.count }
        }
        return "\(splits) \(splits == 1 ? "split" : "splits"), \(days) \(days == 1 ? "workout" : "workouts"), \(exercises) \(exercises == 1 ? "exercise" : "exercises")"
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
