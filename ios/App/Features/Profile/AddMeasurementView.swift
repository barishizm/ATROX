import DataKit
import DesignSystem
import PhotosUI
import SwiftUI

/// A weigh-in with everything that goes with it: date and weight, three progress photos (front, side, back; kept on
/// this device), and the tape measurements grouped as upper body, core and lower body. Only the weight is required;
/// it starts at the last weigh-in. Lengths show in cm or inches by the profile's unit system and are stored in cm.
struct AddMeasurementView: View {
    let model: ProfileModel
    @State private var date = Date()
    @State private var weightText = ""
    @State private var fatText = ""
    @State private var tape: [BodyCircumferences.Site: String] = [:]
    @State private var photos: [ProgressPose: UIImage] = [:]
    @State private var libraryPose: ProgressPose?
    @State private var libraryItem: PhotosPickerItem?
    @State private var cameraPose: ProgressPose?
    @State private var showsPhotoInfo = false
    @State private var showsInvalid = false
    @State private var isSaving = false
    @FocusState private var focusedField: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private var usesInches: Bool { model.lengthUnit == .feetInches }
    private var lengthSymbol: String { usesInches ? "in" : "cm" }

    var body: some View {
        List {
            Section {
                DatePicker("measurements.add.date", selection: $date, in: ...Date(), displayedComponents: .date)
                    .frame(minHeight: HitTarget.minimum)
                numberRow("measurements.add.weight", text: $weightText, unit: model.weightUnit.symbol, id: "measurement-weight")
            }
            .workoutListRow()
            Section {
                photoSlots
                    .listRowInsets(EdgeInsets(top: Spacing.md, leading: Spacing.md, bottom: Spacing.md, trailing: Spacing.md))
            } header: {
                HStack {
                    Text("measurements.photos")
                    Spacer()
                    Button { showsPhotoInfo = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel(Text("measurements.photos.info.title"))
                        .accessibilityIdentifier("measurement-photos-info")
                }
            }
            .workoutListRow()
            ForEach(BodyCircumferences.Region.allCases, id: \.self) { region in
                Section(LocalizedStringKey.dynamic("measurements.region.\(region.rawValue)")) {
                    ForEach(BodyCircumferences.Site.allCases.filter { $0.region == region }) { site in
                        numberRow(
                            LocalizedStringKey.dynamic("measurements.site.\(site.rawValue)"), text: binding(site), unit: lengthSymbol,
                            id: "measurement-\(site.rawValue)"
                        )
                    }
                    if region == .core {
                        numberRow("measurements.add.bodyFat", text: $fatText, unit: "%", id: "measurement-fat")
                    }
                }
                .workoutListRow()
            }
        }
        .listStyle(.insetGrouped)
        .profileForm()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("measurements.add")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // While typing the keyboard owns the bottom; Save comes back with the keyboard gone.
            if focusedField == nil { saveBar }
        }
        .toolbar {
            // The number pad has no return key; Done sits in the bar so it never covers the field being typed in.
            // The item stays put and only its button comes and goes: swapping toolbar items rebuilds the bar and drops focus.
            ToolbarItem(placement: .confirmationAction) {
                if focusedField != nil {
                    Button("common.done") { focusedField = nil }
                        .accessibilityIdentifier("measurement-done")
                }
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .task {
            if weightText.isEmpty, let kg = model.latestWeightKg {
                weightText = model.weightUnit.value(fromKilograms: kg)
                    .formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
            }
        }
        .photosPicker(isPresented: libraryShown, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item, let pose = libraryPose else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    photos[pose] = image
                }
                libraryItem = nil
                libraryPose = nil
            }
        }
        .fullScreenCover(item: $cameraPose) { pose in
            CameraPicker { image in
                if let image { photos[pose] = image }
                cameraPose = nil
            }
        }
        .alert("measurements.photos.info.title", isPresented: $showsPhotoInfo) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text("measurements.photos.info.message")
        }
        .screenIdentifier("add-measurement-screen")
    }

    // MARK: Rows

    private func numberRow(_ title: LocalizedStringKey, text: Binding<String>, unit: String, id: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(title).foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: Spacing.sm)
            TextField(text: text, prompt: Text(verbatim: "–")) { Text(title) }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(DSFont.body.monospacedDigit())
                .frame(maxWidth: 120)
                .focused($focusedField, equals: id)
                .accessibilityIdentifier(id)
            Text(verbatim: unit).foregroundStyle(DSColor.textSecondary)
        }
        .frame(minHeight: HitTarget.minimum)
    }

    private func binding(_ site: BodyCircumferences.Site) -> Binding<String> {
        Binding(get: { tape[site] ?? "" }, set: { tape[site] = $0 })
    }

    // MARK: Photos

    private var photoSlots: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            ForEach(ProgressPose.allCases) { pose in
                VStack(spacing: Spacing.sm) {
                    Text(LocalizedStringKey.dynamic("measurements.pose.\(pose.rawValue)"))
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    Menu {
                        if CameraPicker.isAvailable {
                            Button("measurements.photo.camera", systemImage: "camera") { cameraPose = pose }
                        }
                        Button("measurements.photo.library", systemImage: "photo.on.rectangle") { libraryPose = pose }
                        if photos[pose] != nil {
                            Button("measurements.photo.remove", systemImage: "trash", role: .destructive) { photos[pose] = nil }
                        }
                    } label: {
                        PhotoSlot(image: photos[pose], pose: pose)
                    }
                    .accessibilityLabel(Text(LocalizedStringKey.dynamic("measurements.pose.\(pose.rawValue)")))
                    .accessibilityIdentifier("measurement-photo-\(pose.rawValue)")
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var libraryShown: Binding<Bool> {
        Binding(get: { libraryPose != nil && libraryItem == nil }, set: { if !$0, libraryItem == nil { libraryPose = nil } })
    }

    // MARK: Save

    private var saveBar: some View {
        VStack(spacing: Spacing.xs) {
            if showsInvalid || model.actionFailed {
                Text("measurements.add.invalid.all").font(DSFont.footnote).foregroundStyle(DSColor.error)
                    .multilineTextAlignment(.center)
            }
            Button(action: save) {
                Text("profile.edit.save").font(DSFont.headline).frame(maxWidth: .infinity, minHeight: HitTarget.button)
            }
            .buttonStyle(.borderedProminent)
            .disabled(weightText.isEmpty || isSaving)
            .accessibilityIdentifier("measurement-save")
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .background(DSColor.background.opacity(0.92))
    }

    private func number(_ text: String) -> Double?? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .some(nil) }
        guard let value = try? Double(trimmed, format: .number.locale(locale)), value.isFinite else { return nil }
        return .some(value)
    }

    /// The form as stored values, or nil when any field holds something unreadable or out of range.
    private func readInput() -> (kg: Double, fat: Double?, tape: BodyCircumferences)? {
        guard let kg = WeightFormat.kilograms(from: weightText, unit: model.weightUnit, locale: locale),
              OnboardingRules.isValidWeight(kg: kg),
              case .some(let fat) = number(fatText), fat.map({ (2...70).contains($0) }) ?? true else { return nil }
        var circumferences = BodyCircumferences()
        for site in BodyCircumferences.Site.allCases {
            guard case .some(let value) = number(tape[site] ?? "") else { return nil }
            guard let value else { continue }
            let cm = usesInches ? value * 2.54 : value
            guard BodyCircumferences.validRangeCm.contains(cm) else { return nil }
            circumferences[site] = (cm * 10).rounded() / 10
        }
        return (kg, fat, circumferences)
    }

    private func save() {
        focusedField = nil
        guard let input = readInput() else {
            showsInvalid = true
            return
        }
        showsInvalid = false
        isSaving = true
        Task {
            let saved = await model.addMeasurement(
                weightKg: input.kg, date: date, bodyFatPct: input.fat, circumferences: input.tape, photos: photos
            )
            isSaving = false
            if saved {
                Haptics.play(.success)
                dismiss()
            }
        }
    }
}

/// One pose: the picked photo, or a dashed frame with a figure in it.
private struct PhotoSlot: View {
    let image: UIImage?
    let pose: ProgressPose

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: symbol).font(DSFont.title).foregroundStyle(DSColor.textSecondary)
                }
            }
            .clipShape(shape)
            .overlay {
                if image == nil {
                    shape.strokeBorder(DSColor.separator, style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
                }
            }
            .contentShape(shape)
    }

    private var symbol: String {
        switch pose {
        case .front: "figure.stand"
        case .side: "figure.walk"
        case .back: "figure.arms.open"
        }
    }
}
