import SwiftData
import SwiftUI

struct WorkoutDayView: View {
    @Query private var days: [WorkoutDay]

    init(dayID: UUID) {
        _days = Query(filter: #Predicate<WorkoutDay> { $0.uuid == dayID })
    }

    var body: some View {
        if let day = days.first, !day.isDeleted {
            WorkoutDayContent(day: day)
        } else {
            ContentUnavailableView("Workout Not Found", systemImage: "questionmark.folder")
        }
    }
}

private enum ExerciseEditor: Identifiable {
    case add
    case edit(Exercise)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let exercise): exercise.uuid.uuidString
        }
    }
}

private struct WorkoutDayContent: View {
    let day: WorkoutDay

    @Environment(\.modelContext) private var context
    @Environment(Router.self) private var router
    @Environment(WorkoutSession.self) private var session
    @AppStorage(StorageKey.selectedDayID) private var selectedDayID = ""
    @State private var editor: ExerciseEditor?
    @State private var isRenaming = false
    @State private var renameText = ""
    @State private var isConfirmingDayDeletion = false
    @State private var isConfirmingReset = false
    @State private var exercisePendingDeletion: Exercise?
    @State private var isConfirmingExerciseDeletion = false

    var body: some View {
        let exercises = day.orderedExercises
        let dayNumber = (day.split?.orderedDays.firstIndex { $0.uuid == day.uuid } ?? day.dayOrder) + 1
        let caption = [day.split?.name.uppercased(), "DAY \(dayNumber)"].compactMap { $0 }.joined(separator: " · ")

        VStack(spacing: 0) {
            GradientHeader {
                VStack(alignment: .leading, spacing: 14) {
                    HeaderTitle(caption: caption, title: day.name)
                    HStack(spacing: 0) {
                        StatItem(title: "EXERCISES", value: "\(exercises.count)", onHeader: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        StatItem(title: "SETS", value: "\(day.totalTargetSets)", onHeader: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        StatItem(title: "REST", value: WorkoutLogic.formatMinutesSeconds(day.restBetweenSetsSec), onHeader: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            if exercises.isEmpty {
                ContentUnavailableView {
                    Label("No Exercises Yet", systemImage: "figure.strengthtraining.traditional")
                } description: {
                    Text("Add the exercises you do on this day.")
                } actions: {
                    Button { editor = .add } label: {
                        Label("Add Exercise", systemImage: "plus")
                            .font(.headline)
                            .padding(.horizontal, 8)
                    }
                    .secondaryActionStyle()
                }
            } else {
                ExerciseList(
                    exercises: exercises,
                    onEdit: { editor = .edit($0) },
                    onDelete: { exercise in
                        exercisePendingDeletion = exercise
                        isConfirmingExerciseDeletion = true
                    },
                    onMove: { source, destination in
                        day.moveExercises(fromOffsets: source, toOffset: destination)
                        context.saveChanges()
                    },
                    onAdd: { editor = .add }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(GymColor.screenBg)
        .safeAreaInset(edge: .bottom) {
            Button(action: startWorkout) {
                FullWidthLabel(title: isSessionDay ? "Back to Workout" : "Start Workout", systemImage: "play.fill")
            }
            .primaryActionStyle()
            .disabled(exercises.isEmpty)
            .bottomActionBar()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Workout Options", systemImage: "ellipsis") {
                    Button("Rename Workout", systemImage: "pencil") {
                        renameText = day.name
                        isRenaming = true
                    }
                    Button("Clear Ticked Sets", systemImage: "arrow.counterclockwise") {
                        isConfirmingReset = true
                    }
                    .disabled(!exercises.contains { $0.completedSets > 0 })
                    Divider()
                    Button("Delete Workout", systemImage: "trash", role: .destructive) {
                        isConfirmingDayDeletion = true
                    }
                }
                .headerToolbarItem()
            }
        }
        .headerNavigationStyle()
        #if DEBUG
        .task { if DebugSampleData.requestedScreen == "addExercise" { editor = .add } }
        #endif
        .sheet(item: $editor) { editor in
            switch editor {
            case .add:
                ExerciseSheet(dayName: day.name, exercise: nil) { output in
                    day.addExercise(output, in: context)
                    context.saveChanges()
                }
            case .edit(let exercise):
                ExerciseSheet(dayName: day.name, exercise: exercise) { output in
                    exercise.apply(output)
                    context.saveChanges()
                }
            }
        }
        .alert("Rename Workout", isPresented: $isRenaming) {
            TextField("Name", text: $renameText)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = renameText.trimmed
                guard !name.isEmpty else { return }
                day.name = name
                context.saveChanges()
            }
            .disabled(renameText.trimmed.isEmpty)
        }
        .confirmationDialog(
            "Delete \(day.name)?",
            isPresented: $isConfirmingDayDeletion,
            titleVisibility: .visible
        ) {
            Button("Delete Workout", role: .destructive, action: deleteDay)
        } message: {
            Text("This workout and all of its exercises will be deleted.")
        }
        .confirmationDialog(
            "Clear ticked sets?",
            isPresented: $isConfirmingReset,
            titleVisibility: .visible
        ) {
            Button("Clear Ticked Sets", role: .destructive) {
                day.resetCompletedSets()
                context.saveChanges()
            }
        } message: {
            Text("Every set in \(day.name) will be unticked.")
        }
        .confirmationDialog(
            "Delete \(exercisePendingDeletion?.name ?? "exercise")?",
            isPresented: $isConfirmingExerciseDeletion,
            titleVisibility: .visible,
            presenting: exercisePendingDeletion
        ) { exercise in
            Button("Delete Exercise", role: .destructive) {
                delete(exercise)
            }
        } message: { _ in
            Text("It will be removed from \(day.name).")
        }
    }

    private var isSessionDay: Bool {
        session.state?.dayID == day.uuid
    }

    private func startWorkout() {
        if !session.isActive {
            guard !day.orderedExercises.isEmpty else { return }
            session.start(day: day)
        }
        router.showActiveWorkout()
    }

    private func delete(_ exercise: Exercise) {
        session.exerciseWillBeDeleted(exercise.uuid)
        day.removeExercise(exercise, in: context)
        context.saveChanges()
    }

    private func deleteDay() {
        let dayID = day.uuid
        let wasSessionDay = isSessionDay
        session.dayWillBeDeleted(dayID)
        if selectedDayID == dayID.uuidString {
            selectedDayID = ""
        }
        if let split = day.split {
            split.removeDay(day, in: context)
        } else {
            context.delete(day)
        }
        context.saveChanges()
        if wasSessionDay {
            router.popToRoot()
        } else {
            router.pop()
        }
    }
}

private struct ExerciseList: View {
    let exercises: [Exercise]
    let onEdit: (Exercise) -> Void
    let onDelete: (Exercise) -> Void
    let onMove: (IndexSet, Int) -> Void
    let onAdd: () -> Void

    var body: some View {
        List {
            Section {
                ForEach(exercises) { exercise in
                    ExerciseRow(
                        name: exercise.name,
                        subtitle: WorkoutLogic.exerciseSubtitle(
                            targetSets: exercise.targetSets,
                            targetReps: exercise.targetReps
                        ),
                        loads: exercise.loadsPerSet,
                        unit: exercise.unit,
                        onTap: { onEdit(exercise) }
                    )
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash") { onDelete(exercise) }
                            .tint(.red)
                        Button("Edit", systemImage: "pencil") { onEdit(exercise) }
                            .tint(GymColor.ink)
                    }
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { onEdit(exercise) }
                        Button("Delete", systemImage: "trash", role: .destructive) { onDelete(exercise) }
                    }
                }
                .onMove(perform: onMove)
            } header: {
                SectionLabel(text: "EXERCISES · \(exercises.count)")
            }
            .cardRowStyle()

            Section {
                AddRowButton(title: "Add Exercise", action: onAdd)
                    .moveDisabled(true)
            } footer: {
                Text("Hold to reorder · swipe left to edit or delete")
                    .font(.caption)
                    .foregroundStyle(GymColor.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
            }
            .cardRowStyle()
        }
        .listStyle(.plain)
        .listSectionSpacing(0)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 8, for: .scrollContent)
        .contentMargins(.bottom, 16, for: .scrollContent)
        .sensoryFeedback(.selection, trigger: exercises.map(\.uuid))
    }
}

private struct ExerciseRow: View {
    let name: String
    let subtitle: String
    let loads: [Double]
    let unit: WeightUnit
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "line.3.horizontal")
                    .font(.body)
                    .foregroundStyle(GymColor.textSecondary.opacity(0.6))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.headline)
                        .foregroundStyle(GymColor.textPrimary)
                        .lineLimit(2)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(GymColor.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let lightest = loads.min(), let heaviest = loads.max(), lightest != heaviest {
                    // Varying loads show as a range, e.g. "5–10 kg".
                    Text("\(WorkoutLogic.formatWeight(lightest))–\(WorkoutLogic.formatWeight(heaviest)) \(unit.label)")
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(GymColor.textPrimary)
                        .lineLimit(1)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else {
                    WeightText(value: loads.first ?? 0, unit: unit)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .animation(Motion.fade, value: loads)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 62)
            .surfaceCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHint("Opens the exercise editor")
    }
}
