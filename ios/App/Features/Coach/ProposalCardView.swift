import CoachKit
import DesignSystem
import SwiftUI

/// A proposal as a card under the coach's answer: what would change, then Apply / Edit / Reject (P080). A memory note
/// the coach already saved shows what it noted, with Undo.
struct ProposalCardView: View {
    let proposal: CoachProposal
    let model: CoachModel
    @Environment(\.locale) private var locale
    @State private var isWorking = false
    @State private var showsPreview = false
    @State private var names: [String: String] = [:]
    @Environment(AppContainer.self) private var container

    private var summary: ProposalSummary { ProposalSummary.make(for: proposal, names: names, locale: locale) }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                header
                if !summary.lines.isEmpty { lines }
                ForEach(summary.warnings, id: \.self) { warning in
                    Label { Text(verbatim: warning).font(DSFont.footnote) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                        .foregroundStyle(DSColor.warning)
                }
                footer
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(proposal.kind == .memorySaved ? "coach-memory-card" : "proposal-card")
        .task(id: locale) { names = await container.makeHistoryContext()?.loadNames() ?? [:] }
        .sheet(isPresented: $showsPreview) { RoutinePreviewView(summary: summary) }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            Image(systemName: icon).foregroundStyle(DSColor.accent).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: summary.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                if let subtitle = summary.subtitle {
                    Text(verbatim: subtitle).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(Array(summary.lines.prefix(6).enumerated()), id: \.offset) { _, line in
                Text(verbatim: line).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
            }
            if summary.lines.count > 6 {
                Text("coach.proposal.more \(summary.lines.count - 6)").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let decision = proposal.decision {
            Label(decisionText(decision), systemImage: decision == .rejected || decision == .undone ? "xmark.circle" : "checkmark.circle.fill")
                .font(DSFont.footnote.weight(.semibold))
                .foregroundStyle(decision == .rejected || decision == .undone ? DSColor.textTertiary : DSColor.success)
                .accessibilityIdentifier("proposal-decision")
        } else if proposal.kind == .memorySaved {
            Button { run { await model.undoMemory(proposal) } } label: { Text("coach.proposal.memory.undo") }
                .buttonStyle(.dsGlass(.clear, size: .compact)).disabled(isWorking).accessibilityIdentifier("coach-memory-undo")
        } else if proposal.kind != .unknown {
            actions
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if proposal.kind == .routine {
                Button { showsPreview = true } label: { Label("coach.proposal.preview", systemImage: "list.bullet.rectangle") }
                    .font(DSFont.subheadline).accessibilityIdentifier("proposal-preview")
            }
            buttons
        }
    }

    @ViewBuilder
    private var buttons: some View {
        // The answer the card asks for gets the width; the other two share a row, in every language.
        VStack(spacing: Spacing.sm) {
            PrimaryButton("coach.proposal.apply") { run { await model.apply(proposal) } }
                .disabled(isWorking)
                .accessibilityIdentifier("proposal-apply")
            HStack(spacing: Spacing.sm) {
                if proposal.kind != .goalUpdate {
                    SecondaryButton("coach.proposal.edit") { run { await model.apply(proposal, thenEdit: true) } }
                        .disabled(isWorking)
                        .accessibilityIdentifier("proposal-edit")
                }
                SecondaryButton("coach.proposal.reject") { model.reject(proposal) }
                    .disabled(isWorking)
                    .accessibilityIdentifier("proposal-reject")
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }

    private func decisionText(_ decision: CoachProposal.Decision) -> LocalizedStringKey {
        switch decision {
        case .applied: "coach.proposal.decision.applied"
        case .edited: "coach.proposal.decision.edited"
        case .rejected: "coach.proposal.decision.rejected"
        case .undone: "coach.proposal.decision.undone"
        }
    }

    private var icon: String {
        switch proposal.kind {
        case .routine: "calendar.badge.plus"
        case .routineEdit: "slider.horizontal.3"
        case .exerciseSwap: "arrow.left.arrow.right"
        case .goalUpdate: "target"
        case .memorySaved: "brain.head.profile"
        case .unknown: "questionmark.circle"
        }
    }
}

/// The whole proposed routine, day by day, before the user decides.
struct RoutinePreviewView: View {
    let summary: ProposalSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(summary.days) { day in
                    Section(day.name) {
                        ForEach(Array(day.lines.enumerated()), id: \.offset) { _, line in Text(verbatim: line) }
                    }
                    .listRowBackground(DSColor.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle(Text(verbatim: summary.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DSToolbarItem(placement: .confirmationAction) { Button("coach.preview.close") { dismiss() } }
            }
        }
        .accessibilityIdentifier("routine-preview")
    }
}
