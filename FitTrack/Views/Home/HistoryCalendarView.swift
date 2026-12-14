import SwiftUI

public struct HistoryCalendarView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public var onNavigateWorkout: () -> Void

    public enum CalendarViewMode: String, CaseIterable, Identifiable {
        case month = "Month"
        case year = "Year"
        public var id: String { rawValue }
        public var displayTitle: String { L10n.string(rawValue) }
    }

    @State private var viewMode: CalendarViewMode = .month
    @State private var viewYear: Int = Calendar.current.component(.year, from: Date())
    @State private var viewMonth: Int = Calendar.current.component(.month, from: Date()) // 1...12
    @State private var selectedDateKey: String = DateKey.format(Date())
    @State private var confirmDeleteID: String?
    @State private var editingSession: WorkoutSession?
    @State private var isNewWorkout = false
    @Namespace private var selectedDayNamespace

    private var weekdayHeaders: [String] {
        AppLocalization.isVietnamese()
            ? ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
            : ["M", "T", "W", "T", "F", "S", "S"]
    }

    private var shortMonths: [String] {
        AppLocalization.isVietnamese()
            ? ["Th1", "Th2", "Th3", "Th4", "Th5", "Th6", "Th7", "Th8", "Th9", "Th10", "Th11", "Th12"]
            : ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    }

    private var fullMonths: [String] {
        AppLocalization.isVietnamese()
            ? ["Tháng 1", "Tháng 2", "Tháng 3", "Tháng 4", "Tháng 5", "Tháng 6", "Tháng 7", "Tháng 8", "Tháng 9", "Tháng 10", "Tháng 11", "Tháng 12"]
            : ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    }

    public init(onNavigateWorkout: @escaping () -> Void) {
        self.onNavigateWorkout = onNavigateWorkout
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    private var analytics: CalendarAnalytics {
        AnalyticsEngine.computeCalendarAnalytics(
            workouts: store.appData.workouts,
            exercises: store.appData.exercises,
            weeklyWorkoutGoal: store.appData.goals.weeklyWorkouts
        )
    }

    private var selectedDayWorkouts: [WorkoutSession] {
        store.appData.workouts
            .filter { $0.date == selectedDateKey }
            .sorted { $0.startedAt > $1.startedAt }
    }

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    public var body: some View {
        let calData = analytics
        let todayKey = DateKey.format(Date())

        Group {
            if layout.usesSideBySideDashboard {
                HStack(alignment: .top, spacing: 14) {
                    calendarCard(calData: calData, todayKey: todayKey)
                        .frame(width: layout.calendarPaneWidth)

                    selectedDayPanel(calData: calData, todayKey: todayKey)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                VStack(spacing: 14) {
                    calendarCard(calData: calData, todayKey: todayKey)
                    selectedDayPanel(calData: calData, todayKey: todayKey)
                }
            }
        }
        .sheet(item: $editingSession) { session in
            WorkoutEditorSheet(session: session, isNew: isNewWorkout) { saved in
                store.saveWorkout(saved)
                selectedDateKey = saved.date
            }
        }
    }

    @ViewBuilder
    private func calendarCard(calData: CalendarAnalytics, todayKey: String) -> some View {
        VStack(spacing: layout.isCompactHeight ? 10 : 14) {
            // Header & Month/Year Switcher
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    Text(viewMode == .month ? "\(fullMonths[viewMonth - 1]) \(String(viewYear))" : "\(String(viewYear))")
                        .font(.system(size: 18, weight: .bold))
                }

                Spacer()

                Picker("Mode", selection: $viewMode) {
                    ForEach(CalendarViewMode.allCases) { mode in
                        Text(mode.displayTitle).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 130)
            }

            // Navigation buttons
            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                        stepPeriod(-1)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)

                Button("Today") {
                    let now = Date()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                        viewYear = Calendar.current.component(.year, from: now)
                        viewMonth = Calendar.current.component(.month, from: now)
                        selectedDateKey = DateKey.format(now)
                    }
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
                .buttonStyle(.liquidGlassPill)

                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                        stepPeriod(1)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)

                Spacer()
            }

            // Dual Streaks Banner
            HStack(spacing: 10) {
                streakCard(
                    icon: "flame.fill",
                    tint: AppTheme.coralOrange,
                    value: calData.activeWeekStreak == 1
                        ? L10n.format("%lld Week", calData.activeWeekStreak)
                        : L10n.format("%lld Weeks", calData.activeWeekStreak),
                    subtitle: L10n.string("Active streak")
                )
                streakCard(
                    icon: "trophy.fill",
                    tint: AppTheme.tealCyan,
                    value: calData.goalWeekStreak == 1
                        ? L10n.format("%lld Week", calData.goalWeekStreak)
                        : L10n.format("%lld Weeks", calData.goalWeekStreak),
                    subtitle: L10n.format("Goal streak (%lld/wk)", store.appData.goals.weeklyWorkouts)
                )
            }

            if viewMode == .month {
                monthGridView(calData: calData, todayKey: todayKey)
            } else {
                yearGridView(calData: calData, todayKey: todayKey)
            }
        }
        .fitTrackCard(padding: layout.isCompactHeight ? 14 : 18)
    }

    @ViewBuilder
    private func selectedDayPanel(calData: CalendarAnalytics, todayKey: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(DateKey.formatFull(selectedDateKey))
                        .font(.system(size: 16, weight: .bold))
                    Text(
                        selectedDayWorkouts.isEmpty
                            ? L10n.string("Rest day or no workout logged")
                            : L10n.format("%lld workouts logged", selectedDayWorkouts.count)
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    openAddWorkoutForSelectedDate()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppTheme.electricBlue)
                        .clipShape(Capsule())
                }
                .buttonStyle(.liquidGlassPill)
            }

            if let daySummary = calData.dayMap[selectedDateKey], !daySummary.prs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(daySummary.prs) { pr in
                            HStack(spacing: 4) {
                                Image(systemName: "trophy.fill")
                                    .font(.caption2)
                                Text("\(pr.exerciseName): \(UnitConverter.formatWeightValue(pr.weightKg, unit: wUnit)) \(wUnit.rawValue) × \(pr.reps)")
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(AppTheme.coralOrange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppTheme.coralOrange.opacity(0.12))
                            .clipShape(Capsule())
                        }
                    }
                }
            }

            if selectedDayWorkouts.isEmpty {
                VStack(spacing: 8) {
                    Text("No sessions on this date.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    if selectedDateKey == todayKey {
                        Button("Start Live Workout") {
                            onNavigateWorkout()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                ForEach(selectedDayWorkouts) { session in
                    dayWorkoutCard(session)
                }
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func streakCard(icon: String, tint: Color, value: String, subtitle: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.15))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .nativeNumeric(.subheadline, weight: .bold)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private func monthGridView(calData: CalendarAnalytics, todayKey: String) -> some View {
        let cells = buildMonthCells(year: viewYear, month: viewMonth)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        let cellHeight: CGFloat = layout.isCompactHeight ? 36 : 44

        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdayHeaders.enumerated()), id: \.offset) { _, lbl in
                    Text(lbl)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    if let iso = cell.iso, let day = cell.day {
                        let summary = calData.dayMap[iso]
                        let hasWorkout = (summary?.sessionsCount ?? 0) > 0
                        let hasPR = !(summary?.prs.isEmpty ?? true)
                        let isSelected = iso == selectedDateKey
                        let isToday = iso == todayKey

                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                selectedDateKey = iso
                                confirmDeleteID = nil
                            }
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(day)")
                                    .roundedNumeric(size: 14, weight: .semibold)
                                HStack(spacing: 3) {
                                    if hasWorkout {
                                        Circle()
                                            .fill(isSelected ? .white : AppTheme.tealCyan)
                                            .frame(width: 5, height: 5)
                                    }
                                    if hasPR {
                                        Circle()
                                            .fill(isSelected ? .white : AppTheme.coralOrange)
                                            .frame(width: 5, height: 5)
                                    }
                                }
                                .frame(height: 5)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: cellHeight)
                            .foregroundStyle(
                                isSelected ? Color.white : (isToday ? AppTheme.adaptiveBlue(for: colorScheme) : Color.primary)
                            )
                            .background {
                                ZStack {
                                    if hasWorkout && !isSelected {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(AppTheme.tealCyan.opacity(0.12))
                                    } else if isToday && !isSelected {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(AppTheme.electricBlue.opacity(0.12))
                                    }
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(AppTheme.electricBlue)
                                            .matchedGeometryEffect(id: "SelectedCalendarDay", in: selectedDayNamespace)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.liquidGlassIcon)
                    } else {
                        Color.clear.frame(height: cellHeight)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func yearGridView(calData: CalendarAnalytics, todayKey: String) -> some View {
        let colCount = layout.calendarPaneWidth >= 520 ? 4 : 3
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: colCount)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(1...12, id: \.self) { m in
                let prefix = String(format: "%04d-%02d-", viewYear, m)
                let gymDays = calData.dayMap.keys.filter { $0.hasPrefix(prefix) }.count
                let cells = buildMonthCells(year: viewYear, month: m)
                let dayCols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

                Button {
                    viewMonth = m
                    viewMode = .month
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(shortMonths[m - 1])
                                .font(.caption.weight(.bold))
                            Spacer()
                            if gymDays > 0 {
                                Text("\(gymDays)d")
                                    .nativeNumeric(.caption2, weight: .bold)
                                    .foregroundStyle(AppTheme.tealCyan)
                            }
                        }

                        LazyVGrid(columns: dayCols, spacing: 2) {
                            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                                if let iso = cell.iso {
                                    let active = calData.dayMap[iso] != nil
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(
                                            active
                                                ? AppTheme.tealCyan
                                                : (iso == todayKey ? AppTheme.electricBlue.opacity(0.45) : Color.primary.opacity(0.08))
                                        )
                                        .frame(height: 7)
                                } else {
                                    Color.clear.frame(height: 7)
                                }
                            }
                        }
                    }
                    .padding(8)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func dayWorkoutCard(_ session: WorkoutSession) -> some View {
        let vol = AnalyticsEngine.computeWorkoutVolume(session, exercises: store.appData.exercises)
        let setsCount = AnalyticsEngine.computeWorkoutCompletedSets(session)
        let mins = max(1, session.durationSec / 60)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title)
                        .font(.subheadline.weight(.bold))
                    Text("\(mins) min · \(setsCount) sets\(vol > 0 ? " · \(UnitConverter.formatInteger(UnitConverter.displayVolume(vol, unit: wUnit))) \(wUnit.rawValue)" : "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    isNewWorkout = false
                    editingSession = session
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                if confirmDeleteID == session.id {
                    Button("Delete") {
                        store.deleteWorkout(id: session.id)
                        confirmDeleteID = nil
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.red)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                } else {
                    Button {
                        confirmDeleteID = session.id
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.red)
                            .frame(width: 32, height: 32)
                            .background(Color.red.opacity(0.1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            ForEach(session.exercises) { log in
                let def = exerciseMap[log.exerciseId]
                let completedSets = log.sets.filter(\.completed)
                let treadmillSteps = completedSets.compactMap(\.estimatedSteps).reduce(0, +)
                let maxIncline = completedSets.compactMap(\.inclinePercent).max() ?? 0
                let totalKcal = completedSets.compactMap(\.caloriesKcal).reduce(0, +)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? log.exerciseId)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        let badges = cardioLogBadges(
                            maxIncline: maxIncline,
                            totalKcal: totalKcal,
                            treadmillSteps: treadmillSteps
                        )
                        if !badges.isEmpty {
                            Text(badges)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text("\(completedSets.count) sets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func cardioLogBadges(maxIncline: Double, totalKcal: Double, treadmillSteps: Int) -> String {
        var badges: [String] = []
        if maxIncline > 0 {
            badges.append(UnitConverter.formatIncline(maxIncline))
        }
        if totalKcal > 0 {
            badges.append("\(Int(totalKcal.rounded())) kcal")
        }
        if treadmillSteps > 0 {
            badges.append("~\(UnitConverter.formatInteger(Double(treadmillSteps))) steps")
        }
        return badges.joined(separator: " · ")
    }

    private func stepPeriod(_ delta: Int) {
        if viewMode == .year {
            viewYear += delta
            return
        }
        var m = viewMonth + delta
        var y = viewYear
        if m < 1 {
            m = 12
            y -= 1
        } else if m > 12 {
            m = 1
            y += 1
        }
        viewMonth = m
        viewYear = y
    }

    private func buildMonthCells(year: Int, month: Int) -> [(day: Int?, iso: String?)] {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        let cal = Calendar(identifier: .gregorian)
        guard let firstDate = cal.date(from: comps),
              let range = cal.range(of: .day, in: .month, for: firstDate) else {
            return []
        }
        let weekday = cal.component(.weekday, from: firstDate) // 1=Sun, 2=Mon...7=Sat
        let leadingEmpty = (weekday + 5) % 7
        var cells: [(day: Int?, iso: String?)] = Array(repeating: (nil, nil), count: leadingEmpty)
        for d in range {
            let iso = String(format: "%04d-%02d-%02d", year, month, d)
            cells.append((d, iso))
        }
        return cells
    }

    private func openAddWorkoutForSelectedDate() {
        let defaultEx = store.appData.exercises.first
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let sets: [WorkoutSet] = if let def = defaultEx {
            [
                WorkoutSet(
                    id: "s_\(nowMs)_0",
                    weightKg: def.kind == .strength ? 40 : 0,
                    reps: def.kind == .cardio ? 1 : 10,
                    distanceKm: def.kind == .cardio ? 3 : nil,
                    durationSec: def.kind == .cardio ? 900 : nil,
                    completed: true
                )
            ]
        } else {
            []
        }

        let newSession = WorkoutSession(
            id: "wk_\(nowMs)",
            title: L10n.string("Workout Session"),
            date: selectedDateKey,
            startedAt: "\(selectedDateKey)T12:00:00.000Z",
            durationSec: 2700,
            exercises: defaultEx.map { [WorkoutExerciseLog(id: "we_\(nowMs)_0", exerciseId: $0.id, sets: sets)] } ?? []
        )
        isNewWorkout = true
        editingSession = newSession
    }
}
