import DataKit
import DesignSystem
import SwiftUI

/// The log itself. Three states of a line, told apart from an arm's length away: what was lifted is written in white with a
/// white check, the set to do now sits on a band and is the only one with boxes, what is still planned waits in grey.
extension ActiveWorkoutView {
    /// Fixed columns; what they leave over goes to "last time", which needs room for "102,5 × 12".
    private enum Column {
        static let badge = HitTarget.minimum
        static let weight: CGFloat = 70
        static let reps: CGFloat = 50
        static let rir = HitTarget.minimum
        static let check = HitTarget.minimum
        static let gap = Spacing.sm
    }

    // MARK: Column heads

    /// The unit, and what is weighed where that is not the whole load: the score counts one dumbbell, and one side of a
    /// plate-loaded leg press.
    private func weightHead(_ card: ActiveWorkoutModel.ExerciseCard) -> Text {
        let unit = model.unit.symbol
        return switch model.item(of: card.ref)?.loadConvention {
        case "per_side": Text("workout.col.weight.side \(unit)")
        case "per_hand": Text("workout.col.weight.hand \(unit)")
        // Pull-ups, dips: only what hangs on the belt.
        case "bodyweight_plus": Text(verbatim: "+\(unit)")
        default: Text(verbatim: unit)
        }
    }

    private func workHead(_ card: ActiveWorkoutModel.ExerciseCard) -> Text {
        Text(card.rows.contains(where: \.isTimed) ? "workout.col.time" : "workout.col.reps")
    }

    @ViewBuilder
    func columnHeads(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                Text("\(weightHead(card)) × \(workHead(card))").padding(.leading, HitTarget.minimum + Spacing.sm)
            } else {
                HStack(spacing: Column.gap) {
                    // The rows start at the screen's edge, so that the number's whole corner can be tapped.
                    Text("workout.col.set").frame(width: Column.badge - Spacing.md, alignment: .leading)
                    Text("workout.col.previous").frame(maxWidth: .infinity)
                    weightHead(card).frame(width: Column.weight)
                    workHead(card).frame(width: Column.reps)
                    if showsRir { Text(verbatim: "RIR").frame(width: Column.rir) }
                    Color.clear.frame(width: Column.check, height: 1)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
        .dsLabel()
    }

    /// Two exercises done in turns share one line down the side, as on the program's page.
    @ViewBuilder
    func supersetBar(_ card: ActiveWorkoutModel.ExerciseCard, top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        if model.partnerNames(of: card.id) != nil {
            DSColor.accentFill.frame(width: 3).padding(.top, top).padding(.bottom, bottom).padding(.leading, Self.cardInset).accessibilityHidden(true)
        }
    }

    // MARK: Set row

    func setRow(_ row: ActiveWorkoutModel.SetRow, card: ActiveWorkoutModel.ExerciseCard, isNext: Bool) -> some View {
        let field = model.editing?.setId == row.id ? model.editing?.keypad.field : nil
        let index = card.rows.firstIndex(of: row) ?? 0
        let ink = Ink(isDone: row.isCompleted, isOpen: isNext || field != nil)
        return Group {
            if typeSize.isAccessibilitySize {
                // Two lines: the numbers and the check in reach of each other, then what they are compared with.
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Spacing.sm) {
                        typeMenu(row, isNext: isNext)
                        weightField(row, index: index, isEditing: field == .weight, ink: ink)
                        Text(verbatim: "×").font(DSFont.numericMedium).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                        repsField(row, index: index, isEditing: field == .reps || field == .seconds, ink: ink)
                        Spacer(minLength: 0)
                        checkButton(row, index: index, isNext: isNext)
                    }
                    HStack(spacing: Spacing.md) {
                        previous(row).lineLimit(1).minimumScaleFactor(0.6)
                        if showsRir { rirField(row, index: index, isEditing: field != nil, ink: ink) }
                    }
                    .padding(.leading, HitTarget.minimum + Spacing.sm)
                }
            } else {
                HStack(spacing: Column.gap) {
                    typeMenu(row, isNext: isNext)
                    previous(row).frame(maxWidth: .infinity)
                    weightField(row, index: index, isEditing: field == .weight, ink: ink)
                    repsField(row, index: index, isEditing: field == .reps || field == .seconds, ink: ink)
                    if showsRir { rirField(row, index: index, isEditing: field != nil, ink: ink) }
                    checkButton(row, index: index, isNext: isNext)
                }
            }
        }
        .frame(minHeight: HitTarget.button)
        .dsAnimation(DSMotion.state, value: row.isCompleted)
        .dsAnimation(DSMotion.state, value: isNext)
        .dsAnimation(DSMotion.celebrate, value: row.record)
        .liveRow(leading: Self.cardInset) {
            Self.cardGround()
                .overlay { SetDoneSweep(isDone: row.isCompleted, isRecord: row.record != nil).padding(.horizontal, Self.cardInset) }
                .overlay { currentBand.opacity(isNext ? 1 : 0).dsAnimation(DSMotion.state, value: isNext) }
                .overlay(alignment: .leading) { supersetBar(card) }
        }
        // VoiceOver: complete/undo and delete are reachable from the rotor without finding the small controls.
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(row.isCompleted ? "workout.set.undo" : "workout.set.complete")) {
            Task { await model.toggleComplete(row.id) }
        }
        .accessibilityAction(named: Text("workout.set.delete")) { Task { await model.removeSet(row.id) } }
    }

    /// Every exercise stands on its own card, a little in from the edges of the screen.
    static let cardInset: CGFloat = Spacing.sm

    static func cardGround(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        LitRowGround()
            .clipShape(UnevenRoundedRectangle(
                topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous
            ))
            .padding(.horizontal, cardInset)
    }

    /// Whether the exercise above alternates with this one: its card goes on without round corners.
    func followsPartner(_ id: UUID) -> Bool {
        let ids = model.exerciseIds
        guard let index = ids.firstIndex(of: id), index > 0 else { return false }
        return model.joinsNext(ids[index - 1])
    }

    /// Light on the set to do now.
    private var currentBand: some View {
        LinearGradient(colors: [DSColor.textPrimary.opacity(0.13), DSColor.textPrimary.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
            .overlay(alignment: .leading) { DSColor.accentFill.frame(width: 4) }
            .padding(.horizontal, Self.cardInset)
            .accessibilityHidden(true)
    }

    func addSetButton(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        Button { Task { await model.addSet(to: card.id) } } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "plus").accessibilityHidden(true)
                Text("workout.set.add")
            }
            }
            .buttonStyle(.dsGlass(.clear, size: .compact))
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
        .liveRow(leading: Self.cardInset + Spacing.md) {
            let bottom = model.joinsNext(card.id) ? 0 : Radius.lg
            Self.cardGround(bottom: bottom).overlay(alignment: .leading) { supersetBar(card, bottom: bottom) }
        }
        .accessibilityIdentifier("workout-add-set")
    }

    /// What this set was last time, or the record it just broke.
    @ViewBuilder
    private func previous(_ row: ActiveWorkoutModel.SetRow) -> some View {
        if let record = row.record {
            recordBadge(record)
        } else {
            Text(verbatim: row.previousText ?? "—")
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                // Read with the weight, which it is there to compare with.
                .accessibilityHidden(true)
        }
    }

    // MARK: Fields

    /// How the numbers of a line are written.
    private struct Ink {
        let isDone: Bool
        /// The set to do now, or the one being typed in: its numbers stand in boxes.
        let isOpen: Bool

        var text: Color { isDone || isOpen ? DSColor.textPrimary : DSColor.textSecondary }
        var box: Color { isOpen && !isDone ? DSColor.textPrimary.opacity(0.10) : .clear }
    }

    private func showPlates(_ row: ActiveWorkoutModel.SetRow) {
        Haptics.play(.medium)
        plateTarget = PlateTarget(setId: row.id, weight: model.unit.loadValue(fromKilograms: model.currentWeightKg(row.id)))
    }

    private func weightField(_ row: ActiveWorkoutModel.SetRow, index: Int, isEditing: Bool, ink: Ink) -> some View {
        let shown = isEditing ? liveText(model.editing) : ((row.isBlank && row.weightText == "0") || row.lacksWeight ? "–" : row.weightText)
        return field(shown, active: isEditing, ink: ink, width: Column.weight)
            .onTapGesture { Task { await model.beginEditing(row.id, field: .weight) } }
            .onLongPressGesture(minimumDuration: 0.4) { showPlates(row) }
            .accessibilityAction(named: "plates.title") { showPlates(row) }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("workout.field.weight \(model.unit.symbol)")
            .accessibilityValue(shown == "–" ? Text("workout.weight.empty") : Text(verbatim: row.weightText))
            .accessibilityHint(row.previousText.map { Text("workout.field.previous \($0)") } ?? Text(verbatim: ""))
            .accessibilityIdentifier("set-weight-\(index)")
    }

    private func repsField(_ row: ActiveWorkoutModel.SetRow, index: Int, isEditing: Bool, ink: Ink) -> some View {
        field(isEditing ? liveText(model.editing) : (row.isBlank ? "–" : row.repsText), active: isEditing, ink: ink, width: Column.reps)
            .onTapGesture { Task { await model.beginEditing(row.id, field: .reps) } }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(row.isTimed ? "workout.field.time" : "workout.field.reps")
            .accessibilityValue(row.repsText)
            .accessibilityIdentifier("set-reps-\(index)")
    }

    private func liveText(_ editing: ActiveWorkoutModel.Editing?) -> String {
        editing?.keypad.displayText(decimalSeparator: model.decimalSeparator) ?? ""
    }

    private func field(_ text: String, active: Bool, ink: Ink, width: CGFloat) -> some View {
        Text(verbatim: text)
            .font(DSFont.numericMedium)
            .foregroundStyle(active ? DSColor.onAccent : ink.text)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: typeSize.isAccessibilitySize ? nil : width)
            .frame(minWidth: width, minHeight: HitTarget.minimum)
            .background(active ? DSColor.accentFill : ink.box, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
            .contentShape(Rectangle())
    }

    private func typeMenu(_ row: ActiveWorkoutModel.SetRow, isNext: Bool) -> some View {
        Menu {
            ForEach(SetType.allCases, id: \.self) { type in
                Button { Task { await model.setType(row.id, type) } } label: {
                    if type == row.type { Label(Self.typeName(type), systemImage: "checkmark") } else { Text(Self.typeName(type)) }
                }
            }
        } label: {
            Text(verbatim: row.type == .working ? row.badge : row.type.letter(locale))
                .font(DSFont.numericMedium)
                .foregroundStyle(isNext || row.type != .working ? DSColor.accent : DSColor.textSecondary)
                .padding(.leading, Spacing.md)
                .frame(minWidth: Column.badge, minHeight: HitTarget.minimum, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("workout.set.type")
        .accessibilityValue(row.type == .working ? Text(verbatim: row.badge) : Text(Self.typeName(row.type)))
        .accessibilityIdentifier("set-type-\(row.badge)")
    }

    private func clearRir(_ row: ActiveWorkoutModel.SetRow) {
        Haptics.play(.medium)
        Task { await model.setRir(row.id, nil) }
    }

    /// Opens the same keypad as the repetitions: the RIR scale stands above its keys.
    private func rirField(_ row: ActiveWorkoutModel.SetRow, index: Int, isEditing: Bool, ink: Ink) -> some View {
        let rir = isEditing ? model.editing?.rir : row.rir
        // Without the column head above it, the number says what it is.
        return Text(verbatim: (typeSize.isAccessibilitySize ? "RIR " : "") + (rir.map { RirScale.label($0, locale: locale) } ?? "–"))
            .lineLimit(1).fixedSize()
            .font(DSFont.numericSmall).foregroundStyle(ink.isOpen ? DSColor.textPrimary : DSColor.textSecondary)
            .padding(.horizontal, typeSize.isAccessibilitySize ? Spacing.sm : 0)
            .frame(minWidth: Column.rir, minHeight: HitTarget.minimum)
            .background(ink.box, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { Task { await model.beginEditing(row.id, field: .reps) } }
            // The scale has no stop for "not said". Not a context menu: a list gives that to the whole row.
            .onLongPressGesture(minimumDuration: 0.4) { clearRir(row) }
            .accessibilityAction(named: "workout.rir.none") { clearRir(row) }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("RIR")
            .accessibilityValue(rir.map { Text(verbatim: RirScale.label($0, locale: locale)) } ?? Text("workout.rir.none"))
            .accessibilityIdentifier("set-rir-\(index)")
    }

    private func checkButton(_ row: ActiveWorkoutModel.SetRow, index: Int, isNext: Bool) -> some View {
        Button {
            // "Done" is only felt when the set really gets done: an empty one opens the keypad instead.
            if model.willComplete(row.id) { Haptics.play(HapticMoment.setDone) } else if row.isCompleted { Haptics.play(.light) }
            Task { await model.toggleComplete(row.id) }
        } label: {
            SetCheck(isDone: row.isCompleted, isNext: isNext, isReady: !row.isBlank && !row.lacksWeight)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .frame(width: Column.check, height: HitTarget.button)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(row.isCompleted ? "workout.set.undo" : "workout.set.complete")
        .accessibilityIdentifier("set-complete-\(index)")
    }
}

extension View {
    /// A row of the live workout's log: straight on the black ground, full width, no separators, no gaps.
    func liveRow(leading: CGFloat = Spacing.md, @ViewBuilder background: () -> some View = { Color.clear }) -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: leading, bottom: 0, trailing: Spacing.md))
            .listRowBackground(background())
            .listRowSeparator(.hidden)
    }
}
