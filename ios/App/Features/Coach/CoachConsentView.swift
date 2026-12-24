import DesignSystem
import SwiftUI

/// First-open AI data sharing consent (P081). Nothing is requested from the network before "Kabul ediyorum";
/// there is no pre-ticked box.
///
/// The screen is the short version: what goes out, who receives it, what never leaves the phone. The full disclosure
/// is one tap away in `CoachConsentDetailView`. A change of what is sent or to whom needs a new `ConsentVersions.aiSharing`,
/// the same value on the server and a legal review (docs/YAYIN-KONTROL.md).
struct CoachConsentView: View {
    let model: CoachConsentModel
    /// Where the page was opened on top of another one: called when a choice has been saved.
    var onDecision: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Apple 5.1.2(i) and GDPR Art. 7(3)/13 ask, before consent, for: what is shared, with which third-party AI, why,
    /// and that it can be withdrawn. Those four stay here; everything else lives behind "Read the details".
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: Spacing.xl) {
                    VStack(spacing: Spacing.md) {
                        // The largest text needs the page for the words.
                        if !typeSize.isAccessibilitySize { LogoMark(size: proxy.size.height < 480 ? 48 : 96).foregroundStyle(DSColor.textPrimary) }
                        // Scales with Dynamic Type like the text below it, so the page keeps its proportions.
                        Text(verbatim: "ATROX")
                            .dsHero(.title)
                            .foregroundStyle(DSColor.textPrimary)
                            .accessibilityLabel(Text("coach.consent.short.title"))
                            .accessibilityAddTraits(.isHeader)
                        Text("coach.consent.short.intro").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    // Each point is kept to two lines at the default text size.
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        point("chart.bar.doc.horizontal", "coach.consent.short.sent")
                        point("arrow.up.forward.circle", "coach.consent.short.recipient")
                        point("arrow.uturn.backward.circle", "coach.consent.short.withdraw")
                    }
                    NavigationLink { CoachConsentDetailView() } label: {
                        HStack(spacing: Spacing.xs) {
                            Text("coach.consent.details")
                            Image(systemName: "chevron.right").font(DSFont.icon(.small))
                        }
                        .font(DSFont.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.accent)
                        .frame(minHeight: HitTarget.minimum)
                    }
                    .accessibilityIdentifier("coach-consent-details")
                }
                .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.lg)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(DSColor.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .screenIdentifier("coach-consent")
    }

    private func decide(_ save: @escaping () async -> Void) {
        Task {
            await save()
            if !model.failed { onDecision?() }
        }
    }

    private func point(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            Image(systemName: symbol).font(DSFont.icon(.regular)).foregroundStyle(DSColor.accent)
                .frame(width: 24).accessibilityHidden(true)
            Text(text).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Kept above the tab bar so the choice is always in reach, whatever the text size.
    private var actions: some View {
        VStack(spacing: Spacing.sm) {
            if model.failed {
                Text("coach.consent.failed").font(DSFont.footnote).foregroundStyle(DSColor.error)
            }
            Button { decide { await model.accept() } } label: {
                ConsentButtonLabel(title: "coach.consent.accept", isSaving: model.isSaving)
                    .font(DSFont.headline).foregroundStyle(DSColor.onAccent)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                    .dsAccentSurface(DSButtonShape())
                    .contentShape(DSButtonShape())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("coach-consent-accept")
            Button { decide { await model.decline() } } label: {
                Text("coach.consent.decline").frame(maxWidth: .infinity, minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(DSColor.textSecondary)
            .accessibilityIdentifier("coach-consent-decline")
        }
        .disabled(model.isSaving)
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.sm)
        // Opaque: at large text sizes the page scrolls under it, and what is being agreed to has to stay readable.
        .background(DSColor.background)
    }
}

/// The full disclosure behind "Read the details": every category sent, the recipient, the purpose, what is never sent.
struct CoachConsentDetailView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text("coach.consent.intro").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                block("coach.consent.sent.title", lines: [
                    "coach.consent.sent.profile", "coach.consent.sent.scores",
                    "coach.consent.sent.history", "coach.consent.sent.messages",
                ])
                block("coach.consent.recipient.title", lines: ["coach.consent.recipient.body"])
                block("coach.consent.purpose.title", lines: ["coach.consent.purpose.body"])
                block("coach.consent.notsent.title", lines: ["coach.consent.notsent.body"])
                Text("coach.consent.withdraw").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            .padding(Spacing.lg)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle("coach.consent.title")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("coach-consent-detail")
    }

    private func block(_ title: LocalizedStringKey, lines: [LocalizedStringKey]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            ForEach(lines.indices, id: \.self) { index in
                Label { Text(lines[index]).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary) } icon: {
                    Image(systemName: "circle.fill").font(DSFont.icon(.dot)).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
    }
}
