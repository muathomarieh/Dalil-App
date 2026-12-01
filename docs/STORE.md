# Dalil Store — Overview

> What the Store is, who uses it, and how it works. Technical details: [`STORE_TECH.md`](STORE_TECH.md). Wire contract: [`API.md` §7](API.md#7-store).

## What it is

**Dalil Souq — "Made in Jordan"** is the Store tab of Dalil. It is one place where travelers can:

- **Buy Dalil's own digital extras**: premium AR tours, city guides, profile cosmetics and the Dalil Pro subscription.
- **Shop local Jordanian makers**: physical souvenirs and crafts (silver, mosaics, Dead Sea products, weaving…).
- **Book real-world experiences** from local businesses: guided tours, desert camps, cooking and craft workshops.

Prices are shown in **JOD** (sellers can also list in USD / EUR).

## Who uses it

| Role | What they can do |
|---|---|
| **Visitor** (signed out) | Browse everything, search and filter, open products and seller storefronts. |
| **Traveler** (signed in) | All of the above + cart, checkout, order history, buying digital items, restoring purchases. |
| **Business seller** (`userType == Business`) | All of the above + the **Seller Hub**: store profile, add/edit listings, see stats and manage incoming orders. |

## The three kinds of products

| Kind | Sold by | Paid with | Examples |
|---|---|---|---|
| **Digital** | Dalil only | Apple In-App Purchase (StoreKit 2) | Petra Premium AR Tour, Amman Food Guide, Golden Profile Frame, Dalil Pro |
| **Physical** | Business sellers | External payment provider (card) | Treasury silver cuff, Madaba mosaic tile, Dead Sea mud mask |
| **Experience** | Business sellers | External payment provider (card) | Sunset Jeep Safari in Wadi Rum, Petra by Night, Mansaf cooking class |

**Why the split matters (App Store rule):** digital content used inside the app *must* be sold through Apple In-App Purchase, and physical goods / real-world services *must not*. That is why digital items never go in the cart, and sellers can never list digital items.

## Store home — sections

1. **Header** — "Made in Jordan", account and cart buttons (cart badge shows item count; Business users also get Seller Hub).
2. **Search & filter bar** — pinned while scrolling. Kind chips (All · Experiences · Souvenirs · Digital) plus a filter sheet (category, city, sort, price).
3. **Featured** — swipeable carousel of the best-rated physical goods and experiences.
4. **Dalil Exclusives** — the digital items, shown as admission-ticket cards; owned items show "In your library".
5. **Experiences near you** — tours and workshops with city and rating.
6. **Souvenirs & crafts** — product grid from local makers.
7. **Top sellers** — the highest-rated local businesses; tap to open their storefront.

## Main flows

### Buying a souvenir or experience
Product → **Add to cart** → Cart (change quantity) → **Checkout** (shipping address if anything physical) → pay → **Order confirmation** → Orders list → Order detail with a status timeline.

- Shipping is a flat fee per seller with physical items (2.500 JOD); experiences never ship.
- One cart = one currency.
- Order status: Pending payment → Paid → Shipped → Delivered (or Cancelled / Refunded).
- If a seller cancels a paid order, the buyer sees "Refund pending", then "Refunded".

### Buying a digital item
Product → **Buy** (Apple purchase sheet) → the server verifies Apple's signed receipt → the item appears as **owned** everywhere ("In your library"). **Restore purchases** in the Store header brings purchases back on a new device.

### Selling (Business users)
Seller Hub → create the store profile (name, bio, city, logo, cover) → **Add product** (physical or experience, photos, price, stock) → watch stats (active listings, open orders, revenue this month) → **Seller Orders**: mark orders shipped (with tracking number), delivered or cancelled.

## Current status (November 2026)

| Area | Status |
|---|---|
| Store UI (home, product, storefront, cart, checkout, orders, seller hub) | ✅ Built |
| Backend for the whole store | ✅ Live on Supabase (database rules, RPCs, Edge Functions) |
| Digital purchases | ✅ StoreKit 2 flow built; tested locally with `Dalil.storekit` |
| Real card payments | ⏳ Pending — needs a payment-provider merchant account (Tap / HyperPay / PayTabs). The backend ships with `mock` (dev) and `disabled` (shows "Checkout coming soon"). |
| App Store Connect products | ⏳ Pending — create the 6 in-app products listed in [`API.md` §7.6](API.md#76-canonical-app-store-catalog) |

**The app runs on the live Supabase project.** Without the Supabase settings it falls back to sample data (7 local sellers, 9 souvenirs, 9 experiences and 6 Dalil digital items, with a simulated App Store), so every flow can still be demoed offline.
