# Sous

A personal-first iOS meal-and-grocery assistant for iOS 26. Built in SwiftUI with Liquid Glass, an xAI Grok agent doing tool calls against on-device SwiftData, TheMealDB for cover images, and a terminal-only build pipeline.

> **Status: shelved.** I built it to remove the "what should I cook tonight" decision tax. After a few weeks I just wasn't opening it. The honest reason isn't features — it's that the app never hooked into a moment that already existed in my week. Posting the source for reference; I'm not maintaining it.

## Screenshots

| Home (For You stack) | Onboarding | Home screen icon |
|---|---|---|
| ![Home](screenshots/01-home.png) | ![Onboarding](screenshots/03-onboarding.png) | ![Springboard](screenshots/02-springboard.png) |

## What's in here

- **Home** — Tinder-style swipe deck of recipe cards, biased by your declared cuisines + swipe history. Stats card shows `X / 21` planned meals for the week. Chat icon top-right opens a full Sous conversation.
- **Plan** — 14-day strip + per-slot cards (breakfast / lunch / dinner / snack). Tapping "Plan {slot}" opens an inventory-aware recommendation sheet, not a chat box.
- **Inventory** — manual add, photo + Walmart-receipt-PDF import via Grok vision, ingredient thumbnails from TheMealDB's free CDN, per-item detail sheet with "Cook with this" suggestions.
- **Shop** — auto-derived from planned meals minus inventory. Aggregates plurals (`tomato` + `tomatoes` → 2 tomato) and shares to anyone via the system share sheet.
- **Cook** — "Use what you have" recipe suggestions cached by inventory hash, plus today/upcoming planned meals.
- **Recipe Detail Sheet** — full Grok-generated recipe with cover image, in-fridge / to-buy ingredient tags with thumbnails, numbered method steps with SF Symbol icons that map to the cooking verb (knife for chop, flame for sear, snowflake for chill, etc.), and a Plan-it scheduler with conflict detection.
- **Sous chat agent** — Grok with tool calling: `add_meal`, `add_inventory_items`, `list_inventory`, `list_meals`, `mark_meal_consumed`, `remove_meal`, `remove_inventory_item`. Tool calls show inline as small status pills.
- **Notifications** — local cook-time pushes that deep-link into the recipe sheet on tap.

## Stack

- **iOS 26** SwiftUI, Liquid Glass (`glassEffect`, `GlassEffectContainer`)
- **SwiftData** for local storage (`Item`, `MealPlan`, `TastePreference`)
- **xAI Grok** (`grok-4-fast-non-reasoning`) for the agent + recipe generation
- **TheMealDB** (free public API) for cuisine browse + recipe / ingredient cover images
- **VisionKit + PDFKit** for barcode / receipt parsing
- **UserNotifications** + `UNUserNotificationCenterDelegate` for cook reminders

## Building

You need Xcode 26 and `xcodegen` (`brew install xcodegen`). All builds run from terminal — never open Xcode UI.

```bash
make gen      # regenerate Sous.xcodeproj from project.yml
make build    # build for connected iPhone
make install  # install on device
make run      # launch
make resign   # re-sign for the next 7 days (free Apple Dev team)
make doctor   # show detected device + signing team
```

For a fresh install on a new machine you'll need to:

1. Open Xcode once and sign into your Apple ID under Settings → Accounts (so the device-provisioning toolchain has credentials it can use).
2. Add your xAI Grok API key in the app's Settings tab (it's no longer baked in — see the original Git history if you're wondering why).
3. Plug in an iPhone running iOS 26 and run `make install run`.

## What I learned

- Personal-utility apps die from inventory drift, not feature poverty. Every feature downstream of "what's in your fridge" gets wrong within a week of you not maintaining it. The right architectural question is "what does this app know that the user can't get wrong?"
- Agent-with-tool-calls is genuinely the right shape for personal apps — natural language + the model writing into your data is way less friction than forms.
- iOS 26's `.glassEffect()` only looks right when there's content behind the glass to refract. On a solid black tab bar / empty area it disappears; you have to fall back to `.thickMaterial`.
- Grok via `/v1/chat/completions` is fully OpenAI-compatible for tools + vision; the newer `/v1/responses` is a separate API shape and not compatible with the same tool loop.
- `xcrun devicectl` for terminal-only iOS deploy works well, but the device UDID it returns is a different format than `xcodebuild` accepts — you need both.

## License

MIT. Use whatever you want.
