import DataKit
import DesignSystem
import SwiftUI

/// Create or edit the public identity: avatar, username (live availability), name and a short bio. What is shared
/// lives in `SharingSettingsView`; a new profile starts private with everything off.
struct SocialProfileForm: View {
    @Bindable var model: SocialModel
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var displayName = ""
    @State private var bio = ""
    @State private var emoji = "💪"
    @State private var color: AvatarColor = .ember
    @State private var loaded = false

    private static let emojis = ["💪", "🔥", "🏋️", "🦍", "🐺", "⚡️", "🚀", "🎯", "🦁", "🥇"]

    var body: some View {
        Form {
            Section {
                HStack { Spacer(); AvatarView(emoji: emoji, color: color, size: 72); Spacer() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(Self.emojis, id: \.self) { item in
                            Button { emoji = item } label: { Text(verbatim: item).font(.title2).padding(6) }
                                .background(item == emoji ? DSColor.surfaceOverlay : .clear, in: Circle())
                                .accessibilityLabel(Text(verbatim: item))
                        }
                    }
                }
                // A segmented Picker draws its labels as template images, which flattened every swatch to grey.
                HStack(spacing: 0) {
                    ForEach(AvatarColor.allCases, id: \.self) { option in
                        Button { color = option } label: {
                            Circle().fill(option.color).frame(width: 28, height: 28)
                                .overlay(Circle().stroke(DSColor.textPrimary, lineWidth: option == color ? 3 : 0).padding(-4))
                                .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: "\(option)"))
                        .accessibilityAddTraits(option == color ? .isSelected : [])
                    }
                }
                .accessibilityElement(children: .contain)
            }
            Section {
                TextField("social.form.username", text: $username)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("social-username")
                usernameHint
                TextField("social.form.displayname", text: $displayName).accessibilityIdentifier("social-displayname")
                if !displayName.isEmpty, !SocialTextPolicy.isDisplayNameValid(displayName) {
                    Text("social.error.displayname").font(DSFont.caption).foregroundStyle(DSColor.error)
                }
                TextField("social.form.bio", text: $bio, axis: .vertical).lineLimit(1...3)
                    .onChange(of: bio) { _, text in if text.count > 120 { bio = String(text.prefix(120)) } }
                    .accessibilityIdentifier("social-bio")
            } footer: {
                if isNew { Text("social.form.footer.new") }
            }
            if let key = model.errorKey {
                Text(LocalizedStringKey(key)).font(DSFont.callout).foregroundStyle(DSColor.error)
            }
        }
        .tint(DSColor.accent)
        .navigationTitle(isNew ? "social.form.title.new" : "social.form.title.edit")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("social.cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("social.save") { Task { if await model.save(draft) { dismiss() } } }
                    .disabled(!canSave).accessibilityIdentifier("social-save")
            }
        }
        .task {
            guard !loaded else { return }
            loaded = true
            if let profile = model.profile {
                username = profile.username
                displayName = profile.displayName
                bio = profile.bio
                emoji = profile.avatarEmoji
                color = profile.avatarColor
            }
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
        profile.avatarEmoji = emoji
        profile.avatarColor = color
        return profile
    }

    private var canSave: Bool {
        model.usernameStatus == .available && SocialTextPolicy.isDisplayNameValid(displayName) && !model.isBusy
    }

    @ViewBuilder private var usernameHint: some View {
        switch model.usernameStatus {
        case .idle: Text("social.username.hint").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        case .checking: Text("social.username.checking").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        case .available: Label("social.username.available", systemImage: "checkmark.circle.fill")
            .font(DSFont.caption).foregroundStyle(DSColor.success)
        case .taken: Label("social.error.taken", systemImage: "xmark.circle.fill").font(DSFont.caption).foregroundStyle(DSColor.error)
        case .invalid(let issue): Text(LocalizedStringKey(Self.key(issue))).font(DSFont.caption).foregroundStyle(DSColor.error)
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
