import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(Router.self) private var router
    @Environment(WorkoutSession.self) private var session
    @Query(sort: \Split.createdAt) private var splits: [Split]
    @AppStorage(StorageKey.activeSplitID) private var activeSplitID = ""
    @AppStorage(StorageKey.selectedDayID) private var selectedDayID = ""
    @State private var isAddingWorkout = false
    @State private var isNamingSplit = false
    @State private var newSplitName = ""

    var body: some View {
        let activeSplit = splits.first { $0.uuid.uuidString == activeSplitID } ?? splits.first
        let days = activeSplit?.orderedDays ?? []
        let selectedDay = days.first { $0.uuid.uuidString == selectedDayID } ?? days.first

        VStack(spacing: 0) {
            GradientHeader {
                HeaderTitle(caption: "ACTIVE SPLIT", title: activeSplit?.name ?? "Shredz")
            }

            if activeSplit == nil {
                EmptySplitsView(onCreateSplit: beginNewSplit)
            } else if days.isEmpty {
                EmptyDaysView(onAddWorkout: { isAddingWorkout = true })
            } else {
                DayList(
                    days: days,
                    selectedDay: selectedDay,
                    onSelect: { selectedDayID = $0.uuidString },
                    onOpen: { router.push(.workoutDay($0)) },
                    onAddWorkout: { isAddingWorkout = true }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(GymColor.screenBg)
        .safeAreaInset(edge: .bottom) {
            if let selectedDay {
                Button { startWorkout(selectedDay) } label: {
                    FullWidthLabel(
                        title: session.isActive ? "Back to Workout" : "Start \(selectedDay.name)",
                        systemImage: "play.fill"
                    )
                }
                .primaryActionStyle()
                .disabled(!session.isActive && selectedDay.orderedExercises.isEmpty)
                .bottomActionBar()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SplitMenu(
                    splits: splits.map { SplitOption(id: $0.uuid, name: $0.name) },
                    activeSplitID: $activeSplitID,
                    onNewSplit: beginNewSplit
                )
                .headerToolbarItem()
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") {
                    router.push(.settings)
                }
                .headerToolbarItem()
            }
        }
        .headerNavigationStyle()
        #if DEBUG
        .task { if DebugSampleData.requestedScreen == "addWorkout" { isAddingWorkout = true } }
        #endif
        .onChange(of: activeSplit?.uuid, initial: true) { _, resolvedID in
            let value = resolvedID?.uuidString ?? ""
            if activeSplitID != value { activeSplitID = value }
        }
        .sheet(isPresented: $isAddingWorkout) {
            if let activeSplit {
                AddWorkoutSheet(
                    splits: splits.map { SplitOption(id: $0.uuid, name: $0.name, dayCount: $0.orderedDays.count) },
                    initialSplitID: activeSplit.uuid,
                    onCreate: createWorkoutDay
                )
            }
        }
        .alert("New Split", isPresented: $isNamingSplit) {
            TextField("Name", text: $newSplitName)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) {}
            Button("Create", action: createSplit)
                .disabled(newSplitName.trimmed.isEmpty)
        } message: {
            Text("For example “Push Pull Legs”.")
        }
    }

    private func beginNewSplit() {
        newSplitName = ""
        isNamingSplit = true
    }

    private func createSplit() {
        let name = newSplitName.trimmed
        guard !name.isEmpty else { return }
        let split = Split(name: name)
        context.insert(split)
        context.saveChanges()
        activeSplitID = split.uuid.uuidString
        selectedDayID = ""
    }

    private func createWorkoutDay(_ request: NewWorkoutRequest) {
        guard let split = splits.first(where: { $0.uuid == request.splitID }) else { return }
        let day = split.insertDay(
            named: request.name,
            atPosition: request.position,
            restBetweenSetsSec: request.restBetweenSetsSec,
            restBetweenExercisesSec: request.restBetweenExercisesSec,
            in: context
        )
        context.saveChanges()
        activeSplitID = split.uuid.uuidString
        selectedDayID = day.uuid.uuidString
        isAddingWorkout = false
        router.push(.workoutDay(day.uuid))
    }

    private func startWorkout(_ day: WorkoutDay?) {
        if session.isActive {
            router.showActiveWorkout()
            return
        }
        guard let day, !day.orderedExercises.isEmpty else { return }
        session.start(day: day)
        router.showActiveWorkout()
    }
}

struct SplitOption: Identifiable, Equatable {
    let id: UUID
    let name: String
    var dayCount = 0
}

private struct SplitMenu: View {
    let splits: [SplitOption]
    @Binding var activeSplitID: String
    let onNewSplit: () -> Void

    var body: some View {
        Menu("Change Split", systemImage: "square.stack.3d.up") {
            if !splits.isEmpty {
                Picker("Active Split", selection: $activeSplitID) {
                    ForEach(splits) { split in
                        Text(split.name).tag(split.id.uuidString)
                    }
                }
                Divider()
            }
            Button("New Split…", systemImage: "plus", action: onNewSplit)
        }
    }
}

private struct EmptySplitsView: View {
    let onCreateSplit: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No Split Yet", systemImage: "dumbbell")
        } description: {
            Text("Create a split, like Push Pull Legs, to start organizing your workouts.")
        } actions: {
            Button(action: onCreateSplit) {
                Label("Create Split", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 8)
            }
            .primaryActionStyle()
        }
    }
}

private struct EmptyDaysView: View {
    let onAddWorkout: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No Workouts Yet", systemImage: "list.bullet.rectangle")
        } description: {
            Text("Add your first workout day to this split.")
        } actions: {
            Button(action: onAddWorkout) {
                Label("Add Workout", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 8)
            }
            .secondaryActionStyle()
        }
    }
}

private struct DayList: View {
    let days: [WorkoutDay]
    let selectedDay: WorkoutDay?
    let onSelect: (UUID) -> Void
    let onOpen: (UUID) -> Void
    let onAddWorkout: () -> Void

    var body: some View {
        List {
            if let selectedDay {
                SelectedDayCard(
                    name: selectedDay.name,
                    exerciseCount: selectedDay.orderedExercises.count,
                    totalSets: selectedDay.totalTargetSets,
                    completedSets: selectedDay.orderedExercises.reduce(0) { $0 + $1.completedSets },
                    restSeconds: selectedDay.restBetweenSetsSec
                )
                .cardRowStyle()
            }

            Section {
                ForEach(days.enumerated(), id: \.element.uuid) { index, day in
                    HomeDayRow(
                        number: index + 1,
                        name: day.name,
                        summary: WorkoutLogic.daySummary(
                            exerciseCount: day.orderedExercises.count,
                            totalSets: day.totalTargetSets
                        ),
                        progress: day.totalTargetSets > 0
                            ? Double(day.orderedExercises.reduce(0) { $0 + $1.completedSets }) / Double(day.totalTargetSets)
                            : 0,
                        isSelected: day.uuid == selectedDay?.uuid,
                        onSelect: { onSelect(day.uuid) },
                        onOpen: { onOpen(day.uuid) }
                    )
                }
            } header: {
                SectionLabel(text: "WORKOUTS · \(days.count)")
            }
            .cardRowStyle()

            AddRowButton(title: "Add Workout", action: onAddWorkout)
                .cardRowStyle()
        }
        .listStyle(.plain)
        .listSectionSpacing(4)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 8, for: .scrollContent)
        .contentMargins(.bottom, 16, for: .scrollContent)
    }
}

private struct HomeDayRow: View {
    let number: Int
    let name: String
    let summary: String
    let progress: Double
    let isSelected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSelect) {
                HStack(spacing: 14) {
                    NumberBadge(number: number, isHighlighted: isSelected)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.headline)
                            .foregroundStyle(GymColor.textPrimary)
                            .lineLimit(2)
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(GymColor.textSecondary)
                            .lineLimit(1)
                        // Only shown mid-workout, so finished or untouched days stay clean.
                        if progress > 0 {
                            GymProgressBar(value: progress, height: 4)
                                .padding(.top, 6)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .sensoryFeedback(.selection, trigger: isSelected)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityHint("Selects this workout")

            Button(action: onOpen) {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GymColor.textSecondary)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 6)
            .accessibilityLabel("Edit \(name)")
        }
        .frame(minHeight: 64)
        .surfaceCard()
        .overlay {
            RoundedRectangle(cornerRadius: Spacing.cardRadius, style: .continuous)
                .strokeBorder(GymColor.accent, lineWidth: isSelected ? 1.5 : 0)
        }
        .contextMenu {
            Button("Edit Workout", systemImage: "pencil", action: onOpen)
        }
        .animation(Motion.spring(Motion.snappy, reduceMotion: reduceMotion), value: isSelected)
    }
}

/// Summary of the day that the bottom button will start, with Strava-style stats.
private struct SelectedDayCard: View {
    let name: String
    let exerciseCount: Int
    let totalSets: Int
    let completedSets: Int
    let restSeconds: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: WorkoutLogic.daySymbol(for: name))
                    .font(.headline)
                    .foregroundStyle(GymColor.onAccent)
                    .frame(width: 36, height: 36)
                    .background(GymColor.accent, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("UP NEXT")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(GymColor.accentText)
                    Text(name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(GymColor.textPrimary)
                        .lineLimit(2)
                }
            }

            HStack(spacing: 0) {
                StatItem(title: "EXERCISES", value: "\(exerciseCount)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                StatItem(title: "SETS", value: "\(totalSets)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                StatItem(title: "REST", value: WorkoutLogic.formatMinutesSeconds(restSeconds))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if completedSets > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    GymProgressBar(value: Double(completedSets) / Double(max(totalSets, 1)))
                    Text("\(completedSets) of \(totalSets) sets done")
                        .font(.caption)
                        .foregroundStyle(GymColor.textSecondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(cornerRadius: 22)
        .padding(.bottom, 8)
        .accessibilityElement(children: .combine)
    }
}

struct NumberBadge: View {
    let number: Int
    var isHighlighted = false

    var body: some View {
        Text(WorkoutLogic.twoDigit(number))
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(isHighlighted ? GymColor.onAccent : GymColor.textPrimary)
            .frame(width: 36, height: 36)
            .background(isHighlighted ? GymColor.accent : GymColor.numberCircle, in: Circle())
    }
}

extension View {
    func cardRowStyle() -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: Spacing.rowGap / 2, leading: Spacing.screenEdge, bottom: Spacing.rowGap / 2, trailing: Spacing.screenEdge))
    }
}
