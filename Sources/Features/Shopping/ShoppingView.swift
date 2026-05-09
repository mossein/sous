import SwiftUI
import SwiftData

struct ShoppingView: View {
    @Query private var inventory: [Item]
    @Query private var plans: [MealPlan]

    @State private var copiedToast = false

    var body: some View {
        NavigationStack {
            Group {
                if shoppingList.isEmpty {
                    ContentUnavailableView(
                        "Nothing to buy",
                        systemImage: "cart",
                        description: Text("Plan some meals on the Plan tab and your shopping list will appear here.")
                    )
                } else {
                    List {
                        ForEach(shoppingList, id: \.0) { (cat, items) in
                            Section {
                                ForEach(items, id: \.id) { item in
                                    ShoppingRow(item: item)
                                }
                            } header: {
                                Label(cat.label, systemImage: cat.icon)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Shop")
            .toolbar {
                if !shoppingList.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button {
                                copyToPasteboard()
                            } label: {
                                Label("Copy as text", systemImage: "doc.on.doc")
                            }
                            ShareLink(item: shareText) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if copiedToast {
                    Text("Copied")
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
            }
        }
    }

    // MARK: - Aggregation

    private var shoppingList: [(FoodCategory, [ShoppingLine])] {
        let inventoryNames = Set(inventory.map { IngredientNormalizer.normalize($0.name) })
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let upcoming = plans.filter { $0.date >= today && !$0.consumed }

        var byKey: [String: ShoppingLine] = [:]

        for plan in upcoming {
            for raw in plan.ingredients {
                let parsed = IngredientNormalizer.parse(raw)
                guard !parsed.name.isEmpty else { continue }
                if inventoryNames.contains(parsed.name) { continue }

                let key = "\(parsed.name)|\(parsed.unit ?? "")"
                if var existing = byKey[key] {
                    if let q = parsed.qty {
                        existing.qty = (existing.qty ?? 0) + q
                    }
                    existing.sources.insert(plan.title)
                    byKey[key] = existing
                } else {
                    byKey[key] = ShoppingLine(
                        name: parsed.name,
                        qty: parsed.qty,
                        unit: parsed.unit,
                        sources: [plan.title]
                    )
                }
            }
        }

        var byCat: [FoodCategory: [ShoppingLine]] = [:]
        for line in byKey.values {
            let cat = IngredientNormalizer.guessCategory(for: line.name)
            byCat[cat, default: []].append(line)
        }

        return FoodCategory.allCases.compactMap { cat in
            guard let arr = byCat[cat], !arr.isEmpty else { return nil }
            return (cat, arr.sorted { $0.name < $1.name })
        }
    }

    private var shareText: String {
        shoppingList.map { (cat, items) in
            "\(cat.label):\n" + items.map { "  - \($0.displayString)" }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    private func copyToPasteboard() {
        UIPasteboard.general.string = shareText
        withAnimation { copiedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation { copiedToast = false }
        }
    }
}

struct ShoppingLine: Identifiable {
    let id = UUID()
    var name: String
    var qty: Double?
    var unit: String?
    var sources: Set<String>

    var displayString: String {
        var parts: [String] = []
        if let q = qty {
            parts.append(formatQty(q))
        }
        if let u = unit, !u.isEmpty {
            parts.append(u)
        }
        parts.append(name)
        return parts.joined(separator: " ")
    }

    private func formatQty(_ v: Double) -> String {
        if v == floor(v) { return String(Int(v)) }
        return String(format: "%.2g", v)
    }
}

private struct ShoppingRow: View {
    let item: ShoppingLine
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.displayString)
            if item.sources.count > 1 {
                Text("for: \(item.sources.sorted().joined(separator: ", "))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Ingredient parsing / normalization

enum IngredientNormalizer {
    struct Parsed {
        var qty: Double?
        var unit: String?
        var name: String
    }

    static let knownUnits: Set<String> = [
        "ea","lb","lbs","oz","g","kg","ml","l",
        "gal","qt","pt","ct","cup","cups",
        "tbsp","tbs","tsp","clove","cloves",
        "head","heads","bunch","bunches","can","cans","jar","jars","pkg"
    ]

    static func parse(_ raw: String) -> Parsed {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Parsed(qty: nil, unit: nil, name: "") }

        // tokenize
        var tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var qty: Double? = nil
        var unit: String? = nil

        if let first = tokens.first, let parsedQty = parseQty(first) {
            qty = parsedQty
            tokens.removeFirst()
            if let second = tokens.first, knownUnits.contains(second.lowercased()) {
                unit = canonicalUnit(second)
                tokens.removeFirst()
            }
        }

        let name = normalize(tokens.joined(separator: " "))
        return Parsed(qty: qty, unit: unit, name: name)
    }

    private static func parseQty(_ s: String) -> Double? {
        // Plain double, e.g. "1", "0.5", "2"
        if let d = Double(s) { return d }
        // Fraction like "1/2"
        let parts = s.split(separator: "/")
        if parts.count == 2, let n = Double(parts[0]), let d = Double(parts[1]), d != 0 {
            return n / d
        }
        return nil
    }

    private static func canonicalUnit(_ raw: String) -> String {
        switch raw.lowercased() {
        case "lbs": return "lb"
        case "cups": return "cup"
        case "tbs": return "tbsp"
        case "cloves": return "clove"
        case "heads": return "head"
        case "bunches": return "bunch"
        case "cans": return "can"
        case "jars": return "jar"
        default: return raw.lowercased()
        }
    }

    /// Lowercase + strip simple English plural suffixes.
    static func normalize(_ s: String) -> String {
        let lower = s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lower.isEmpty else { return "" }

        if lower.hasSuffix("ies") && lower.count > 3 {
            return String(lower.dropLast(3)) + "y"
        }
        for suffix in ["ses", "xes", "ches", "shes"] {
            if lower.hasSuffix(suffix) && lower.count > suffix.count {
                return String(lower.dropLast(2))
            }
        }
        if lower.hasSuffix("s") && !lower.hasSuffix("ss") && lower.count > 2 {
            return String(lower.dropLast(1))
        }
        return lower
    }

    static func guessCategory(for ingredient: String) -> FoodCategory {
        let s = ingredient.lowercased()
        let map: [FoodCategory: [String]] = [
            .produce: ["onion","garlic","pepper","tomato","lettuce","spinach","carrot","potato","apple","banana","lemon","lime","avocado","cilantro","parsley","cucumber","broccoli","mushroom","ginger","kale","celery","corn","zucchini","squash","grape","berry","mango","orange","cabbage","scallion","green onion","jalapeno","leek","shallot","arugula","basil","mint","thyme","rosemary","sage"],
            .dairy: ["milk","cream","butter","cheese","yogurt","sour cream","mozzarella","parmesan","cheddar","feta","ricotta","cottage cheese","heavy cream"],
            .meat: ["chicken","beef","pork","turkey","sausage","bacon","ham","lamb","steak","ground","veal"],
            .seafood: ["shrimp","salmon","tuna","cod","tilapia","fish","scallop","crab","lobster"],
            .pantry: ["rice","pasta","flour","sugar","salt","pepper","oil","vinegar","sauce","bean","lentil","stock","broth","cumin","paprika","oat","cereal","honey","syrup","mustard","mayonnaise","ketchup","soy sauce","sesame oil","cornstarch","baking powder","baking soda","yeast","tomato sauce","tomato paste"],
            .frozen: ["frozen","ice cream","frozen pea","frozen berry"],
            .beverage: ["water","juice","soda","coffee","tea","beer","wine","sparkling water"],
            .bakery: ["bread","bun","bagel","tortilla","croissant","pita","naan"],
            .snack: ["chip","cookie","cracker","nut","granola","pretzel"]
        ]
        for (cat, words) in map {
            if words.contains(where: { s.contains($0) }) { return cat }
        }
        return .other
    }
}

#Preview {
    ShoppingView()
        .modelContainer(for: [Item.self, MealPlan.self], inMemory: true)
}
