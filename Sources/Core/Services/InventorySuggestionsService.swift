import Foundation

struct InventoryRecipe: Identifiable, Codable, Hashable {
    let id: UUID
    let title: String
    let usesFromInventory: [String]
    let needsToBuy: [String]
    let cookTimeMinutes: Int
    let summary: String

    init(
        id: UUID = UUID(),
        title: String,
        usesFromInventory: [String],
        needsToBuy: [String],
        cookTimeMinutes: Int,
        summary: String
    ) {
        self.id = id
        self.title = title
        self.usesFromInventory = usesFromInventory
        self.needsToBuy = needsToBuy
        self.cookTimeMinutes = cookTimeMinutes
        self.summary = summary
    }
}

@MainActor
enum InventorySuggestionsService {
    private static let cacheKey = "inventorySuggestions.cache.v3"
    // Stored shape: [hash: [InventoryRecipe]]

    static func suggest(
        items: [Item],
        slot: MealSlot? = nil,
        force: Bool = false
    ) async throws -> [InventoryRecipe] {
        guard !items.isEmpty else { return [] }

        let settings = AppSettings.shared
        let hash = inputHash(items: items, settings: settings, slot: slot)

        if !force, let cached = readCache(forHash: hash) {
            return cached
        }

        let inventoryLine = items.map { item -> String in
            let q = item.quantity == floor(item.quantity)
                ? String(Int(item.quantity))
                : String(format: "%.1f", item.quantity)
            return "\(q) \(item.unit) \(item.name)"
        }.joined(separator: ", ")

        let diet = settings.diet.isEmpty ? "no restrictions" : settings.diet
        let cuisines = settings.likedCuisines.joined(separator: ", ")
        let cookTime = settings.cookTimeMaxMinutes
        let household = settings.householdSize
        let slotHint = slot.map { slotPromptHint(for: $0) } ?? ""

        let system = """
        You suggest 5 recipes the user can cook using mostly what's already in their fridge/pantry.
        Output ONLY a JSON array of 5 objects. No prose, no markdown fences.
        Each object:
          "title": short canonical recipe name, lowercase (e.g. "chicken stir fry")
          "uses_from_inventory": array of inventory item names this recipe uses, canonical singular lowercase
          "needs_to_buy": array of additional ingredients to buy, canonical singular lowercase (empty array if none)
          "cook_time_minutes": integer estimate
          "summary": one short sentence describing the recipe

        RULES:
        - Prioritize recipes that maximize use of what's on hand. The first 2-3 should require nothing extra.
        - Respect diet hard rules.
        - Lean into liked cuisines when possible.
        - Cook time should fit within the user's max.
        - Use canonical singular lowercase ingredient names so the shopping list can aggregate (e.g. "tomato" not "tomatoes").
        \(slotHint.isEmpty ? "" : "- " + slotHint)
        """
        let user = """
        Inventory: \(inventoryLine)
        Diet / dislikes: \(diet)
        Liked cuisines: \(cuisines.isEmpty ? "any" : cuisines)
        Max cook time: \(cookTime) min
        Household size: \(household) (scale quantities to feed this many)
        """

        let raw = try await LLMClient.shared.complete(system: system, user: user, temperature: 0.4)
        let cleaned = raw
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8) else {
            throw LLMClient.LLMError.decode(cleaned)
        }

        struct Raw: Decodable {
            let title: String
            let uses_from_inventory: [String]?
            let needs_to_buy: [String]?
            let cook_time_minutes: Int?
            let summary: String?
        }

        let raws: [Raw]
        do {
            raws = try JSONDecoder().decode([Raw].self, from: data)
        } catch {
            throw LLMClient.LLMError.decode(cleaned)
        }

        let recipes = raws.map {
            InventoryRecipe(
                title: $0.title,
                usesFromInventory: ($0.uses_from_inventory ?? []).map { $0.lowercased() },
                needsToBuy: ($0.needs_to_buy ?? []).map { $0.lowercased() },
                cookTimeMinutes: $0.cook_time_minutes ?? 30,
                summary: $0.summary ?? ""
            )
        }

        writeCache(recipes, hash: hash)
        return recipes
    }

    // MARK: - Slot prompt hints

    private static func slotPromptHint(for slot: MealSlot) -> String {
        switch slot {
        case .breakfast: return "Only suggest BREAKFAST options (eggs, oatmeal, pancakes, smoothies, yogurt bowls, breakfast burritos, etc.)."
        case .lunch: return "Only suggest LUNCH options (sandwiches, wraps, grain bowls, salads, soups, light mains)."
        case .dinner: return "Only suggest DINNER options (proteins + sides, hearty mains, sheet-pan meals, pastas, stir fries, roasts)."
        case .snack: return "Only suggest SNACK options (small bites, dips with veg, hummus + crackers, fruit + nuts, energy balls)."
        }
    }

    // MARK: - Cache

    private static func readCache(forHash hash: String) -> [InventoryRecipe]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let dict = try? JSONDecoder().decode([String: [InventoryRecipe]].self, from: data) else {
            return nil
        }
        return dict[hash]
    }

    private static func writeCache(_ recipes: [InventoryRecipe], hash: String) {
        var dict: [String: [InventoryRecipe]] = [:]
        if let data = UserDefaults.standard.data(forKey: cacheKey) {
            dict = (try? JSONDecoder().decode([String: [InventoryRecipe]].self, from: data)) ?? [:]
        }
        dict[hash] = recipes
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private static func inputHash(items: [Item], settings: AppSettings, slot: MealSlot?) -> String {
        let inv = items
            .map { "\($0.name)|\($0.quantity)|\($0.unit)" }
            .sorted()
            .joined(separator: ",")
        let prefs = "\(settings.diet)|\(settings.likedCuisinesRaw)|\(settings.cookTimeMaxMinutes)|\(settings.householdSize)|\(slot?.rawValue ?? "any")"
        return "\(inv)::\(prefs)"
    }
}
