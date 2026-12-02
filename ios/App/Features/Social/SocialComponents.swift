import DataKit
import DesignSystem
import SwiftUI

/// A profile picture: the person's own photo or one of the bundled mascots, always a circle. `localImage` previews a
/// photo that is not uploaded yet.
struct AvatarView: View {
    let avatar: Avatar
    var size: CGFloat = 44
    var localImage: UIImage?
    @Environment(AppContainer.self) private var container

    var body: some View {
        content
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(DSColor.separator, lineWidth: 1))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        if let localImage {
            Image(uiImage: localImage).resizable().scaledToFill()
        } else if let path = avatar.photoPath, let url = container.social?.avatarURL(for: path) {
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFill() } else { mascot }
            }
        } else {
            mascot
        }
    }

    private var mascot: some View {
        Image("avatar_\(Mascot.resolved(avatar.mascot))").resizable().scaledToFill()
    }
}

/// Follow / request / following as one small capsule. Letting go of someone asks first.
struct FollowButton: View {
    let person: SocialPerson
    var isBusy = false
    let action: () -> Void
    @State private var confirmsUnfollow = false

    var body: some View {
        Button {
            if person.iFollow == .following { confirmsUnfollow = true } else { action() }
        } label: {
            Text(label)
                .font(DSFont.callout.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, Spacing.xs)
                .frame(minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .tint(person.iFollow == .none ? DSColor.accentFill : DSColor.surfaceOverlay)
        .foregroundStyle(person.iFollow == .none ? DSColor.onAccent : DSColor.textPrimary)
        .buttonBorderShape(.capsule)
        .disabled(isBusy)
        .confirmationDialog(
            Text("social.unfollow.confirm \(person.username)"), isPresented: $confirmsUnfollow, titleVisibility: .visible
        ) {
            Button("social.unfollow", role: .destructive, action: action)
        }
        .accessibilityIdentifier("follow-\(person.username)")
    }

    private var label: LocalizedStringKey {
        switch person.iFollow {
        case .none: person.followsMe ? "social.followback" : "social.follow"
        case .requested: "social.requested"
        case .following: "social.following"
        }
    }
}

/// Avatar, name and @username, with the follow button at the end unless the row is me. With `opensProfile` the
/// identity part (not the button) pushes the person's profile.
struct PersonRow: View {
    let person: SocialPerson
    var isBusy = false
    var opensProfile = false
    /// Off in the followers list, where everyone follows me by definition.
    var showsFollowsYou = true
    var onFollow: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.md) {
            if opensProfile {
                NavigationLink(value: ProfileRoute.person(person.id)) { identity }
                    .buttonStyle(.plain)
            } else {
                identity
            }
            Spacer(minLength: Spacing.sm)
            if let onFollow, !person.isMe {
                FollowButton(person: person, isBusy: isBusy, action: onFollow)
            }
        }
        .frame(minHeight: HitTarget.minimum + Spacing.sm)
    }

    private var identity: some View {
        HStack(spacing: Spacing.md) {
            AvatarView(avatar: person.avatar)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: person.displayName).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                Text(verbatim: "@\(person.username)").font(DSFont.caption).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                if showsFollowsYou, person.followsMe, !person.isMe {
                    Text("social.followsyou").font(DSFont.caption).foregroundStyle(DSColor.textTertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Social is off: says what joining shares and starts the profile form. Nothing is published until the user saves.
struct SocialJoinCard: View {
    let model: SocialModel
    @State private var showsForm = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("social.off.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Text("social.off.body").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            Button("social.off.cta") { showsForm = true }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(DSColor.accentFill)
                .foregroundStyle(DSColor.onAccent)
                .padding(.top, Spacing.xs)
                .accessibilityIdentifier("social-join")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .sheet(isPresented: $showsForm) { NavigationStack { SocialProfileForm(model: model, isNew: true) } }
        .accessibilityIdentifier("social-off")
    }
}
