import Foundation
import SwiftData

enum FoodCategory: String, CaseIterable, Codable, Identifiable {
    case produce, dairy, meat, seafood, pantry, frozen, beverage, bakery, snack, household, other
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .produce: return "leaf"
        case .dairy: return "drop"
        case .meat: return "flame"
        case .seafood: return "fish"
        case .pantry: return "shippingbox"
        case .frozen: return "snowflake"
        case .beverage: return "cup.and.saucer"
        case .bakery: return "birthday.cake"
        case .snack: return "popcorn"
        case .household: return "house"
        case .other: return "circle"
        }
    }
    static func from(_ raw: String) -> FoodCategory {
        FoodCategory(rawValue: raw.lowercased()) ?? .other
    }
}

enum MealSlot: String, CaseIterable, Codable, Identifiable {
    case breakfast, lunch, dinner, snack
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var defaultHour: Int {
        switch self {
        case .breakfast: return 8
        case .lunch: return 12
        case .dinner: return 19
        case .snack: return 15
        }
    }
}

@Model
final class Item {
    var id: UUID
    var name: String
    var quantity: Double
    var unit: String
    var categoryRaw: String
    var addedAt: Date
    var estimatedExpiry: Date?
    var notes: String?

    var category: FoodCategory {
        get { FoodCategory.from(categoryRaw) }
        set { categoryRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        quantity: Double = 1,
        unit: String = "ea",
        category: FoodCategory = .other,
        addedAt: Date = Date(),
        estimatedExpiry: Date? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.categoryRaw = category.rawValue
        self.addedAt = addedAt
        self.estimatedExpiry = estimatedExpiry
        self.notes = notes
    }
}

@Model
final class TastePreference {
    var id: UUID
    var mealID: String
    var mealTitle: String
    var area: String?
    var category: String?
    var liked: Bool
    var seenAt: Date

    init(
        id: UUID = UUID(),
        mealID: String,
        mealTitle: String,
        area: String? = nil,
        category: String? = nil,
        liked: Bool,
        seenAt: Date = Date()
    ) {
        self.id = id
        self.mealID = mealID
        self.mealTitle = mealTitle
        self.area = area
        self.category = category
        self.liked = liked
        self.seenAt = seenAt
    }
}

@Model
final class MealPlan {
    var id: UUID
    var date: Date
    var slotRaw: String
    var title: String
    var ingredients: [String]
    var cookReminderAt: Date?
    var consumed: Bool
    var notificationId: String?

    var slot: MealSlot {
        get { MealSlot(rawValue: slotRaw) ?? .dinner }
        set { slotRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        date: Date,
        slot: MealSlot = .dinner,
        title: String,
        ingredients: [String] = [],
        cookReminderAt: Date? = nil,
        consumed: Bool = false,
        notificationId: String? = nil
    ) {
        self.id = id
        self.date = date
        self.slotRaw = slot.rawValue
        self.title = title
        self.ingredients = ingredients
        self.cookReminderAt = cookReminderAt
        self.consumed = consumed
        self.notificationId = notificationId
    }
}
