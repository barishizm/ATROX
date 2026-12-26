import DataKit
import DesignSystem
import SwiftUI

/// What the cardio sheet opens with.
struct CardioRequest: Identifiable {
    enum Purpose { case add, finish(RunningCardio), edit(CardioSession) }

    let id = UUID()
    var purpose: Purpose = .add
    /// Added on the summary of this workout.
    var workoutId: UUID?
}

extension View {
    func cardioSheet(_ request: Binding<CardioRequest?>, onStart: @escaping () -> Void = {}) -> some View {
        sheet(item: request) { CardioSheet(request: $0, onStart: onStart) }
    }
}

/// Logs cardio: what, how long, how hard, and the distance if it is known. "Start now" keeps the time instead.
struct CardioSheet: View {
    let request: CardioRequest
    /// The session was started instead of logged.
    let onStart: () -> Void
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var kind: CardioKind = .walk
    @State private var minutes = 20
    @State private var effort: CardioEffort = .moderate
    @State private var distance = 0.0
    @State private var day = Date()
    @State private var isReady = false
    @State private var saving = false
    @State private var failed = false
    @State private var confirmsDelete = false

    private var center: CardioCenter { container.cardio }
    private var format: CardioFormat { CardioFormat(locale: locale, usesMiles: center.usesMiles) }

    private var edited: CardioSession? { if case .edit(let session) = request.purpose { session } else { nil } }
    private var finished: RunningCardio? { if case .finish(let running) = request.purpose { running } else { nil } }
    private var canStart: Bool { edited == nil && finished == nil && center.running == nil && Calendar.current.isDateInToday(day) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        kinds
                        if isReady { duration }
                        effortPicker
                        details
                    }
                    .padding(Spacing.md)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .fadesIntoFooter()
                dock
            }
            .background(DSColor.surface.ignoresSafeArea())
            .navigationTitle(edited == nil ? "cardio.add" : "cardio.edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
                if edited != nil {
                    ToolbarItem(placement: .destructiveAction) {
                        Button { confirmsDelete = true } label: { Image(systemName: "trash") }
                            .accessibilityLabel("history.delete")
                            .accessibilityIdentifier("cardio-delete")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .flatSheet([.large])
        .task { await prepare() }
        .confirmationDialog("cardio.delete.title", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("history.delete", role: .destructive, action: delete)
        }
        .alert("cardio.error", isPresented: $failed) { Button("workout.ok", role: .cancel) {} }
        .screenIdentifier("cardio-sheet")
    }

    private func prepare() async {
        guard !isReady else { return }
        if !center.isLoaded { await container.loadCardio() }
        if let edited {
            kind = edited.input.kind
            minutes = edited.input.minutes
            effort = edited.input.effort
            distance = edited.input.distanceMeters.map(format.distance(fromMeters:)) ?? 0
            day = edited.input.startedAt
        } else if let finished {
            kind = finished.kind
            minutes = finished.minutes(now: .now)
            day = finished.startedAt
        } else {
            kind = center.usualKind
        }
        // The ruler takes its place from the value it is made with.
        isReady = true
    }

    // MARK: Parts

    private var kinds: some View {
        let isLarge = typeSize.isAccessibilitySize
        // One under the other at the largest text, so the picture goes beside the name.
        let tile = isLarge ? AnyLayout(HStackLayout(spacing: Spacing.md)) : AnyLayout(VStackLayout(spacing: Spacing.xs))
        let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: isLarge ? 1 : 3)
        return LazyVGrid(columns: columns, spacing: Spacing.sm) {
            ForEach(CardioKind.allCases) { item in
                let isOn = kind == item
                Button {
                    Haptics.play(.selection)
                    withMotion(DSMotion.state) { kind = item }
                } label: {
                    tile {
                        Image(systemName: item.symbol).font(DSFont.icon(.large)).frame(minHeight: 24).accessibilityHidden(true)
                        Text(item.title).font(DSFont.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(isOn ? DSColor.onAccent : DSColor.textPrimary)
                    .padding(.horizontal, Spacing.xs)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(isOn ? DSColor.accentFill : DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("cardio-kind-\(item.rawValue)")
            }
        }
    }

    private var duration: some View {
        VStack(spacing: Spacing.sm) {
            Text(verbatim: format.minutes(minutes)).dsHero(.number).foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText())
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityHidden(true)
            RulerDial(tick: $minutes, in: CardioInput.minutesRange, majorEvery: 10, value: format.minutes(minutes)) { "\($0)" }
                .accessibilityLabel("summary.duration")
                .accessibilityIdentifier("cardio-minutes")
            if let kcal = CardioMath.kcal(kind: kind, effort: effort, minutes: minutes, weightKg: center.weightKg) {
                Text("cardio.kcal \(Int(kcal))").font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textSecondary)
                    .accessibilityIdentifier("cardio-kcal")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var effortPicker: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("cardio.effort").font(DSFont.headline).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            CapsulePicker(items: CardioEffort.allCases, selection: $effort, title: \.title) { "cardio-effort-\($0.rawValue)" }
            Text(effort.hint).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
    }

    private var details: some View {
        VStack(spacing: 0) {
            if kind.hasDistance, isReady {
                NumberField(title: "cardio.distance", value: $distance, unit: format.distanceUnit, maximum: 300)
                    .accessibilityIdentifier("cardio-distance")
                WorkoutHairline()
            }
            DatePicker("addset.date", selection: $day, in: ...Date.now, displayedComponents: .date)
                .foregroundStyle(DSColor.textPrimary)
                .frame(minHeight: HitTarget.button)
                .accessibilityIdentifier("cardio-date")
        }
        .font(DSFont.body)
    }

    private var dock: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.sm + 4) {
            if canStart {
                SecondaryButton("cardio.start", systemImage: "timer", action: start)
                    .accessibilityIdentifier("cardio-start")
            }
            PrimaryButton("common.save", isLoading: saving, action: save)
                .accessibilityIdentifier("cardio-save")
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm + 4)
    }

    // MARK: Actions

    private func start() {
        center.start(kind, workoutId: request.workoutId)
        dismiss()
        onStart()
    }

    /// A session logged today ended just now; on another day it is put at noon. An edited one keeps its hour.
    private var startedAt: Date {
        let calendar = Calendar.current
        if let kept = edited?.input.startedAt ?? finished?.startedAt, calendar.isDate(kept, inSameDayAs: day) { return kept }
        guard calendar.isDateInToday(day) else { return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day }
        // Just after midnight it still belongs to the day that was picked.
        return max(Date.now.addingTimeInterval(Double(-minutes) * 60), calendar.startOfDay(for: day))
    }

    private func save() {
        saving = true
        let input = CardioInput(
            kind: kind, startedAt: startedAt, minutes: minutes, effort: effort,
            distanceMeters: kind.hasDistance && distance > 0 ? format.meters(fromDistance: distance) : nil,
            workoutId: edited?.input.workoutId ?? finished?.workoutId ?? request.workoutId, name: kind == .other ? edited?.input.name : nil
        )
        Task {
            let saved = await center.save(input, id: edited?.id)
            saving = false
            guard saved else { failed = true; return Haptics.play(.error) }
            if finished != nil { center.discardRunning() }
            Haptics.play(.success)
            dismiss()
        }
    }

    private func delete() {
        guard let edited else { return }
        Task { if await center.delete(edited.id) { dismiss() } else { failed = true } }
    }
}
