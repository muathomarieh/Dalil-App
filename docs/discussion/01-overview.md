# 1. Project overview

## The problem

Visitors to Jordan's heritage sites find site information spread across many websites. Most of it
is in one language, and there is no guide in their pocket that they can ask questions. Local
sellers and guides also have no simple way to offer their products or experiences to these visitors.

## The solution

Dalil is a bilingual (Arabic and English) mobile guide with three parts:

1. **Discover:** places, rich guide pages, narrated audio, AR models and an AI guide that answers questions.
2. **Engage:** a community feed, reviews, a photo challenge, achievements, XP and levels.
3. **Support:** an emergency screen (call 911, share your location, nearest hospitals), widgets,
   an Apple Watch companion, and a store for local experiences and goods.

## Target users

| User type | What they do |
|---|---|
| Traveler (default) | Explore places, ask the AI guide, post, collect achievements, buy |
| Business | Seller accounts for the Store. **Switched off for now:** every new account is a Traveler |
| Admin | Manages places, AR experiences and achievements (set by hand in the database, never through the app) |

## Main features

| Area | Feature |
|---|---|
| Explore | Cities and places, search, place details (photos, info cards, opening info), maps |
| Content | Guide text per place in Arabic and English. Narrated audio, voiced with ElevenLabs and stored in Supabase Storage |
| AI guide | Chat that streams its answer while the animated oryx mascot reacts. Grounded in Dalil's own guides (RAG) |
| Voice guide | A floating oryx you can talk to. Wake word "يا دليل" / "Hey Dalil". The wake word is heard on the device; questions are understood on the server and answered with a natural voice |
| AR | 3D monument models placed in the room through augmented reality |
| Photo challenge | Take a photo at the site. An on-device neural network checks that it is that place |
| Community | Posts with photos, likes, comments, hashtags, place reviews |
| Gamification | XP, levels, titles, stamps, achievements (all computed on the server) |
| Store | Digital items through Apple In-App Purchase, physical goods and experiences from Business sellers. **Built but switched off for now** (its tab is hidden) |
| Emergency | Big red button: call 911 (Jordan's unified number), show and share location, nearest hospitals |
| Widgets | Place of the Day, Ask Dalil, Emergency, a Control Center button |
| Apple Watch | Explore places and talk to the voice guide from the wrist |
| Accessibility | In-app text size, bold text and reduce motion settings, VoiceOver labels, large-text layouts |
| Account | Email and password, Sign in with Apple, Google Sign-In, full account deletion |

## Platforms

| Platform | Minimum version |
|---|---|
| iPhone and iPad | iOS / iPadOS 26 |
| Apple Watch | watchOS 26 |
| Home Screen / Lock Screen / Control Center | WidgetKit on iOS 26 |
| Website (landing, privacy policy, terms) | Static HTML and CSS |

## The project in numbers (21 December 2026)

| Measure | Value |
|---|---|
| Swift source, iPhone/iPad app | 296 files, about 29,300 lines |
| Swift source, Apple Watch app | 15 files, about 1,500 lines |
| Swift source, widgets | 5 files, about 400 lines |
| Unit tests (Swift Testing) | 25 files, about 5,050 lines, 239 `@Test` cases |
| UI tests (XCUITest) | 7 files |
| Database migrations (SQL) | 41 files, about 5,850 lines |
| Server functions (TypeScript, Deno) | 11 functions, about 2,600 lines |
| Database tables | 28 (24 public, 4 private) |
| Row-level security policies | 77 |
| SQL functions | 96 |
| Localized strings | 745, all with Arabic translations |
| Git history | 80 commits since 8 January 2026 |
| Live content | 3 heritage sites in depth (Petra, Qusayr Amra, Qasr Kharana) |

## Current status

- The backend is live on Supabase (region `eu-central-1`, Frankfurt).
- Build 1.0 (1) is uploaded to App Store Connect and available to testers through TestFlight.
- Not live yet: real payment provider for physical goods (the design is ready, checkout is
  switched off in production), the App Store in-app products, and the AI agent that can take
  actions (planned).
