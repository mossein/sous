import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    var xaiAPIKey: String {
        didSet { UserDefaults.standard.set(xaiAPIKey, forKey: Keys.xaiAPIKey) }
    }

    var grokModel: String {
        didSet { UserDefaults.standard.set(grokModel, forKey: Keys.grokModel) }
    }

    var defaultCookLeadMinutes: Int {
        didSet { UserDefaults.standard.set(defaultCookLeadMinutes, forKey: Keys.cookLead) }
    }

    var householdSize: Int {
        didSet { UserDefaults.standard.set(householdSize, forKey: Keys.household) }
    }

    var diet: String {
        didSet { UserDefaults.standard.set(diet, forKey: Keys.diet) }
    }

    var likedCuisinesRaw: String {
        didSet { UserDefaults.standard.set(likedCuisinesRaw, forKey: Keys.likedCuisines) }
    }

    var cookTimeMaxMinutes: Int {
        didSet { UserDefaults.standard.set(cookTimeMaxMinutes, forKey: Keys.cookTimeMax) }
    }

    var hasOnboarded: Bool {
        didSet { UserDefaults.standard.set(hasOnboarded, forKey: Keys.hasOnboarded) }
    }

    private init() {
        let d = UserDefaults.standard
        let stored = d.string(forKey: Keys.xaiAPIKey) ?? ""
        self.xaiAPIKey = stored
        self.grokModel = d.string(forKey: Keys.grokModel) ?? "grok-4-fast-non-reasoning"
        self.defaultCookLeadMinutes = (d.object(forKey: Keys.cookLead) as? Int) ?? 90
        self.householdSize = (d.object(forKey: Keys.household) as? Int) ?? 1
        self.diet = d.string(forKey: Keys.diet) ?? ""
        self.likedCuisinesRaw = d.string(forKey: Keys.likedCuisines) ?? ""
        self.cookTimeMaxMinutes = (d.object(forKey: Keys.cookTimeMax) as? Int) ?? 30
        self.hasOnboarded = d.bool(forKey: Keys.hasOnboarded)
    }

    var hasAPIKey: Bool { !xaiAPIKey.isEmpty }

    var likedCuisines: [String] {
        likedCuisinesRaw
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private enum Keys {
        static let xaiAPIKey = "xaiAPIKey"
        static let grokModel = "grokModel"
        static let cookLead = "defaultCookLeadMinutes"
        static let household = "householdSize"
        static let diet = "diet"
        static let likedCuisines = "likedCuisinesRaw"
        static let cookTimeMax = "cookTimeMaxMinutes"
        static let hasOnboarded = "hasOnboarded"
    }
}
