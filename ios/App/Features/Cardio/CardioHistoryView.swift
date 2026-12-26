import DataKit
import DesignSystem
import SwiftUI

/// Every cardio session, newest first; a tap edits, a swipe deletes.
struct CardioHistoryView: View {
    @Environment(AppContainer.self) private var container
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
                    ForEach(center.sessions) { session in
                        Button { request = CardioRequest(purpose: .edit(session)) } label: {
                            CardioRow(session: session, showsDate: true).padding(.vertical, Spacing.xs).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("history.delete", role: .destructive) {
                                Task { if await !center.delete(session.id) { failed = true } }
                            }
                        }
                    }
                    .workoutListRow()
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .workoutScreen()
        .navigationTitle("cardio.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { request = CardioRequest() } label: { Image(systemName: "plus") }
                    .accessibilityLabel("cardio.add")
                    .accessibilityIdentifier("cardio-history-add")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .cardioSheet($request)
        .alert("cardio.error", isPresented: $failed) { Button("workout.ok", role: .cancel) {} }
        .task(id: container.dataRevision) { await container.loadCardio() }
        .screenIdentifier("cardio-history")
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
        NavigationLink(value: WorkoutRoute.cardio) {
            HStack(spacing: Spacing.sm + 4) {
                CardioIcon(kind: sessions.first?.input.kind ?? container.cardio.usualKind)
                Text("cardio.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: CardioFormat(locale: locale, usesMiles: false).minutes(minutes))
                    .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("history-cardio")
    }
}
