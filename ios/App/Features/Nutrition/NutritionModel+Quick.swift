import DataKit
import Foundation

/// What was just added or deleted, for the few seconds in which it can be taken back.
struct FoodUndo: Identifiable, Equatable {
    enum Kind: Equatable {
        case added([UUID])
        case deleted(FoodEntryInput)
    }

    let id = UUID()
    let kind: Kind
    let name: String
    let expiresAt = Date().addingTimeInterval(8)

    var isAddition: Bool { if case .added = kind { true } else { false } }
}

/// Logging in one touch, and taking it back.
extension NutritionModel {
    /// Saves all of `foods` or none of them.
    func log(_ foods: [FoodEntryInput], named name: String) async -> Bool {
        var ids: [UUID] = []
        for food in foods {
            guard let saved = await add(food) else {
                for id in ids { await delete(id: id) }
                return false
            }
            ids.append(saved.id)
        }
        guard !ids.isEmpty else { return false }
        undo = FoodUndo(kind: .added(ids), name: name)
        return true
    }

    func remove(_ entry: FoodEntrySnapshot) async -> Bool {
        guard await delete(id: entry.id) else { return false }
        undo = FoodUndo(kind: .deleted(entry.input), name: entry.input.name)
        return true
    }

    func takeBack() async {
        guard let undo else { return }
        self.undo = nil
        switch undo.kind {
        case .added(let ids): for id in ids { await delete(id: id) }
        case .deleted(let input): _ = await save(input)
        }
    }
}

/// "350", "350 kcal" or "350 kalori" typed into the search: somebody who knows the number needs no list.
enum TypedCalories {
    static let allowed = 1...5000

    static func parse(_ text: String) -> Int? {
        let terms = text.trimmingCharacters(in: .whitespaces).lowercased()
        let digits = terms.prefix(while: \.isNumber)
        let unit = terms.dropFirst(digits.count).trimmingCharacters(in: .whitespaces)
        guard let number = Int(digits), allowed.contains(number), ["", "k", "kc", "kca", "kcal", "cal", "kal", "kalori", "calories"].contains(unit)
        else { return nil }
        return number
    }
}
