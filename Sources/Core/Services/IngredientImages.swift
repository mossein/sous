import Foundation

/// TheMealDB exposes a free CDN of ingredient thumbnails at:
///   https://www.themealdb.com/images/ingredients/{name}.png
/// The image only exists for some common names; fall back gracefully when it 404s.
enum IngredientImages {
    static func url(for name: String, small: Bool = false) -> URL? {
        let normalized = IngredientNormalizer.normalize(name)
        guard !normalized.isEmpty else { return nil }
        // TheMealDB capitalizes, replaces spaces with %20, supports "-Small" suffix for thumbnails.
        let titleCased = normalized.capitalized
        let encoded = titleCased
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? titleCased
        let suffix = small ? "-Small" : ""
        return URL(string: "https://www.themealdb.com/images/ingredients/\(encoded)\(suffix).png")
    }
}
