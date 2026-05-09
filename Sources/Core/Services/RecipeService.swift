import Foundation

struct RecipeIngredient: Codable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let quantity: String
    let inFridge: Bool

    init(id: UUID = UUID(), name: String, quantity: String, inFridge: Bool) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.inFridge = inFridge
    }
}

struct DetailedRecipe: Codable, Hashable {
    let title: String
    let summary: String
    let cookTimeMinutes: Int
    let servings: Int
    let ingredients: [RecipeIngredient]
    let steps: [String]
    let tips: [String]
    let imageURL: URL?
}

@MainActor
enum RecipeService {
    private static let cacheKey = "detailedRecipes.cache.v2"
    // Stored shape: [normalizedTitle: CachedRecipe]

    private struct CachedIngredient: Codable {
        let name: String
        let quantity: String
    }

    private struct CachedRecipe: Codable {
        let title: String
        let summary: String
        let cookTimeMinutes: Int
        let servings: Int
        let ingredients: [CachedIngredient]
        let steps: [String]
        let tips: [String]
        let imageURLString: String?
    }

    static func fetchRecipe(
        title: String,
        inventoryItems: [Item],
        force: Bool = false
    ) async throws -> DetailedRecipe {
        let key = normalize(title)

        if !force, let cached = readCache(key: key) {
            return materialize(cached: cached, inventoryItems: inventoryItems)
        }

        let settings = AppSettings.shared
        let inventoryLine = inventoryItems
            .map { $0.name }
            .joined(separator: ", ")
        let diet = settings.diet.isEmpty ? "no restrictions" : settings.diet
        let cuisines = settings.likedCuisines.joined(separator: ", ")

        let system = """
        You write detailed recipes as a single JSON object. No prose, no markdown fences.

        Schema:
        {
          "title": "short canonical title, lowercase",
          "summary": "one-sentence description",
          "cook_time_minutes": integer,
          "servings": integer (must equal the household size),
          "ingredients": [
            { "name": "canonical singular lowercase", "quantity": "1 lb" or "2 ea" or "to taste" }
          ],
          "steps": ["clear actionable step", ...],
          "tips": ["optional tip", ...]
        }

        RULES:
        - Scale all ingredient quantities to feed the household exactly.
        - Respect diet hard rules.
        - Keep total cook time within the user's max if possible.
        - 5-12 steps, written as an experienced home cook would say them.
        - Use canonical singular lowercase ingredient names.
        - Output ONLY the JSON object.
        """

        let user = """
        Recipe to write: \(title)
        Available in fridge/pantry: \(inventoryLine.isEmpty ? "(empty)" : inventoryLine)
        Household size: \(settings.householdSize)
        Diet / dislikes: \(diet)
        Liked cuisines: \(cuisines.isEmpty ? "any" : cuisines)
        Max cook time: \(settings.cookTimeMaxMinutes) min
        """

        let raw = try await LLMClient.shared.complete(system: system, user: user, temperature: 0.3)
        let cleaned = raw
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8) else {
            throw LLMClient.LLMError.decode(cleaned)
        }

        struct Raw: Decodable {
            let title: String
            let summary: String?
            let cook_time_minutes: Int?
            let servings: Int?
            let ingredients: [Ing]?
            let steps: [String]?
            let tips: [String]?
            struct Ing: Decodable {
                let name: String
                let quantity: String?
            }
        }

        let parsed: Raw
        do {
            parsed = try JSONDecoder().decode(Raw.self, from: data)
        } catch {
            throw LLMClient.LLMError.decode(cleaned)
        }

        // Find a cover image via TheMealDB search (best-effort; no key needed).
        let imageURL = await lookupImage(for: title)

        let cached = CachedRecipe(
            title: parsed.title,
            summary: parsed.summary ?? "",
            cookTimeMinutes: parsed.cook_time_minutes ?? 30,
            servings: parsed.servings ?? settings.householdSize,
            ingredients: (parsed.ingredients ?? []).map {
                CachedIngredient(
                    name: IngredientNormalizer.normalize($0.name),
                    quantity: ($0.quantity ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                )
            },
            steps: parsed.steps ?? [],
            tips: parsed.tips ?? [],
            imageURLString: imageURL?.absoluteString
        )
        writeCache(cached, key: key)
        return materialize(cached: cached, inventoryItems: inventoryItems)
    }

    static func clearCache(forTitle title: String) {
        let key = normalize(title)
        var dict = readCacheDict()
        dict.removeValue(forKey: key)
        writeCacheDict(dict)
    }

    // MARK: - Helpers

    private static func materialize(cached: CachedRecipe, inventoryItems: [Item]) -> DetailedRecipe {
        let inventorySet = Set(inventoryItems.map { IngredientNormalizer.normalize($0.name) })
        let ingredients = cached.ingredients.map { ing -> RecipeIngredient in
            RecipeIngredient(
                name: ing.name,
                quantity: ing.quantity,
                inFridge: inventorySet.contains(ing.name)
            )
        }
        return DetailedRecipe(
            title: cached.title,
            summary: cached.summary,
            cookTimeMinutes: cached.cookTimeMinutes,
            servings: cached.servings,
            ingredients: ingredients,
            steps: cached.steps,
            tips: cached.tips,
            imageURL: cached.imageURLString.flatMap { URL(string: $0) }
        )
    }

    private static func lookupImage(for title: String) async -> URL? {
        // Try full title first.
        let full = await MealDBClient.shared.search(name: title)
        if let m = full.first, let url = m.thumbURL { return url }
        // Try last two words (often the dish without modifiers).
        let words = title.split(separator: " ").map(String.init)
        if words.count >= 2 {
            let tail = words.suffix(2).joined(separator: " ")
            let tailMatches = await MealDBClient.shared.search(name: tail)
            if let m = tailMatches.first, let url = m.thumbURL { return url }
        }
        // Try last word alone.
        if let last = words.last {
            let lastMatches = await MealDBClient.shared.search(name: last)
            return lastMatches.first?.thumbURL
        }
        return nil
    }

    private static func normalize(_ title: String) -> String {
        title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func readCacheDict() -> [String: CachedRecipe] {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let dict = try? JSONDecoder().decode([String: CachedRecipe].self, from: data) else {
            return [:]
        }
        return dict
    }

    private static func writeCacheDict(_ dict: [String: CachedRecipe]) {
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private static func readCache(key: String) -> CachedRecipe? {
        readCacheDict()[key]
    }

    private static func writeCache(_ recipe: CachedRecipe, key: String) {
        var dict = readCacheDict()
        dict[key] = recipe
        writeCacheDict(dict)
    }
}
