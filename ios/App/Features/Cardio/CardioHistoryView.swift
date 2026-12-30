import DataKit
import DesignSystem
import SwiftUI

/// This week beside the weeks before it, and every cardio session month by month; a tap edits, a swipe deletes.
struct CardioHistoryView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var request: CardioRequest?
    @State private var failed = false

    var body: some View {
        let center = container.cardio
        Group {
            if !center.isLoaded {
                LoadingState()
            } else if center.sessions.isEmpty {
                VStack(spacing: Spacing.lg) {
                    MascotState(pose: .lift, title: "cardio.empty.title")
                    WorkoutQuietButton(title: "cardio.add", systemImage: "plus") { request = CardioRequest() }
                        .accessibilityIdentifier("cardio-empty-add")
                }
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    Section {
                        CardioWeeks(center: center)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    ForEach(center.months, id: \.start) { month in
                        Section {
                            ForEach(month.sessions) { session in row(session, center) }.workoutListRow()
                        } header: {
                            header(month.start, minutes: month.sessions.reduce(0) { $0 + $1.input.minutes })
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .listSectionSpacing(Spacing.lg)
                .contentMargins(.top, Spacing.sm, for: .scrollContent)
                .scrollContentBackground(.hidden)
            }
        }
        .workoutScreen()
        .navigationTitle("cardio.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            DSToolbarItem(placement: .primaryAction) {
                Button { request = CardioRequest() } label: { Image(systemName: "plus") }
                    .accessibilityLabel("cardio.add")
                    .accessibilityIdentifier("cardio-history-add")
            }
        }
        .cardioSheet($request)
        .alert("cardio.error", isPresented: $failed) { Button("workout.ok", role: .cancel) {} }
        .task(id: container.dataRevision) { await container.loadCardio() }
        .screenIdentifier("cardio-history")
    }

    private func row(_ session: CardioSession, _ center: CardioCenter) -> some View {
        Button { request = CardioRequest(purpose: .edit(session)) } label: {
            CardioRow(session: session, showsDate: true).padding(.vertical, Spacing.xs).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            SwipeDeleteButton("history.delete") {
                Task { if await !center.delete(session.id) { failed = true } }
            }
        }
    }

    /// "December 2026", and at the end of the line its minutes.
    private func header(_ month: Date, minutes: Int) -> some View {
        AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(verbatim: month.formatted(.dateTime.month(.wide).year().locale(locale))).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: CardioFormat(locale: locale, usesMiles: false).minutes(minutes)).font(DSFont.numericSmall)
                .foregroundStyle(DSColor.textSecondary)
        }
        .textCase(nil)
        // The title starts on the line of the cards, not of what is in them.
        .listRowInsets(EdgeInsets(top: 0, leading: Spacing.xxs, bottom: Spacing.sm, trailing: Spacing.xxs))
        .accessibilityElement(children: .combine)
    }
}

/// The minutes and the energy of this week, each beside the seven weeks before it.
private struct CardioWeeks: View {
    let center: CardioCenter
    @Environment(\.locale) private var locale

    var body: some View {
        let weeks = center.weeks(8)
        if let current = weeks.last {
            TilePair {
                FigureTile(title: "cardio.week", value: "\(current.minutes)", unit: Text("cardio.goal.short \(center.weeklyGoal)"), showsChevron: false) {
                    bars(weeks.map(\.minutes))
                }
                .accessibilityIdentifier("cardio-week-minutes")
                // Without a body weight nothing can be said about energy.
                if weeks.contains(where: { $0.kcal > 0 }) {
                    FigureTile(
                        title: "nutrition.summary.burned", value: "≈ \(current.kcal.formatted(.number.locale(locale)))", unit: Text(verbatim: "kcal"),
                        showsChevron: false
                    ) {
                        bars(weeks.map(\.kcal))
                    }
                    .accessibilityIdentifier("cardio-week-kcal")
                }
            }
        }
    }

    private func bars(_ values: [Int]) -> some View {
        MiniBars(values.map(Double.init), current: values.count - 1).tilePicture()
    }
}

/// The month's cardio between calendar and workouts in the history; leads to the full list.
struct CardioMonthRow: View {
    let month: Date
    let calendar: Calendar
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale

    var body: some View {
        let sessions = container.cardio.sessions(in: HistoryMath.monthRange(containing: month, calendar: calendar))
        let minutes = sessions.reduce(0) { $0 + $1.input.minutes }
        let kind = sessions.first?.input.kind ?? container.cardio.usualKind
        NavigationLink(value: WorkoutRoute.cardio) {
            ProfileRowLabel("cardio.title", systemImage: kind.symbol, showsChevron: false) {
                Text(verbatim: CardioFormat(locale: locale, usesMiles: false).minutes(minutes))
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("history-cardio")
    }
}
