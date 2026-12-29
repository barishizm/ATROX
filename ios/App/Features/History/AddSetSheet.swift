import DataKit
import DesignSystem
import SwiftUI

/// "Add Set": weight × reps, how many reps were left (0–4+ in half steps) and the day. Saves one finished set to the
/// history without starting a workout.
struct AddSetSheet: View {
    let model: ExerciseHistoryModel
    /// Called after a set was saved, so lists elsewhere reload.
    var onSaved: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var rir = 2.5
    @State private var date = Date()
    @State private var tag: SetTag?
    @State private var pickingDate = false
    @State private var failed = false
    @State private var saving = false
    @FocusState private var focus: Field?

    private enum Field { case weight, reps }

    private var weightKg: Double? {
        let trimmed = weightText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        return WeightFormat.kilograms(from: trimmed, unit: model.context.unit)
    }

    private var isTimed: Bool { model.context.isTimed(model.ref) }

    /// Repetitions, or seconds of an exercise that is held.
    private var reps: Int? {
        let range = isTimed ? SetInput.durationRange : 1...100
        return Int(repsText.trimmingCharacters(in: .whitespaces)).flatMap { range.contains($0) ? $0 : nil }
    }

    private var canSave: Bool { !saving && weightKg != nil && reps != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(DSColor.separator)
            ScrollView {
                VStack(spacing: 0) {
                    if pickingDate {
                        DatePicker("addset.date", selection: $date, in: ...Date(), displayedComponents: .date)
                            .datePickerStyle(.graphical).labelsHidden()
                            .padding(.horizontal, Spacing.md)
                        Divider().overlay(DSColor.separator)
                    }
                    inputs
                    Divider().overlay(DSColor.separator)
                    // "How many more?" has no answer for a hold.
                    if !isTimed {
                        rirSection
                        Divider().overlay(DSColor.separator)
                    }
                    tagRow
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            saveButton.background(DSColor.sheet)
        }
        .background(DSColor.sheet)
        .flatSheet([.fraction(0.82)])
        .presentationDragIndicator(.visible)
        .onAppear { focus = .weight }
        .alert("addset.error", isPresented: $failed) { Button("routine.action.ok", role: .cancel) {} }
        .screenIdentifier("add-set-sheet")
    }

    private var header: some View {
        HStack(spacing: Spacing.md) {
            Text("exprogress.addSet").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                focus = nil
                withMotion { pickingDate.toggle() }
            } label: {
                Image(systemName: "calendar").font(DSFont.icon(.regular)).frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .dsGlassChip(isOn: pickingDate, in: Circle())
                }
                .buttonStyle(.plain)
            .accessibilityLabel("addset.date")
            .accessibilityValue(Text(date, format: .dateTime.day().month(.abbreviated).year()))
            .accessibilityIdentifier("add-set-date")
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                }
                .buttonStyle(.dsGlass(.clear, size: .icon))
            .accessibilityLabel("addset.close")
            .accessibilityIdentifier("add-set-close")
        }
        .font(DSFont.numericMedium)
        .padding(.leading, Spacing.lg).padding(.trailing, Spacing.md).padding(.top, Spacing.md)
    }

    private var inputs: some View {
        HStack(alignment: .bottom, spacing: Spacing.sm) {
            HStack(alignment: .lastTextBaseline, spacing: Spacing.sm) {
                field("addset.weight", text: $weightText, keyboard: .decimalPad, which: .weight)
                Text(verbatim: model.context.unit.symbol).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Text(verbatim: "×").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
            }
            field(isTimed ? "workout.field.seconds" : "addset.reps", text: $repsText, keyboard: .numberPad, which: .reps)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
    }

    private func field(_ prompt: LocalizedStringKey, text: Binding<String>, keyboard: UIKeyboardType, which: Field) -> some View {
        VStack(spacing: Spacing.xs) {
            TextField("", text: text, prompt: Text(prompt).font(DSFont.body).foregroundColor(DSColor.textSecondary))
                .keyboardType(keyboard)
                .focused($focus, equals: which)
                .font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                .frame(minHeight: HitTarget.minimum)
            Rectangle().fill(focus == which ? DSColor.accent : DSColor.textPrimary.opacity(0.6)).frame(height: 2)
        }
        .accessibilityIdentifier("add-set-\(which == .weight ? "weight" : "reps")")
    }

    private var rirSection: some View {
        RirPicker(value: Binding(get: { rir }, set: { rir = $0 ?? rir }))
            .accessibilityIdentifier("add-set-rir")
            .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.sm)
    }

    private var tagRow: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
            Text("addset.tag").font(DSFont.body).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.sm) {
                tagButton(nil)
                ForEach(SetTag.allCases, id: \.self) { tagButton($0) }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
    }

    private func tagButton(_ value: SetTag?) -> some View {
        Button { tag = value } label: {
            ZStack {
                if let value {
                    Circle().fill(value.color)
                } else {
                    Circle().stroke(DSColor.textSecondary, lineWidth: 2)
                    Image(systemName: "nosign").font(DSFont.icon(.large, weight: .regular)).foregroundStyle(DSColor.textSecondary)
                }
                if tag == value { Circle().stroke(DSColor.textPrimary, lineWidth: 3).padding(-4) }
            }
            .frame(width: 32, height: 32)
            .frame(width: HitTarget.minimum, height: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value.map { Text(LocalizedStringKey.dynamic("addset.tag.\($0.rawValue)")) } ?? Text("addset.tag.none"))
        .accessibilityAddTraits(tag == value ? .isSelected : [])
        .accessibilityIdentifier("add-set-tag-\(value?.rawValue ?? "none")")
    }

    private var saveButton: some View {
        PrimaryButton("addset.save") { Task { await save() } }
            .disabled(!canSave)
            .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
            .accessibilityIdentifier("add-set-save")
    }

    private func save() async {
        guard let weightKg, let reps else { return }
        saving = true
        let saved = await model.addSet(
            weightKg: weightKg, reps: isTimed ? 0 : reps, seconds: isTimed ? reps : nil, rir: isTimed ? nil : rir, tag: tag, on: date
        )
        saving = false
        if saved {
            onSaved()
            dismiss()
        } else {
            failed = true
        }
    }
}

extension SetTag {
    /// The swatch a tag is drawn with.
    var color: Color {
        switch self {
        case .green: Color(red: 0.52, green: 0.80, blue: 0.09)
        case .teal: Color(red: 0.08, green: 0.78, blue: 0.70)
        case .red: Color(red: 0.80, green: 0.08, blue: 0.08)
        case .orange: Color(red: 0.80, green: 0.47, blue: 0.08)
        }
    }
}
