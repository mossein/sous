import Foundation

// Free API: https://www.themealdb.com/api.php
// v1 key "1" is the public test key — fine for personal use.

struct MealSummary: Identifiable, Codable, Hashable {
    let idMeal: String
    let strMeal: String
    let strMealThumb: String
    var id: String { idMeal }
    var thumbURL: URL? { URL(string: strMealThumb) }
}

struct MealDetail: Identifiable, Codable, Hashable {
    let idMeal: String
    let strMeal: String
    let strMealThumb: String
    let strArea: String?
    let strCategory: String?
    let strInstructions: String?

    let strIngredient1: String?
    let strIngredient2: String?
    let strIngredient3: String?
    let strIngredient4: String?
    let strIngredient5: String?
    let strIngredient6: String?
    let strIngredient7: String?
    let strIngredient8: String?
    let strIngredient9: String?
    let strIngredient10: String?
    let strIngredient11: String?
    let strIngredient12: String?
    let strIngredient13: String?
    let strIngredient14: String?
    let strIngredient15: String?
    let strIngredient16: String?
    let strIngredient17: String?
    let strIngredient18: String?
    let strIngredient19: String?
    let strIngredient20: String?

    let strMeasure1: String?
    let strMeasure2: String?
    let strMeasure3: String?
    let strMeasure4: String?
    let strMeasure5: String?
    let strMeasure6: String?
    let strMeasure7: String?
    let strMeasure8: String?
    let strMeasure9: String?
    let strMeasure10: String?
    let strMeasure11: String?
    let strMeasure12: String?
    let strMeasure13: String?
    let strMeasure14: String?
    let strMeasure15: String?
    let strMeasure16: String?
    let strMeasure17: String?
    let strMeasure18: String?
    let strMeasure19: String?
    let strMeasure20: String?

    var id: String { idMeal }
    var thumbURL: URL? { URL(string: strMealThumb) }

    var ingredientLines: [String] {
        let measures = [strMeasure1, strMeasure2, strMeasure3, strMeasure4, strMeasure5,
                        strMeasure6, strMeasure7, strMeasure8, strMeasure9, strMeasure10,
                        strMeasure11, strMeasure12, strMeasure13, strMeasure14, strMeasure15,
                        strMeasure16, strMeasure17, strMeasure18, strMeasure19, strMeasure20]
        let names = [strIngredient1, strIngredient2, strIngredient3, strIngredient4, strIngredient5,
                     strIngredient6, strIngredient7, strIngredient8, strIngredient9, strIngredient10,
                     strIngredient11, strIngredient12, strIngredient13, strIngredient14, strIngredient15,
                     strIngredient16, strIngredient17, strIngredient18, strIngredient19, strIngredient20]
        var out: [String] = []
        for (m, n) in zip(measures, names) {
            let nameClean = (n ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nameClean.isEmpty else { continue }
            let measureClean = (m ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if measureClean.isEmpty {
                out.append(nameClean.lowercased())
            } else {
                out.append("\(measureClean) \(nameClean.lowercased())")
            }
        }
        return out
    }
}

actor MealDBClient {
    static let shared = MealDBClient()

    private let base = URL(string: "https://www.themealdb.com/api/json/v1/1")!
    private var summariesCache: [String: [MealSummary]] = [:]
    private var detailsCache: [String: MealDetail] = [:]

    func summaries(forArea area: String) async -> [MealSummary] {
        let key = "area:\(area)"
        if let cached = summariesCache[key] { return cached }
        var components = URLComponents(url: base.appendingPathComponent("filter.php"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "a", value: area)]
        guard let url = components.url else { return [] }

        struct Resp: Decodable { let meals: [MealSummary]? }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(Resp.self, from: data)
            let result = decoded.meals ?? []
            summariesCache[key] = result
            return result
        } catch {
            return []
        }
    }

    /// Full-text search; returns MealDetail objects (the search endpoint includes ingredients + thumb).
    func search(name: String) async -> [MealDetail] {
        let key = "search:\(name.lowercased())"
        if let cached = detailsCache[key] { return [cached] }
        var components = URLComponents(url: base.appendingPathComponent("search.php"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "s", value: name)]
        guard let url = components.url else { return [] }

        struct Resp: Decodable { let meals: [MealDetail]? }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(Resp.self, from: data)
            let result = decoded.meals ?? []
            if let first = result.first { detailsCache[key] = first }
            return result
        } catch {
            return []
        }
    }

    func summaries(forCategory category: String) async -> [MealSummary] {
        let key = "cat:\(category)"
        if let cached = summariesCache[key] { return cached }
        var components = URLComponents(url: base.appendingPathComponent("filter.php"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "c", value: category)]
        guard let url = components.url else { return [] }

        struct Resp: Decodable { let meals: [MealSummary]? }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(Resp.self, from: data)
            let result = decoded.meals ?? []
            summariesCache[key] = result
            return result
        } catch {
            return []
        }
    }

    func details(id: String) async -> MealDetail? {
        if let cached = detailsCache[id] { return cached }
        var components = URLComponents(url: base.appendingPathComponent("lookup.php"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "i", value: id)]
        guard let url = components.url else { return nil }

        struct Resp: Decodable { let meals: [MealDetail]? }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(Resp.self, from: data)
            if let meal = decoded.meals?.first {
                detailsCache[id] = meal
                return meal
            }
        } catch { }
        return nil
    }

    func random() async -> MealDetail? {
        let url = base.appendingPathComponent("random.php")
        struct Resp: Decodable { let meals: [MealDetail]? }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(Resp.self, from: data)
            return decoded.meals?.first
        } catch {
            return nil
        }
    }
}
