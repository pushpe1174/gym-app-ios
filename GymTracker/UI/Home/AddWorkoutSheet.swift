import SwiftUI

struct NewWorkoutRequest: Equatable {
    let splitID: UUID
    let name: String
    let position: Int
    let restBetweenSetsSec: Int
    let restBetweenExercisesSec: Int
}

struct AddWorkoutSheet: View {
    let splits: [SplitOption]
    let onCreate: (NewWorkoutRequest) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var splitID: UUID
    @State private var position: Int
    @State private var restBetweenSets = WorkoutLogic.defaultRestBetweenSetsSeconds
    @State private var restBetweenExercises = WorkoutLogic.defaultRestBetweenExercisesSeconds
    @FocusState private var isNameFocused: Bool

    init(splits: [SplitOption], initialSplitID: UUID, onCreate: @escaping (NewWorkoutRequest) -> Void) {
        self.splits = splits
        self.onCreate = onCreate
        _splitID = State(initialValue: initialSplitID)
        _position = State(initialValue: (splits.first { $0.id == initialSplitID }?.dayCount ?? 0) + 1)
    }

    private var maxPosition: Int {
        (splits.first { $0.id == splitID }?.dayCount ?? 0) + 1
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Workout name, e.g. Legs", text: $name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .focused($isNameFocused)
                        .onSubmit(create)
                }

                Section {
                    if splits.count > 1 {
                        Picker("Split", selection: $splitID) {
                            ForEach(splits) { split in
                                Text(split.name).tag(split.id)
                            }
                        }
                    }
                    Stepper(value: $position, in: 1...maxPosition) {
                        LabeledContent("Position", value: "\(position) of \(maxPosition)")
                    }
                }

                Section("Rest") {
                    RestStepper(title: "Between sets", seconds: $restBetweenSets)
                    RestStepper(title: "Between exercises", seconds: $restBetweenExercises)
                }
            }
            .navigationTitle("New Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: create)
                        .disabled(name.trimmed.isEmpty)
                }
            }
            .onChange(of: splitID) {
                position = maxPosition
            }
            .onAppear { isNameFocused = true }
        }
        .presentationDetents([.fraction(0.62), .large])
        .presentationDragIndicator(.visible)
    }

    private func create() {
        let trimmed = name.trimmed
        guard !trimmed.isEmpty else { return }
        onCreate(
            NewWorkoutRequest(
                splitID: splitID,
                name: trimmed,
                position: min(max(position, 1), maxPosition),
                restBetweenSetsSec: restBetweenSets,
                restBetweenExercisesSec: restBetweenExercises
            )
        )
    }
}

struct RestStepper: View {
    let title: String
    @Binding var seconds: Int

    var body: some View {
        Stepper(
            value: $seconds,
            in: WorkoutLogic.minRestSeconds...WorkoutLogic.maxRestSeconds,
            step: WorkoutLogic.restStepSeconds
        ) {
            LabeledContent(title) {
                Text(WorkoutLogic.formatMinutesSeconds(seconds))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
    }
}
