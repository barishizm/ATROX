import DesignSystem
import SwiftUI

/// A page that has nothing to show yet: the one sentence, what will be here, and the action that fills it.
struct PageOutline: View {
    struct Row: Identifiable {
        let symbol: String
        let title: LocalizedStringKey
        let note: LocalizedStringKey
        var id: String { symbol }
    }

    struct Action {
        let title: LocalizedStringKey
        let identifier: String
        let perform: @MainActor () -> Void
    }

    let message: LocalizedStringKey
    let title: LocalizedStringKey
    let rows: [Row]
    var action: Action?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text(message).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let action {
                    PrimaryButton(action.title, action: action.perform).accessibilityIdentifier(action.identifier)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                WorkoutSectionTitle(title)
                ProfileGroup {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { ProfileDivider() }
                        HStack(spacing: Spacing.md) {
                            ProfileIcon(systemImage: row.symbol)
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(row.title).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                                Text(row.note).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(Spacing.md)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(.top, Spacing.sm)
        .accessibilityElement(children: .contain)
    }
}
