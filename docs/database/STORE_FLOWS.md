# Store flows

How the Store pieces work together at runtime. Function details are in [FUNCTIONS.md](FUNCTIONS.md).

Two payment worlds, never mixed (App Store rules, enforced by `products` check constraints):

- **Digital items** (AR tours, guides, cosmetics, Dalil Pro): StoreKit 2 In-App Purchase only. The
  server only records entitlements.
- **Physical goods and experiences** from Business sellers: cart → checkout → external payment provider
  (`mock` today, `disabled` in production until a real provider is added).

## Checkout and payment webhook

```mermaid
sequenceDiagram
    autonumber
    participant App as iOS app
    participant EF as Edge Function checkout
    participant DB as Postgres
    participant PSP as Payment provider
    participant WH as Edge Function payment-webhook

    App->>EF: POST /checkout {idempotencyKey, shippingAddress} + user JWT
    EF->>DB: rpc store_config (service role)
    alt provider disabled
        EF-->>App: 503 unavailable
    end
    EF->>DB: rpc checkout(p_idempotency_key, p_shipping_address) as the user
    Note over DB: one transaction: replay check, lock profile + cart + products,<br/>validate, update stock where stock >= qty,<br/>insert order + items + one slice per seller, clear cart
    DB-->>EF: {order (pendingPayment), paymentProvider, paymentReference?}
    alt paymentReference already stored (replay)
        EF-->>App: 201 {order, payment} of the existing payment
    else new order
        EF->>PSP: createPayment(orderId, amount, currency)
        PSP-->>EF: reference + Payment
        EF->>DB: rpc store_record_payment_reference (first writer wins)
        EF-->>App: 201 {order, payment}
    end
    App->>PSP: complete payment (provider UI)
    App->>EF: POST /checkout/orders/:id/confirm-payment {providerReference?}
    EF->>PSP: confirm(reference)
    alt succeeded
        EF->>DB: rpc store_mark_order_paid
        EF-->>App: 200 Order (paid)
    else failed
        EF->>DB: rpc store_cancel_unpaid_order (stock restored)
        EF-->>App: 402 payment_failed
    else pending
        EF-->>App: 200 Order (still pendingPayment)
    end
    PSP->>WH: POST /payment-webhook/:provider (signed raw body)
    WH->>WH: verify signature (401 if bad)
    WH->>DB: rpc store_apply_payment_event
    Note over DB: insert payment_events on conflict (provider, event_id) do nothing,<br/>then mark paid / cancel, exactly once
    DB-->>WH: {received: true, duplicate}
    WH-->>PSP: 200
```

Key points:

- The provider call happens **after** the checkout transaction committed, so no network I/O runs while
  product rows are locked. If it fails, the order stays `pendingPayment`; the app retries with the
  **same** `idempotencyKey` and gets the same order with a new payment attempt.
- Paying the same order twice is harmless: `mark_order_paid` answers `alreadyPaid`.
- A webhook whose order cannot be resolved returns 409 and records nothing, so the provider retries.
- A `succeeded` event for an order that was already cancelled (e.g. expired) is acknowledged and logged
  as a `WARNING`: refund it by hand.
- Unpaid orders are cancelled after 30 minutes by `private.expire_pending_orders()` (pg_cron every
  minute), with stock restored.

## Seller cancellation and refunds

```mermaid
sequenceDiagram
    autonumber
    participant Seller as Seller app
    participant DB as Postgres
    participant SR as Edge Function settle-refunds
    participant PSP as Payment provider

    Seller->>DB: rpc seller_update_order(orderId, 'cancelled')
    Note over DB: lock order, lock slice, restore the slice's stock,<br/>slice cancelled, refund_status required,<br/>refund_minor = subtotal + shipping share, re-aggregate order
    alt order paid with mock and mock active
        DB->>DB: settle_inline_refund: required to refunded
    end
    DB-->>Seller: SellerOrder
    SR->>DB: rpc store_pending_refunds (cron, X-Cron-Secret)
    loop each required slice of the active provider
        SR->>PSP: refund(amount)
        PSP-->>SR: refunded / pending / unsupported
        SR->>DB: rpc store_mark_slice_refunded (when refunded)
    end
```

`settle-refunds` only matters once a real provider exists; it must be scheduled (pg_cron + pg_net, see
[MANUAL_STEPS.md](MANUAL_STEPS.md)).

## Order state machine

Each seller's slice (`order_fulfillments.status`):

```mermaid
stateDiagram-v2
    [*] --> pendingPayment: checkout
    pendingPayment --> paid: payment succeeded
    pendingPayment --> cancelled: payment failed / expired / buyer or seller deleted
    paid --> shipped: seller
    paid --> delivered: seller
    paid --> cancelled: seller or seller account deleted (refund required)
    shipped --> delivered: seller
    delivered --> [*]
    cancelled --> [*]
```

Refund status of a slice: `none` → `required` (only together with `paid → cancelled`) → `refunded`.

The buyer-facing `orders.status` is re-computed from the slices (`private.aggregate_order_status`):

```mermaid
stateDiagram-v2
    [*] --> pendingPayment
    pendingPayment --> paid
    pendingPayment --> cancelled
    paid --> shipped: all live slices shipped or delivered
    paid --> delivered: all live slices delivered
    paid --> cancelled: every slice cancelled
    paid --> refunded: every slice cancelled and refunded
    shipped --> delivered
    cancelled --> refunded: last refund settled
    delivered --> [*]
    refunded --> [*]
```

"Live" = not cancelled. If one slice is cancelled and the other delivered, the order is `delivered` and
`refundPendingMinor` shows the money still owed. The guard triggers reject any other move with PT409,
for every writer including the service role.

## StoreKit purchase → apple-entitlements

```mermaid
sequenceDiagram
    autonumber
    participant App as iOS app (StoreKit 2)
    participant Apple as App Store
    participant EF as Edge Function apple-entitlements
    participant DB as Postgres

    App->>Apple: Product.purchase(options: appAccountToken = Supabase user id)
    Apple-->>App: VerificationResult with signed transaction (JWS)
    App->>EF: POST /apple-entitlements {signedTransaction} + user JWT
    EF->>EF: verify JWS: ES256, x5c chain to Apple Root CA G3, bundle id, environment
    alt verification fails
        EF-->>App: 422 validation_failed
    end
    EF->>DB: rpc store_grant_apple_entitlement(p_user_id, p_transaction) (service role)
    Note over DB: appAccountToken must be this user (403),<br/>upsert entitlements on original_transaction_id, newer wins,<br/>owned by someone else gives 409, log transaction
    DB-->>EF: [Entitlement] active for the user
    EF-->>App: 200 [Entitlement]
    App->>App: transaction.finish()
```

Re-posting the same transaction (restore purchases, app relaunch) is idempotent. `GET /me/entitlements`
is a plain select on `active_entitlements`; `products?select=*,is_owned` marks owned items.

## App Store Server Notification (refund, renewal)

```mermaid
sequenceDiagram
    autonumber
    participant Apple as App Store
    participant EF as Edge Function app-store-notifications
    participant DB as Postgres

    Apple->>EF: POST /app-store-notifications {signedPayload}
    EF->>EF: verify outer JWS + embedded signedTransactionInfo
    alt invalid
        EF-->>Apple: 400 (forged or foreign payload)
    end
    EF->>DB: rpc store_apply_app_store_notification (service role)
    Note over DB: insert log on conflict (notification_uuid) do nothing
    alt duplicate
        DB-->>EF: {duplicate: true}
    else REFUND or REVOKE
        DB->>DB: entitlements.revoked_at = revocationDate
    else REFUND_REVERSED
        DB->>DB: revoked_at = null
    else DID_RENEW, EXPIRED, SUBSCRIBED, ...
        DB->>DB: newer-wins upsert (owner = existing row or appAccountToken)
    end
    DB-->>EF: {duplicate, outcome}
    EF-->>Apple: 200 {received: true, duplicate, outcome}
```

A revoked or expired entitlement disappears from `active_entitlements` and `is_owned` becomes false at
once. A notification for a purchase the app never posted can only be matched through `appAccountToken`,
so the app must set it on every purchase (outcome otherwise `unmatched`).

## Account deletion

```mermaid
sequenceDiagram
    autonumber
    participant App as iOS app
    participant EF as Edge Function delete-account
    participant ST as Storage API
    participant Auth as Supabase Auth
    participant DB as Postgres

    App->>EF: POST /delete-account + user JWT
    EF->>Auth: getUser(token)
    loop every bucket
        EF->>ST: list uid/ recursively, remove in chunks of 100
    end
    alt Storage error
        EF-->>App: 500 (nothing deleted, retry)
    end
    EF->>Auth: admin.deleteUser(uid)
    Auth->>DB: delete from auth.users
    Note over DB: cascade to profiles fires BEFORE DELETE trigger:<br/>cancel own pendingPayment orders (stock back),<br/>cancel other buyers' unpaid orders with a slice of this seller,<br/>cancel own paid seller slices (refund required, mock settled),<br/>redact order addresses to city + country
    Note over DB: then FK actions: settings, posts, likes, achievements,<br/>cart, seller profile, products, entitlements deleted,<br/>orders and slices kept with buyer_id / seller_id null
    EF->>ST: second sweep of uid/ (best effort)
    EF-->>App: 204
    App->>App: sign out locally
```

Shipped and delivered slices are not cancelled (the goods are on their way). The trigger runs in the
same transaction as the `auth.users` delete, so either everything happens or nothing does.
