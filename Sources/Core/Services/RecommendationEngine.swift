import Foundation
import SwiftData

struct RecommendedMeal: Identifiable, Hashable {
    let id: String
    let title: String
    let thumbURL: URL?
    let area: String
}

@MainActor
enum RecommendationEngine {
    static let allAreas: [String] = [
        "Italian", "Japanese", "Mexican", "Indian", "Chinese", "Thai",
        "French", "Greek", "Moroccan", "American", "Spanish", "Vietnamese",
        "Turkish", "British"
    ]

    static func nextBatch(context: ModelContext, count: Int = 24) async -> [RecommendedMeal] {
        let prefs = (try? context.fetch(FetchDescriptor<TastePreference>())) ?? []
        let seenIDs = Set(prefs.map { $0.mealID })
        let settings = AppSettings.shared

        let likedByArea = Dictionary(grouping: prefs.filter { $0.liked }) { $0.area ?? "" }
            .mapValues { $0.count }
        let dislikedByArea = Dictionary(grouping: prefs.filter { !$0.liked }) { $0.area ?? "" }
            .mapValues { $0.count }

        let diet = settings.diet.lowercased()
        let isVegan = diet.contains("vegan")
        let isVegetarian = !isVegan && diet.contains("vegetarian")

        // If on a strict diet, fetch from category endpoint instead of areas.
        if isVegan || isVegetarian {
            let category = isVegan ? "Vegan" : "Vegetarian"
            let summaries = await MealDBClient.shared.summaries(forCategory: category)
            let unseen = summaries.filter { !seenIDs.contains($0.idMeal) }
            return Array(unseen.shuffled().prefix(count)).map {
                RecommendedMeal(id: $0.idMeal, title: $0.strMeal, thumbURL: $0.thumbURL, area: category)
            }
        }

        // Otherwise: respect the user's onboarded cuisine preferences first;
        // fall back to the full set when they haven't picked any.
        let likedCuisines = settings.likedCuisines
        let activeAreas: [String] = likedCuisines.isEmpty ? allAreas : likedCuisines

        var pool: [RecommendedMeal] = []
        for area in activeAreas {
            let liked = likedByArea[area] ?? 0
            let disliked = dislikedByArea[area] ?? 0
            // Default 4 picks; +2 per like; -1 per dislike; floor 0.
            let take = max(0, 4 + liked * 2 - disliked)
            guard take > 0 else { continue }

            let summaries = await MealDBClient.shared.summaries(forArea: area)
            let unseen = summaries.filter { !seenIDs.contains($0.idMeal) }
            let picks = unseen.shuffled().prefix(take)
            for s in picks {
                pool.append(RecommendedMeal(
                    id: s.idMeal,
                    title: s.strMeal,
                    thumbURL: s.thumbURL,
                    area: area
                ))
            }
        }

        return Array(pool.shuffled().prefix(count))
    }

    static func tasteSummary(context: ModelContext) -> String {
        let prefs = (try? context.fetch(FetchDescriptor<TastePreference>())) ?? []
        let settings = AppSettings.shared

        var lines: [String] = []
        if !settings.likedCuisines.isEmpty {
            lines.append("declared preferred cuisines: \(settings.likedCuisines.joined(separator: ", ").lowercased())")
        }

        if !prefs.isEmpty {
            let likedByArea = Dictionary(grouping: prefs.filter { $0.liked }) { ($0.area ?? "unknown").lowercased() }
                .mapValues { $0.count }
            let dislikedByArea = Dictionary(grouping: prefs.filter { !$0.liked }) { ($0.area ?? "unknown").lowercased() }
                .mapValues { $0.count }

            let likes = likedByArea.sorted { $0.value > $1.value }
                .prefix(5)
                .map { "\($0.key) (\($0.value))" }
                .joined(separator: ", ")
            let dislikes = dislikedByArea.sorted { $0.value > $1.value }
                .prefix(5)
                .map { "\($0.key) (\($0.value))" }
                .joined(separator: ", ")

            if !likes.isEmpty { lines.append("swipe likes: \(likes)") }
            if !dislikes.isEmpty { lines.append("swipe dislikes: \(dislikes)") }
        }

        if settings.cookTimeMaxMinutes > 0 {
            lines.append("typical weeknight cook time: \(settings.cookTimeMaxMinutes) min")
        }

        return lines.joined(separator: ". ")
    }
}
