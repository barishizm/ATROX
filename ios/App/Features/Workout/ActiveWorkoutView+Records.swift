import DataKit
import DesignSystem
import SwiftUI

extension ActiveWorkoutView {
    /// Understated record chip in the "previous" column: trophy, label, one bounce.
    func recordBadge(_ kind: RecordKind, celebrations: Int) -> some View {
        Label {
            Text(Self.recordName(kind))
        } icon: {
            Image(systemName: "trophy.fill").symbolEffect(.bounce, value: celebrations)
        }
        .font(DSFont.numericSmall)
        .labelStyle(RecordLabelStyle())
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(DSColor.highlight)
        .frame(maxWidth: .infinity)
        .dsTransition(.scale.combined(with: .opacity))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("set-record-badge")
    }

    static func recordName(_ kind: RecordKind) -> LocalizedStringKey {
        switch kind {
        case .weight: "workout.record.weight"
        case .reps: "workout.record.reps"
        case .e1rm: "workout.record.e1rm"
        case .volume: "workout.record.volume"
        }
    }
}

/// Icon and text close together, for the narrow "last time" column.
private struct RecordLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.xs) {
            configuration.icon
            configuration.title
        }
    }
}
