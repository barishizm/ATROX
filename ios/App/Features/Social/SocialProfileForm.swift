import DataKit
import DesignSystem
import PhotosUI
import SwiftUI

/// Create or edit the public identity: avatar, username (live availability), name and a short bio. What is shared
/// lives in `SharingSettingsView`; a new profile starts private with everything off.
struct SocialProfileForm: View {
    @Bindable var model: SocialModel
    let isNew: Bool
    /// Part of a page that goes on by itself once there is a profile, instead of a sheet that closes.
    var isEmbedded = false
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var displayName = ""
    @State private var bio = ""
    @State private var avatar = Avatar.default
    /// A photo chosen and cropped but not uploaded yet: the JPEG and what to show meanwhile.
    @State private var pendingPhoto: (data: Data, preview: UIImage)?
    @State private var pickerItem: PhotosPickerItem?
    @State private var cropping: CropRequest?
    @State private var photoFailed = false
    @State private var loaded = false

    private struct CropRequest: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    var body: some View {
        WorkoutForm {
            if isEmbedded {
                Section {
                    Text("social.off.body").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).listRowBackground(Color.clear)
                }
            }
            Section {
                VStack(spacing: Spacing.md) {
                    AvatarView(avatar: avatar, size: 112, localImage: pendingPhoto?.preview)
                    HStack(spacing: Spacing.lg) {
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Label("social.avatar.choose", systemImage: "photo")
                        }
                        .accessibilityIdentifier("avatar-choose")
                        if pendingPhoto != nil || avatar.photoPath != nil {
                            Button(role: .destructive) {
                                pendingPhoto = nil
                                avatar = .default
                            } label: { Label("social.avatar.remove", systemImage: "trash") }
                        }
                    }
                    .font(DSFont.subheadline)
                    if photoFailed { Text("social.avatar.error").font(DSFont.footnote).foregroundStyle(DSColor.error) }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            Section("social.avatar.mascots") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: 3), spacing: Spacing.sm) {
                    ForEach(Array(Mascot.all.enumerated()), id: \.element) { index, id in
                        let selected = pendingPhoto == nil && avatar.photoPath == nil && Mascot.resolved(avatar.mascot) == id
                        Button {
                            pendingPhoto = nil
                            avatar = .mascot(id)
                        } label: {
                            AvatarView(avatar: .mascot(id), size: 84)
                                .padding(4)
                                .overlay(Circle().stroke(DSColor.accent, lineWidth: selected ? 3 : 0))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("social.avatar.mascot \(index + 1)"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, Spacing.xs)
            }
            Section {
                TextField("social.form.username", text: $username)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("social-username")
                usernameHint
                TextField("social.form.displayname", text: $displayName).accessibilityIdentifier("social-displayname")
                if !displayName.isEmpty, !SocialTextPolicy.isDisplayNameValid(displayName) {
                    Text("social.error.displayname").font(DSFont.footnote).foregroundStyle(DSColor.error)
                }
                TextField("social.form.bio", text: $bio, axis: .vertical).lineLimit(1...3)
                    .onChange(of: bio) { _, text in if text.count > 120 { bio = String(text.prefix(120)) } }
                    .accessibilityIdentifier("social-bio")
            } footer: {
                if isNew { Text("social.form.footer.new") }
            }
            if let key = model.errorKey {
                Text(LocalizedStringKey(key)).font(DSFont.subheadline).foregroundStyle(DSColor.error)
            }
        }
        .tint(DSColor.accent)
        .navigationTitle(isNew ? "social.form.title.new" : "social.form.title.edit")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isEmbedded {
                ToolbarItem(placement: .cancellationAction) { Button("social.cancel") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("social.save") { Task { if await model.save(draft, newPhoto: pendingPhoto?.data), !isEmbedded { dismiss() } } }
                    .disabled(!canSave).accessibilityIdentifier("social-save")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .task {
            guard !loaded else { return }
            loaded = true
            if let profile = model.profile {
                username = profile.username
                displayName = profile.displayName
                bio = profile.bio
                avatar = profile.avatar
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                photoFailed = false
                if let data = try? await item.loadTransferable(type: Data.self), let image = AvatarCropState.decode(data) {
                    cropping = CropRequest(image: image)
                } else {
                    photoFailed = true
                }
                pickerItem = nil
            }
        }
        .sheet(item: $cropping) { request in
            AvatarCropView(image: request.image) { data, preview in pendingPhoto = (data, preview) }
        }
        .task(id: username) {
            // Debounce: wait for a pause in typing before asking the server.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await model.checkUsername(username)
        }
    }

    /// Edits keep every sharing choice already made; a new profile takes the private, nothing-shared defaults.
    private var draft: SocialProfile {
        var profile = model.profile ?? SocialProfile(username: username, displayName: displayName)
        profile.username = username
        profile.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.avatar = avatar
        return profile
    }

    private var canSave: Bool {
        model.usernameStatus == .available && SocialTextPolicy.isDisplayNameValid(displayName) && !model.isBusy
    }

    @ViewBuilder private var usernameHint: some View {
        switch model.usernameStatus {
        case .idle: Text("social.username.hint").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        case .checking: Text("social.username.checking").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        case .available: Label("social.username.available", systemImage: "checkmark.circle.fill")
            .font(DSFont.footnote).foregroundStyle(DSColor.success)
        case .taken: Label("social.error.taken", systemImage: "xmark.circle.fill").font(DSFont.footnote).foregroundStyle(DSColor.error)
        case .unchecked:
            HStack {
                Text("social.username.unchecked").font(DSFont.footnote).foregroundStyle(DSColor.error)
                Spacer(minLength: Spacing.sm)
                Button("common.retry") { Task { await model.checkUsername(username) } }.font(DSFont.footnote.weight(.semibold))
            }
        case .invalid(let issue): Text(LocalizedStringKey(Self.key(issue))).font(DSFont.footnote).foregroundStyle(DSColor.error)
        }
    }

    static func key(_ issue: SocialTextPolicy.UsernameIssue) -> String {
        switch issue {
        case .tooShort: "social.username.short"
        case .tooLong: "social.username.long"
        case .invalidCharacters: "social.username.chars"
        case .reserved: "social.username.reserved"
        case .inappropriate: "social.error.username"
        }
    }
}
