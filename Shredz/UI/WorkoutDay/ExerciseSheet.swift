import SwiftUI

struct ExerciseSheet: View {
    let dayName: String
    let isEditing: Bool
    let onSave: (ExerciseDraft.Output) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: ExerciseDraft
    @State private var weightText: String
    @State private var setWeightTexts: [String]
    @State private var nameTouched = false
    @State private var repsTouched = false
    @FocusState private var focusedField: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field: Hashable {
        case name, minReps, maxReps, weight
        case setWeight(Int)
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
        _weightText = State(initialValue: Self.text(for: draft.weight))
        _setWeightTexts = State(initialValue: draft.variesBySet ? draft.setWeights.map { Self.text(for: $0) } : [])
    }

    private static func text(for weight: Double) -> String {
        weight == 0 ? "" : WorkoutLogic.formatWeight(weight)
    }

    private static func parse(_ text: String) -> Double? {
        text.trimmed.isEmpty ? 0 : WorkoutLogic.parseWeight(text)
    }

    private var parsedWeight: Double? {
        Self.parse(weightText)
    }

    /// Per-set loads, or nil if any field is invalid.
    private var parsedSetWeights: [Double]? {
        let values = setWeightTexts.map { Self.parse($0) }
        return values.contains(nil) ? nil : values.compactMap { $0 }
    }

    private var hasWeightError: Bool {
        draft.variesBySet ? parsedSetWeights == nil : parsedWeight == nil
    }

    private var output: ExerciseDraft.Output? {
        var candidate = draft
        if draft.variesBySet {
            guard let parsedSetWeights else { return nil }
            candidate.setWeights = parsedSetWeights
        } else {
            guard let parsedWeight else { return nil }
            candidate.weight = parsedWeight
        }
        return candidate.output
    }

    /// Keeps one text field per set, copying the last set's load into newly added sets.
    private func resizeSetWeightTexts(to count: Int) {
        let fill = setWeightTexts.last ?? weightText
        if setWeightTexts.count > count {
            setWeightTexts.removeLast(setWeightTexts.count - count)
        } else if setWeightTexts.count < count {
            setWeightTexts += Array(repeating: fill, count: count - setWeightTexts.count)
        }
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
                    Stepper(value: $draft.sets.animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion)), in: WorkoutLogic.minSets...WorkoutLogic.maxSets) {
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
                    Picker("Unit", selection: $draft.unit) {
                        ForEach(WeightUnit.allCases) { unit in
                            Text(unit.rawValue).tag(unit)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle(
                        "Different weight each set",
                        isOn: $draft.variesBySet.animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion))
                    )
                    .sensoryFeedback(.selection, trigger: draft.variesBySet)
                    if draft.variesBySet {
                        ForEach(setWeightTexts.indices, id: \.self) { index in
                            LabeledContent("Set \(index + 1)") {
                                SetWeightField(text: $setWeightTexts[index], unit: draft.unit)
                                    .focused($focusedField, equals: .setWeight(index))
                                    .accessibilityLabel("Set \(index + 1) weight")
                            }
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        }
                    } else {
                        LabeledContent("All sets") {
                            SetWeightField(text: $weightText, unit: draft.unit)
                                .focused($focusedField, equals: .weight)
                                .accessibilityLabel("Weight")
                        }
                        .transition(.opacity)
                    }
                } header: {
                    Text("Working load")
                } footer: {
                    if hasWeightError {
                        Text("Weight must be 0 or more").foregroundStyle(.red)
                    }
                }
                .onChange(of: draft.variesBySet) { _, varies in
                    if varies {
                        setWeightTexts = Array(repeating: weightText, count: draft.sets)
                    } else {
                        weightText = setWeightTexts.first ?? weightText
                        setWeightTexts = []
                    }
                }
                .onChange(of: draft.sets) { _, sets in
                    if draft.variesBySet { resizeSetWeightTexts(to: sets) }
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

private struct SetWeightField: View {
    @Binding var text: String
    let unit: WeightUnit

    var body: some View {
        HStack(spacing: 6) {
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 72)
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(unit.label)
                .foregroundStyle(.secondary)
                .contentTransition(.interpolate)
                .animation(Motion.fade, value: unit)
        }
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
