import Foundation
import SwiftData
import UIKit

// MARK: - Public chat message type

struct ChatMessage: Identifiable, Equatable {
    enum Role: String { case user, assistant, system, tool }
    let id = UUID()
    var role: Role
    var text: String
    var imageDataB64: [String] = []
    var isError: Bool = false
    var toolIcon: String? = nil
}

// MARK: - The agent

@MainActor
@Observable
final class SousAgent {
    private let context: ModelContext

    var visibleMessages: [ChatMessage] = []
    var isThinking: Bool = false

    // Internal API conversation history (system + user + assistant + tool messages)
    private var apiMessages: [[String: Any]] = []

    init(context: ModelContext) {
        self.context = context
        resetConversation()
    }

    func resetConversation() {
        visibleMessages.removeAll()
        let today = ISO8601DateFormatter.dateOnly.string(from: Date())
        let household = AppSettings.shared.householdSize
        let diet = AppSettings.shared.diet.isEmpty ? "no specific dietary restrictions" : AppSettings.shared.diet
        let taste = RecommendationEngine.tasteSummary(context: context)
        let tasteLine = taste.isEmpty ? "" : "\nTaste signals from past swipes: \(taste). Lean into the likes; avoid the dislikes."
        let system = """
        You are Sous, a personal kitchen assistant living inside an iOS app.
        You help the user manage what's in their fridge/pantry and plan meals on a calendar.

        Today is \(today). User's local timezone is \(TimeZone.current.identifier).
        Household size: \(household). ALWAYS scale recipe ingredient quantities to feed \(household) \(household == 1 ? "person" : "people").
        Diet / dislikes: \(diet).\(tasteLine)

        INGREDIENT FORMAT RULES (critical — the shopping list aggregates by these strings):
        - Use canonical singular lowercase names. Never plural.
          GOOD: "tomato", "onion", "ground beef", "chicken thigh"
          BAD:  "tomatoes", "onions", "Tomatoes", "Ground Beefs"
        - Format each ingredient as "<qty> <unit> <name>" when you can:
            qty   = a number, e.g. 1, 0.5, 2
            unit  = one of: ea, lb, oz, g, kg, ml, L, gal, qt, pt, ct, cup, tbsp, tsp, clove, head, bunch, can, jar, pkg
            name  = canonical singular lowercase ingredient
          Examples: "1 lb ground beef", "2 ea onion", "0.5 cup olive oil", "3 clove garlic"
        - If quantity isn't meaningful (salt, pepper, oil to taste), just write the bare name: "salt", "black pepper".
        - Be CONSISTENT: if two meals share an ingredient, use the exact same name and unit so the shopping list can sum quantities.
        - Inventory tool item names follow the same canonical-singular-lowercase rule.

        ALWAYS prefer using the provided tools to make changes. Do not just describe what you'd do — actually call the tool.
        When the user describes a meal in natural language (e.g. "tacos tomorrow night"), call add_meal with reasonable defaults.
        When the user uploads a photo of groceries / a fridge / a receipt, call add_inventory_items with what you see.
        When the user is vague, make reasonable assumptions and tell them what you assumed.
        Keep replies short and friendly. After a tool call, briefly summarize what you did.
        """
        apiMessages = [["role": "system", "content": system]]
    }

    func send(text: String, images: [UIImage] = []) async {
        let imageB64s = images.compactMap { $0.jpegData(compressionQuality: 0.7)?.base64EncodedString() }
        let visible = ChatMessage(role: .user, text: text, imageDataB64: imageB64s)
        visibleMessages.append(visible)

        // Build content for API
        var content: Any = text
        if !imageB64s.isEmpty {
            var parts: [[String: Any]] = []
            if !text.isEmpty {
                parts.append(["type": "text", "text": text])
            }
            for b64 in imageB64s {
                parts.append([
                    "type": "image_url",
                    "image_url": ["url": "data:image/jpeg;base64,\(b64)"]
                ])
            }
            content = parts
        }
        apiMessages.append(["role": "user", "content": content])

        isThinking = true
        defer { isThinking = false }

        do {
            try await runToolLoop()
        } catch {
            visibleMessages.append(ChatMessage(role: .assistant, text: "Error: \(error.localizedDescription)", isError: true))
        }
    }

    // MARK: - Tool-call loop

    private func runToolLoop() async throws {
        for _ in 0..<6 { // hard cap to avoid runaway
            let response = try await callGrok()

            // Append the raw assistant message (with tool_calls) to history
            var asst: [String: Any] = ["role": "assistant"]
            if let content = response.content { asst["content"] = content }
            else { asst["content"] = NSNull() }
            if let toolCalls = response.rawToolCalls { asst["tool_calls"] = toolCalls }
            apiMessages.append(asst)

            // If there were tool calls, execute them and loop
            if let toolCalls = response.toolCalls, !toolCalls.isEmpty {
                for call in toolCalls {
                    let (icon, label) = friendlyToolLabel(call)
                    visibleMessages.append(ChatMessage(role: .tool, text: label, toolIcon: icon))
                    let result = await execute(call)
                    apiMessages.append([
                        "role": "tool",
                        "tool_call_id": call.id,
                        "content": result
                    ])
                }
                continue
            }

            // No more tool calls → final assistant text
            let finalText = (response.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !finalText.isEmpty {
                visibleMessages.append(ChatMessage(role: .assistant, text: finalText))
            } else {
                visibleMessages.append(ChatMessage(role: .assistant, text: "(done)"))
            }
            return
        }
        visibleMessages.append(ChatMessage(role: .assistant, text: "Stopped after too many tool calls.", isError: true))
    }

    // MARK: - Network

    private struct GrokResponse {
        let content: String?
        let toolCalls: [ToolCall]?
        let rawToolCalls: [[String: Any]]?
    }

    private struct ToolCall {
        let id: String
        let name: String
        let arguments: String // JSON string
    }

    private func callGrok() async throws -> GrokResponse {
        let key = AppSettings.shared.xaiAPIKey
        let model = AppSettings.shared.grokModel
        guard !key.isEmpty else { throw LLMClient.LLMError.missingAPIKey }

        var req = URLRequest(url: URL(string: "https://api.x.ai/v1/chat/completions")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 90

        let body: [String: Any] = [
            "model": model,
            "messages": apiMessages,
            "tools": SousTools.definitions,
            "tool_choice": "auto",
            "temperature": 0.3
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw LLMClient.LLMError.http(-1, "no http response") }
        guard (200..<300).contains(http.statusCode) else {
            let s = String(data: data, encoding: .utf8) ?? ""
            throw LLMClient.LLMError.http(http.statusCode, s)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any] else {
            throw LLMClient.LLMError.decode(String(data: data, encoding: .utf8) ?? "")
        }

        let content = message["content"] as? String
        let rawToolCalls = message["tool_calls"] as? [[String: Any]]
        let toolCalls: [ToolCall]? = rawToolCalls?.compactMap { tc in
            guard
                let id = tc["id"] as? String,
                let function = tc["function"] as? [String: Any],
                let name = function["name"] as? String,
                let args = function["arguments"] as? String
            else { return nil }
            return ToolCall(id: id, name: name, arguments: args)
        }
        return GrokResponse(content: content, toolCalls: toolCalls, rawToolCalls: rawToolCalls)
    }

    // MARK: - Tool execution

    private func execute(_ call: ToolCall) async -> String {
        let argsData = call.arguments.data(using: .utf8) ?? Data()
        let args = (try? JSONSerialization.jsonObject(with: argsData) as? [String: Any]) ?? [:]

        switch call.name {
        case "add_inventory_items":
            return addInventoryItems(args: args)
        case "remove_inventory_item":
            return removeInventoryItem(args: args)
        case "list_inventory":
            return listInventory()
        case "add_meal":
            return addMeal(args: args)
        case "remove_meal":
            return removeMeal(args: args)
        case "list_meals":
            return listMeals(args: args)
        case "mark_meal_consumed":
            return markMealConsumed(args: args)
        default:
            return jsonResult(["error": "unknown tool \(call.name)"])
        }
    }

    private func jsonResult(_ obj: Any) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    // MARK: - Inventory tools

    private func addInventoryItems(args: [String: Any]) -> String {
        guard let items = args["items"] as? [[String: Any]] else {
            return jsonResult(["error": "expected 'items' array"])
        }
        var added: [[String: Any]] = []
        for raw in items {
            let name = (raw["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            let qty = (raw["quantity"] as? Double) ?? Double(raw["quantity"] as? Int ?? 1)
            let unit = (raw["unit"] as? String) ?? "ea"
            let categoryRaw = (raw["category"] as? String) ?? "other"
            let category = FoodCategory.from(categoryRaw)

            var expiry: Date? = nil
            if let days = raw["expiry_days_from_now"] as? Int, days > 0 {
                expiry = Calendar.current.date(byAdding: .day, value: days, to: .now)
            }

            let item = Item(
                name: name.lowercased(),
                quantity: qty,
                unit: unit,
                category: category,
                estimatedExpiry: expiry
            )
            context.insert(item)
            added.append([
                "name": item.name, "quantity": item.quantity,
                "unit": item.unit, "category": category.rawValue
            ])
        }
        try? context.save()
        return jsonResult(["added": added.count, "items": added])
    }

    private func removeInventoryItem(args: [String: Any]) -> String {
        guard let match = (args["name"] as? String)?.lowercased(), !match.isEmpty else {
            return jsonResult(["error": "expected 'name'"])
        }
        let descriptor = FetchDescriptor<Item>()
        let all = (try? context.fetch(descriptor)) ?? []
        let toDelete = all.filter { $0.name.lowercased().contains(match) }
        for item in toDelete { context.delete(item) }
        try? context.save()
        return jsonResult(["removed": toDelete.count])
    }

    private func listInventory() -> String {
        let all = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        let payload = all.map { item -> [String: Any] in
            var d: [String: Any] = [
                "name": item.name,
                "quantity": item.quantity,
                "unit": item.unit,
                "category": item.category.rawValue
            ]
            if let e = item.estimatedExpiry {
                d["expiry"] = ISO8601DateFormatter.dateOnly.string(from: e)
            }
            return d
        }
        return jsonResult(["items": payload, "count": all.count])
    }

    // MARK: - Meal tools

    private func addMeal(args: [String: Any]) -> String {
        let dateStr = args["date"] as? String ?? ISO8601DateFormatter.dateOnly.string(from: .now)
        guard let day = ISO8601DateFormatter.dateOnly.date(from: dateStr) else {
            return jsonResult(["error": "invalid date '\(dateStr)', expected YYYY-MM-DD"])
        }
        let slotRaw = (args["slot"] as? String) ?? "dinner"
        let slot = MealSlot(rawValue: slotRaw) ?? .dinner
        let title = (args["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else {
            return jsonResult(["error": "expected non-empty 'title'"])
        }
        let ingredients = (args["ingredients"] as? [String]) ?? []

        let scheduleReminder = (args["schedule_reminder"] as? Bool) ?? true
        let cookTimeStr = args["cook_time_local"] as? String

        var reminderDate: Date? = nil
        var notifId: String? = nil
        if scheduleReminder {
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
            if let t = cookTimeStr, let parsed = parseHHMM(t) {
                comps.hour = parsed.0; comps.minute = parsed.1
            } else {
                comps.hour = slot.defaultHour; comps.minute = 0
            }
            if let when = Calendar.current.date(from: comps) {
                reminderDate = when
                let lead = AppSettings.shared.defaultCookLeadMinutes
                notifId = NotificationsService.scheduleCookReminder(
                    title: title, fireAt: when, leadMinutes: lead
                )
            }
        }

        let plan = MealPlan(
            date: Calendar.current.startOfDay(for: day),
            slot: slot,
            title: title.lowercased(),
            ingredients: ingredients,
            cookReminderAt: reminderDate,
            notificationId: notifId
        )
        context.insert(plan)
        try? context.save()

        var result: [String: Any] = [
            "added": true, "title": plan.title,
            "date": dateStr, "slot": slot.rawValue,
            "ingredient_count": ingredients.count
        ]
        if let r = reminderDate {
            result["reminder_at"] = ISO8601DateFormatter().string(from: r)
            result["lead_minutes"] = AppSettings.shared.defaultCookLeadMinutes
        }
        return jsonResult(result)
    }

    private func removeMeal(args: [String: Any]) -> String {
        let titleMatch = (args["title"] as? String)?.lowercased() ?? ""
        let dateStr = args["date"] as? String

        var preds: [(MealPlan) -> Bool] = []
        if !titleMatch.isEmpty { preds.append { $0.title.lowercased().contains(titleMatch) } }
        if let dateStr, let day = ISO8601DateFormatter.dateOnly.date(from: dateStr) {
            preds.append { Calendar.current.isDate($0.date, inSameDayAs: day) }
        }

        let all = (try? context.fetch(FetchDescriptor<MealPlan>())) ?? []
        let matches = all.filter { plan in preds.allSatisfy { $0(plan) } }
        for m in matches {
            NotificationsService.cancel(id: m.notificationId)
            context.delete(m)
        }
        try? context.save()
        return jsonResult(["removed": matches.count])
    }

    private func listMeals(args: [String: Any]) -> String {
        let startStr = args["start_date"] as? String
        let endStr = args["end_date"] as? String
        let cal = Calendar.current
        let start = startStr.flatMap { ISO8601DateFormatter.dateOnly.date(from: $0) } ?? cal.startOfDay(for: .now)
        let end = endStr.flatMap { ISO8601DateFormatter.dateOnly.date(from: $0) } ?? cal.date(byAdding: .day, value: 14, to: start) ?? .now

        let all = (try? context.fetch(FetchDescriptor<MealPlan>())) ?? []
        let inRange = all.filter { $0.date >= cal.startOfDay(for: start) && $0.date <= cal.startOfDay(for: end) }
            .sorted { $0.date < $1.date }
        let payload = inRange.map { plan -> [String: Any] in
            var d: [String: Any] = [
                "date": ISO8601DateFormatter.dateOnly.string(from: plan.date),
                "slot": plan.slot.rawValue,
                "title": plan.title,
                "ingredients": plan.ingredients,
                "consumed": plan.consumed
            ]
            if let r = plan.cookReminderAt {
                d["reminder_at"] = ISO8601DateFormatter().string(from: r)
            }
            return d
        }
        return jsonResult(["meals": payload, "count": inRange.count])
    }

    private func markMealConsumed(args: [String: Any]) -> String {
        let titleMatch = (args["title"] as? String)?.lowercased() ?? ""
        let dateStr = args["date"] as? String
        let all = (try? context.fetch(FetchDescriptor<MealPlan>())) ?? []
        var updated = 0
        for plan in all {
            if !titleMatch.isEmpty && !plan.title.lowercased().contains(titleMatch) { continue }
            if let dateStr,
               let day = ISO8601DateFormatter.dateOnly.date(from: dateStr),
               !Calendar.current.isDate(plan.date, inSameDayAs: day) { continue }
            plan.consumed = true
            NotificationsService.cancel(id: plan.notificationId)
            updated += 1
        }
        try? context.save()
        return jsonResult(["updated": updated])
    }

    // MARK: - Helpers

    private func parseHHMM(_ s: String) -> (Int, Int)? {
        let parts = s.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return (h, m)
    }

    private func friendlyToolLabel(_ call: ToolCall) -> (String, String) {
        let argsData = call.arguments.data(using: .utf8) ?? Data()
        let args = (try? JSONSerialization.jsonObject(with: argsData) as? [String: Any]) ?? [:]

        switch call.name {
        case "add_meal":
            let title = (args["title"] as? String) ?? "meal"
            let date = (args["date"] as? String) ?? ""
            let slot = (args["slot"] as? String) ?? ""
            let where_ = [date, slot].filter { !$0.isEmpty }.joined(separator: " · ")
            return ("calendar.badge.plus", where_.isEmpty ? "Planning \(title)" : "Planning \(title) — \(where_)")
        case "remove_meal":
            let title = (args["title"] as? String) ?? "a meal"
            return ("trash", "Removing \(title)")
        case "list_meals":
            return ("magnifyingglass", "Checking the calendar")
        case "mark_meal_consumed":
            let title = (args["title"] as? String) ?? "a meal"
            return ("checkmark.circle", "Marking \(title) eaten")
        case "add_inventory_items":
            let count = (args["items"] as? [Any])?.count ?? 0
            return ("refrigerator.fill", "Adding \(count) item\(count == 1 ? "" : "s") to inventory")
        case "remove_inventory_item":
            let name = (args["name"] as? String) ?? "an item"
            return ("trash", "Removing \(name) from inventory")
        case "list_inventory":
            return ("magnifyingglass", "Checking inventory")
        default:
            return ("wand.and.stars", "Working on \(call.name)")
        }
    }
}

// MARK: - Date helper

extension ISO8601DateFormatter {
    static let dateOnly: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        return f
    }()
}

// MARK: - Tool definitions

enum SousTools {
    static var definitions: [[String: Any]] { [
        [
            "type": "function",
            "function": [
                "name": "add_inventory_items",
                "description": "Add one or more grocery items to the user's fridge/pantry inventory. Use when the user describes new groceries (typed or in a photo).",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "items": [
                            "type": "array",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "name": ["type": "string", "description": "Lowercase short name, e.g. 'whole milk', 'roma tomato'."],
                                    "quantity": ["type": "number"],
                                    "unit": ["type": "string", "enum": ["ea","lb","oz","g","kg","ml","L","gal","qt","pt","ct","pkg"]],
                                    "category": ["type": "string", "enum": ["produce","dairy","meat","seafood","pantry","frozen","beverage","bakery","snack","household","other"]],
                                    "expiry_days_from_now": ["type": "integer", "description": "Estimated days until it goes bad (rough). Omit if unsure."]
                                ],
                                "required": ["name"]
                            ]
                        ]
                    ],
                    "required": ["items"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "remove_inventory_item",
                "description": "Remove (or mark used) inventory items whose name contains a string.",
                "parameters": [
                    "type": "object",
                    "properties": ["name": ["type": "string"]],
                    "required": ["name"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "list_inventory",
                "description": "Return the current inventory as JSON. Useful when planning a meal.",
                "parameters": ["type": "object", "properties": [:]]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "add_meal",
                "description": "Plan a meal on a specific day. Pick a sensible date based on the user's phrasing (e.g. 'tomorrow night' → tomorrow, dinner). Generate a short ingredient list.",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "date": ["type": "string", "description": "YYYY-MM-DD in user's local timezone"],
                        "slot": ["type": "string", "enum": ["breakfast","lunch","dinner","snack"]],
                        "title": ["type": "string", "description": "Short meal title, e.g. 'chicken stir fry'."],
                        "ingredients": ["type": "array", "items": ["type": "string"]],
                        "cook_time_local": ["type": "string", "description": "Local mealtime as HH:MM 24h. If not specified, defaults by slot."],
                        "schedule_reminder": ["type": "boolean", "description": "Whether to set a cook-time push notification. Default true."]
                    ],
                    "required": ["date", "slot", "title"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "remove_meal",
                "description": "Remove a planned meal matching title and/or date.",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "date": ["type": "string", "description": "YYYY-MM-DD"]
                    ]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "list_meals",
                "description": "List planned meals in a date range (defaults to today + 14 days).",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "start_date": ["type": "string", "description": "YYYY-MM-DD"],
                        "end_date": ["type": "string", "description": "YYYY-MM-DD"]
                    ]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "mark_meal_consumed",
                "description": "Mark a planned meal as eaten (cancels its reminder).",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "date": ["type": "string", "description": "YYYY-MM-DD"]
                    ]
                ]
            ]
        ]
    ] }
}
