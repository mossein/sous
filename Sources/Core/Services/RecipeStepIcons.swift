import SwiftUI

/// Best-effort mapping from a cooking instruction text to an SF Symbol + accent color
/// so each method step has a unique visual cue without generated images.
enum RecipeStepIcons {
    struct Visual {
        let icon: String
        let tint: Color
    }

    static func visual(for stepText: String) -> Visual {
        let s = stepText.lowercased()

        for entry in mapping {
            if entry.keywords.contains(where: { s.contains($0) }) {
                return entry.visual
            }
        }
        return Visual(icon: "circle", tint: .secondary)
    }

    private struct Entry {
        let keywords: [String]
        let visual: Visual
    }

    /// Order matters: more specific phrases first.
    private static let mapping: [Entry] = [
        // Time / waiting
        Entry(keywords: ["marinate", "let sit", "let stand", "let it rest", "rest for"],
              visual: Visual(icon: "clock.fill", tint: .indigo)),
        Entry(keywords: ["chill", "refrigerate", "cool down"],
              visual: Visual(icon: "snowflake", tint: .cyan)),
        Entry(keywords: ["freeze"],
              visual: Visual(icon: "snowflake", tint: .blue)),

        // Heat / cooking
        Entry(keywords: ["preheat"],
              visual: Visual(icon: "thermometer.medium", tint: .red)),
        Entry(keywords: ["bake", "oven", "roast"],
              visual: Visual(icon: "flame.fill", tint: .orange)),
        Entry(keywords: ["grill", "broil", "char"],
              visual: Visual(icon: "flame.fill", tint: .red)),
        Entry(keywords: ["saute", "sauté", "fry", "sear", "brown"],
              visual: Visual(icon: "frying.pan.fill", tint: .orange)),
        Entry(keywords: ["boil", "simmer", "poach"],
              visual: Visual(icon: "drop.degreesign.fill", tint: .blue)),
        Entry(keywords: ["heat", "warm"],
              visual: Visual(icon: "flame", tint: .orange)),

        // Knife work
        Entry(keywords: ["chop", "dice", "mince", "cut", "slice", "julienne"],
              visual: Visual(icon: "scissors", tint: .gray)),
        Entry(keywords: ["peel"],
              visual: Visual(icon: "leaf", tint: .green)),
        Entry(keywords: ["grate", "shred"],
              visual: Visual(icon: "rectangle.grid.3x2.fill", tint: .gray)),

        // Mix / combine
        Entry(keywords: ["whisk", "beat"],
              visual: Visual(icon: "tornado", tint: .yellow)),
        Entry(keywords: ["stir", "mix", "combine", "fold", "toss"],
              visual: Visual(icon: "arrow.triangle.2.circlepath", tint: .accentColor)),
        Entry(keywords: ["blend", "puree", "process"],
              visual: Visual(icon: "cylinder.split.1x2.fill", tint: .purple)),
        Entry(keywords: ["knead", "roll out", "shape"],
              visual: Visual(icon: "hand.draw.fill", tint: .brown)),
        Entry(keywords: ["mash"],
              visual: Visual(icon: "circle.grid.3x3.fill", tint: .yellow)),

        // Liquid / pouring / seasoning
        Entry(keywords: ["pour", "drizzle", "add liquid"],
              visual: Visual(icon: "drop.fill", tint: .blue)),
        Entry(keywords: ["season", "salt", "pepper", "sprinkle", "dust"],
              visual: Visual(icon: "sparkles", tint: .yellow)),
        Entry(keywords: ["taste", "adjust"],
              visual: Visual(icon: "mouth.fill", tint: .pink)),
        Entry(keywords: ["wash", "rinse", "drain", "strain"],
              visual: Visual(icon: "drop", tint: .blue)),

        // Misc
        Entry(keywords: ["measure"],
              visual: Visual(icon: "ruler", tint: .gray)),
        Entry(keywords: ["crack", "egg"],
              visual: Visual(icon: "oval.fill", tint: .yellow)),
        Entry(keywords: ["transfer", "place", "arrange", "lay"],
              visual: Visual(icon: "tray.fill", tint: .gray)),
        Entry(keywords: ["cover"],
              visual: Visual(icon: "lid.fill", tint: .gray)),
        Entry(keywords: ["uncover", "remove"],
              visual: Visual(icon: "tray", tint: .gray)),
        Entry(keywords: ["serve", "plate", "garnish"],
              visual: Visual(icon: "fork.knife", tint: .accentColor)),

        // Generic prep
        Entry(keywords: ["prepare", "prep"],
              visual: Visual(icon: "checklist", tint: .secondary))
    ]
}
