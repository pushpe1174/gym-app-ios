import SwiftUI

struct ExerciseSheet: View {
    let dayName: String
    let isEditing: Bool
    let onSave: (ExerciseDraft.Output) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: ExerciseDraft
    @State private var weightText: String
    @State private var nameTouched = false
    @State private var repsTouched = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name, minReps, maxReps, weight
    }

    init(dayName: String, exercise: Exercise?, onSave: @escaping (ExerciseDraft.Output) -> Void) {
        self.dayName = dayName
        self.isEditing = exercise != nil
        self.onSave = onSave
        let draft: ExerciseDraft
        if let exercise {
            draft = ExerciseDraft(editing: exercise)
        } else {
            draft = ExerciseDraft()
        }
        _draft = State(initialValue: draft)
        _weightText = State(initialValue: draft.weight == 0 ? "" : WorkoutLogic.formatWeight(draft.weight))
    }

    private var parsedWeight: Double? {
        weightText.trimmed.isEmpty ? 0 : WorkoutLogic.parseWeight(weightText)
    }

    private var output: ExerciseDraft.Output? {
        guard let parsedWeight else { return nil }
        var candidate = draft
        candidate.weight = parsedWeight
        return candidate.output
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Exercise name", text: $draft.name)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .name)
                        .onSubmit { focusedField = .minReps }
                        .onChange(of: draft.name) { nameTouched = true }
                } footer: {
                    if nameTouched, let error = draft.nameError {
                        Text(error).foregroundStyle(.red)
                    }
                }

                Section {
                    Stepper(value: $draft.sets, in: WorkoutLogic.minSets...WorkoutLogic.maxSets) {
                        LabeledContent("Sets") {
                            Text("\(draft.sets)")
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    }
                    RepsRow(
                        minReps: $draft.minReps,
                        maxReps: $draft.maxReps,
                        focusedField: $focusedField,
                        minField: .minReps,
                        maxField: .maxReps
                    )
                    RepPresetRow(draft: $draft)
                } header: {
                    Text("Target")
                } footer: {
                    if repsTouched, let error = draft.repsError {
                        Text(error).foregroundStyle(.red)
                    }
                }
                .onChange(of: draft.minReps) { repsTouched = true }
                .onChange(of: draft.maxReps) { repsTouched = true }

                Section {
                    HStack(spacing: 12) {
                        TextField("0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .focused($focusedField, equals: .weight)
                            .monospacedDigit()
                        Picker("Unit", selection: $draft.unit) {
                            ForEach(WeightUnit.allCases) { unit in
                                Text(unit.rawValue).tag(unit)
                            }
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                } header: {
                    Text("Working load")
                } footer: {
                    if parsedWeight == nil {
                        Text("Weight must be 0 or more").foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Exercise" : "New Exercise")
            .navigationSubtitle(dayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Add", action: save)
                        .disabled(output == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                }
            }
            .onAppear {
                if !isEditing { focusedField = .name }
            }
        }
        .presentationDetents([.fraction(0.78), .large])
        .presentationDragIndicator(.visible)
    }

    private func save() {
        guard let output else { return }
        onSave(output)
        dismiss()
    }
}

private struct RepsRow<Field: Hashable>: View {
    @Binding var minReps: String
    @Binding var maxReps: String
    var focusedField: FocusState<Field?>.Binding
    let minField: Field
    let maxField: Field

    var body: some View {
        LabeledContent("Reps") {
            HStack(spacing: 8) {
                RepField(placeholder: ExerciseDraft.defaultMinReps, text: $minReps)
                    .focused(focusedField, equals: minField)
                    .accessibilityLabel("Minimum reps")
                Text("–").foregroundStyle(.secondary)
                RepField(placeholder: ExerciseDraft.defaultMaxReps, text: $maxReps)
                    .focused(focusedField, equals: maxField)
                    .accessibilityLabel("Maximum reps")
            }
        }
    }
}

private struct RepField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .frame(width: 56)
            .padding(.vertical, 6)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onChange(of: text) { _, newValue in
                let sanitized = ExerciseDraft.sanitizeRepDigits(newValue)
                if sanitized != newValue { text = sanitized }
            }
    }
}

private struct RepPresetRow: View {
    @Binding var draft: ExerciseDraft

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ExerciseDraft.repPresets) { preset in
                let isSelected = draft.isSelected(preset)
                Button {
                    draft.minReps = preset.min
                    draft.maxReps = preset.max
                } label: {
                    Text(preset.label)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? GymColor.onInk : GymColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(isSelected ? GymColor.ink : GymColor.tile, in: Capsule())
                }
                .buttonStyle(PressableButtonStyle(scale: 0.96))
                .sensoryFeedback(.selection, trigger: isSelected)
                .accessibilityLabel("\(preset.min) to \(preset.max) reps")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
