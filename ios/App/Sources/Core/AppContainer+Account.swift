import DataKit
import Foundation

extension AppContainer {
    func makeAccountModel(userId: UUID) -> AccountModel {
        AccountModel(
            userId: userId,
            service: accountService,
            confirmationWord: DeleteConfirmation.word(for: language.effectiveLocale()),
            beforeDeletion: { [contribution] in try? await contribution?.withdraw(userId: userId) },
            onDeleted: { [weak self] in
                await self?.signOut()
                self?.guestStore.removeSettings(of: userId)
                self?.forgetStores(of: userId)
            }
        )
    }

    /// The settings of this user changed or went away underneath the stores that hold them.
    func forgetStores(of userId: UUID) {
        planStores[userId] = nil
        goalStores[userId] = nil
    }
}
