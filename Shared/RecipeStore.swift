import Foundation
import Observation

@MainActor @Observable
final class RecipeStore {
    static let slots = 3
    private static let key = "recipes.v2"
    /// Earlier versions stored strength as 0, 1 (weak) or 2 (strong).
    private static let oldKey = "recipes"
    private(set) var items: [Recipe?]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var stored = Self.decode(defaults.data(forKey: Self.key))
        if stored == nil, let old = Self.decode(defaults.data(forKey: Self.oldKey)) {
            stored = old.map { recipe in
                guard var recipe else { return nil }
                recipe.adjustments.grain *= 5
                recipe.adjustments.colorChrome *= 5
                recipe.adjustments.chromeBlue *= 5
                return recipe
            }
        }
        items = stored ?? Array(repeating: nil, count: Self.slots)
    }

    private static func decode(_ data: Data?) -> [Recipe?]? {
        let items = data.flatMap { try? JSONDecoder().decode([Recipe?].self, from: $0) }
        return items?.count == slots ? items : nil
    }

    func save(_ recipe: Recipe, in slot: Int) {
        items[slot] = recipe
        defaults.set(try? JSONEncoder().encode(items), forKey: Self.key)
    }
}
