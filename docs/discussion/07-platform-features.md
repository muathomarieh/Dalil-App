# 7. Platform features

## Apple Watch app (`DalilWatch/`, watchOS 26)

- **What it does:** browse places, open a place, and talk to the oryx voice guide from the wrist.
- **Code sharing:** the watch compiles a fixed list of the iPhone's files (models, place and AI
  services, design tokens, strings). Shared files must avoid iPhone-only APIs such as UIKit, AR and Rive.
- **Sign-in through the iPhone:** the phone asks the `watch-session` function for a one-time
  hashed token and sends it over **WatchConnectivity**. The watch verifies it and gets its **own**
  session with its own refresh token. The user never types a password on the watch.
- **Listening:** the watch records a short clip, and the server transcribes it (`ai-transcribe`).

## Widgets (`DalilWidgets/`, WidgetKit)

| Widget | Sizes | Opens |
|---|---|---|
| Place of the Day | Small, medium, large, Lock Screen rectangular and inline | That place (`dalil://place/<id>`) |
| Ask Dalil | Small, Lock Screen circular | The AI guide (`dalil://ask`) |
| Emergency | Small, Lock Screen circular | The Emergency screen (`dalil://emergency`) |
| Emergency control | Control Center and the Action button | The Emergency screen |

- **No network in widgets:** the app saves a small JSON snapshot and resized JPEG thumbnails into a
  shared **App Group** container. Widgets only read that.
- "Place of the Day" is the same for everyone on a given day and changes at local midnight. The
  calculation is deterministic: the number of days since a fixed date, modulo the number of places.
- **Deep links** (`dalil://…`) are handled in one place (`RootScreen`). Emergency works even when the
  user is signed out.

## Augmented reality

- **ARKit + RealityKit:** the user points the camera at a surface and a 3D model of the monument is
  placed on it. They can move, scale and reset it.
- Models are **USDZ** files in the `ar-models` storage bucket, downloaded when needed. A simple
  model built in code (a Treasury-style facade) is used until a real model exists.
- Viewing AR counts toward achievements (`record_ar_view`).

## Emergency

- A big red button calls **911**, Jordan's single number for police, ambulance and fire.
  No other numbers are shown, because they couldn't be verified from official sources.
- Shows the user's **current location** (coordinates and street address) to read out or share
  (message and Apple Maps link).
- Lists **nearby hospitals** from Apple Maps (a points-of-interest search and a text search,
  merged, with real hospitals ranked above clinics), each with call and directions buttons.
- Reachable from the SOS button on the Explore screen, from Settings, from the widgets and from Control Center.
- Location permission is asked **only here**, "while using the app".

## Accessibility

| Feature | How |
|---|---|
| Dynamic Type | All text uses system text styles. At accessibility sizes, rows stack vertically and fixed rows scroll sideways |
| In-app text size | Settings → Accessibility: a minimum text size (Large / Larger / Largest) on top of the system size |
| Bold text | In-app toggle, applied as a window-scene trait so every view renders bold |
| Reduce motion | In-app toggle or the system setting. Animations (oryx bubble, card flips, order confirmation) are simplified |
| VoiceOver | Labels and hints on icons and custom controls, decorative images hidden |
| Tap targets | Main buttons use a shared minimum tap-target height (`Layout.minTapTarget`) |
| Colour | Light and dark mode colours from the asset catalog, sufficient contrast on the emergency button |
| Layout | Adaptive grids on iPad and Mac (several cards per row), equal-height info cards |

## Localization: Arabic and English

- **732 interface strings**, all translated to Arabic, in Xcode **String Catalogs** (`.xcstrings`).
- **Right-to-left layout** for Arabic. SwiftUI mirrors layouts automatically, and the code uses
  leading and trailing alignment instead of left and right.
- Place content, AI answers, narration and the voice guide all work in both languages. The AI
  replies in the question's language.
- `LocalizationTests` checks that every key in the app, Info.plist and watch catalogs has an Arabic
  translation, and that Arabic keeps the same format placeholders (`%@`, `%lld`) as English.

## Gamification

- XP, levels, titles, stamps and achievements, all **computed by the database** (triggers) when the
  user visits places, views AR, completes a photo challenge, posts or reviews.
- The client can't award itself XP (column grants and RLS stop it).

## Store (built, switched off for now)

The Store tab is hidden and every new account is a Traveler. The code, database and tests stay, so it can be switched back on.


- **Digital items** (AR tours, guides, subscription) are sold **only by Dalil, only through Apple
  In-App Purchase (StoreKit 2)**, as App Store rules require. The server verifies each purchase's signature.
- **Physical goods and experiences** come from Business sellers through a cart and checkout. The
  payment-provider design is pluggable, and production checkout stays off until a local provider
  (Tap, HyperPay or PayTabs) is chosen.
- Sellers have a **Seller Hub**: listings with photo upload, stats, and incoming orders to ship or deliver.
