import Fluent
import SQLKit

struct CreateSellerProfiles: AsyncMigration {
    var name: String { "2026_11_03_0900_CreateSellerProfiles" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            """
            CREATE TABLE seller_profiles (
                id uuid PRIMARY KEY,
                user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                store_name text NOT NULL CHECK (length(btrim(store_name)) > 0),
                bio text NOT NULL DEFAULT '',
                logo_url text,
                cover_url text,
                city text NOT NULL,
                rating double precision NOT NULL DEFAULT 0 CHECK (rating >= 0 AND rating <= 5),
                review_count integer NOT NULL DEFAULT 0 CHECK (review_count >= 0),
                is_verified boolean NOT NULL DEFAULT false,
                created_at timestamptz NOT NULL,
                updated_at timestamptz,
                CONSTRAINT seller_profiles_user_id_key UNIQUE (user_id)
            )
            """,
            "CREATE INDEX seller_profiles_top_idx ON seller_profiles ((rating * review_count) DESC, id DESC)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute(["DROP TABLE IF EXISTS seller_profiles"])
    }
}

/// Products, including the API.md §7.1 compliance rules as CHECK constraints so no code path
/// (API, seed, manual SQL) can ever create a seller-owned digital item or an IAP-sold physical one.
struct CreateProducts: AsyncMigration {
    var name: String { "2026_11_03_0910_CreateProducts" }

    func prepare(on database: any Database) async throws {
        var kinds = database.enum("product_kind")
        for kind in ProductKind.allCases { kinds = kinds.case(kind.rawValue) }
        _ = try await kinds.create()
        var categories = database.enum("product_category")
        for category in ProductCategory.allCases { categories = categories.case(category.rawValue) }
        _ = try await categories.create()

        try await database.execute([
            """
            CREATE TABLE products (
                id uuid PRIMARY KEY,
                kind product_kind NOT NULL,
                category product_category NOT NULL,
                seller_id uuid REFERENCES seller_profiles(id) ON DELETE CASCADE,
                title text NOT NULL CHECK (length(btrim(title)) > 0),
                description text NOT NULL DEFAULT '',
                price_minor bigint NOT NULL CHECK (price_minor > 0),
                currency char(3) NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
                image_urls text[] NOT NULL DEFAULT '{}',
                stock integer CHECK (stock >= 0),
                app_store_product_id text,
                place_id uuid REFERENCES places(id) ON DELETE SET NULL,
                city text,
                rating double precision NOT NULL DEFAULT 0 CHECK (rating >= 0 AND rating <= 5),
                review_count integer NOT NULL DEFAULT 0 CHECK (review_count >= 0),
                is_active boolean NOT NULL DEFAULT true,
                created_at timestamptz NOT NULL,
                updated_at timestamptz,
                CONSTRAINT products_app_store_product_id_key UNIQUE (app_store_product_id),
                CONSTRAINT products_digital_is_dalil_iap CHECK (
                    (kind = 'digital') = (seller_id IS NULL AND app_store_product_id IS NOT NULL)
                ),
                CONSTRAINT products_non_digital_has_seller CHECK (
                    kind = 'digital' OR (seller_id IS NOT NULL AND app_store_product_id IS NULL)
                ),
                CONSTRAINT products_stock_physical_only CHECK (kind = 'physical' OR stock IS NULL)
            )
            """,
            """
            ALTER TABLE products ADD COLUMN search_vector tsvector GENERATED ALWAYS AS (
                setweight(to_tsvector('simple', coalesce(title, '')), 'A') ||
                setweight(to_tsvector('simple', coalesce(description, '')), 'B') ||
                setweight(to_tsvector('simple', coalesce(city, '')), 'C')
            ) STORED
            """,
            "CREATE INDEX products_search_idx ON products USING GIN (search_vector)",
            // FKs
            "CREATE INDEX products_seller_feed_idx ON products (seller_id, created_at DESC, id DESC)",
            "CREATE INDEX products_place_id_idx ON products (place_id) WHERE place_id IS NOT NULL",
            // Browse sorts (active catalogue only) + filters
            "CREATE INDEX products_active_newest_idx ON products (created_at DESC, id DESC) WHERE is_active",
            "CREATE INDEX products_active_price_idx ON products (price_minor, id) WHERE is_active",
            "CREATE INDEX products_active_rating_idx ON products (rating DESC, id DESC) WHERE is_active",
            "CREATE INDEX products_active_featured_idx ON products ((rating * review_count) DESC, id DESC) WHERE is_active",
            "CREATE INDEX products_kind_idx ON products (kind, created_at DESC, id DESC) WHERE is_active",
            "CREATE INDEX products_category_idx ON products (category, created_at DESC, id DESC) WHERE is_active",
            "CREATE INDEX products_city_idx ON products (lower(city)) WHERE is_active",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute(["DROP TABLE IF EXISTS products"])
        try await database.enum("product_category").delete()
        try await database.enum("product_kind").delete()
    }
}

struct CreateCartItems: AsyncMigration {
    var name: String { "2026_11_03_0920_CreateCartItems" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            """
            CREATE TABLE cart_items (
                user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                product_id uuid NOT NULL REFERENCES products(id) ON DELETE CASCADE,
                quantity integer NOT NULL CHECK (quantity > 0),
                created_at timestamptz NOT NULL DEFAULT now(),
                updated_at timestamptz NOT NULL DEFAULT now(),
                PRIMARY KEY (user_id, product_id)
            )
            """,
            "CREATE INDEX cart_items_product_id_idx ON cart_items (product_id)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute(["DROP TABLE IF EXISTS cart_items"])
    }
}

/// Orders, their snapshotted items and the per-seller fulfillment slices.
///
/// `order_fulfillments` is the API's `SellerOrder`: one row per (order, seller) holding that
/// seller's subtotal, status and tracking number. `orders.status` is the buyer-facing aggregate.
struct CreateOrders: AsyncMigration {
    var name: String { "2026_11_03_0930_CreateOrders" }

    func prepare(on database: any Database) async throws {
        var statuses = database.enum("order_status")
        for status in OrderStatus.allCases { statuses = statuses.case(status.rawValue) }
        _ = try await statuses.create()

        try await database.execute([
            """
            CREATE TABLE orders (
                id uuid PRIMARY KEY,
                buyer_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                status order_status NOT NULL,
                subtotal_minor bigint NOT NULL CHECK (subtotal_minor > 0),
                shipping_minor bigint NOT NULL CHECK (shipping_minor >= 0),
                total_minor bigint NOT NULL,
                currency char(3) NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
                shipping_address jsonb,
                idempotency_key text NOT NULL,
                payment_provider text NOT NULL,
                payment_reference text,
                paid_at timestamptz,
                created_at timestamptz NOT NULL,
                updated_at timestamptz,
                CONSTRAINT orders_total_is_sum CHECK (total_minor = subtotal_minor + shipping_minor),
                CONSTRAINT orders_buyer_idempotency_key UNIQUE (buyer_id, idempotency_key),
                CONSTRAINT orders_payment_reference_key UNIQUE (payment_provider, payment_reference)
            )
            """,
            "CREATE INDEX orders_buyer_feed_idx ON orders (buyer_id, created_at DESC, id DESC)",
            "CREATE INDEX orders_pending_idx ON orders (created_at) WHERE status = 'pendingPayment'",
            """
            CREATE TABLE order_items (
                id uuid PRIMARY KEY,
                order_id uuid NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
                product_id uuid REFERENCES products(id) ON DELETE SET NULL,
                seller_id uuid REFERENCES seller_profiles(id) ON DELETE SET NULL,
                kind product_kind NOT NULL CHECK (kind <> 'digital'),
                title text NOT NULL,
                image_url text,
                unit_price_minor bigint NOT NULL CHECK (unit_price_minor > 0),
                quantity integer NOT NULL CHECK (quantity > 0),
                created_at timestamptz NOT NULL
            )
            """,
            "CREATE INDEX order_items_order_seller_idx ON order_items (order_id, seller_id)",
            "CREATE INDEX order_items_product_id_idx ON order_items (product_id) WHERE product_id IS NOT NULL",
            "CREATE INDEX order_items_seller_id_idx ON order_items (seller_id) WHERE seller_id IS NOT NULL",
            """
            CREATE TABLE order_fulfillments (
                id uuid PRIMARY KEY,
                order_id uuid NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
                seller_id uuid NOT NULL REFERENCES seller_profiles(id) ON DELETE CASCADE,
                status order_status NOT NULL,
                subtotal_minor bigint NOT NULL CHECK (subtotal_minor > 0),
                currency char(3) NOT NULL,
                tracking_number text,
                created_at timestamptz NOT NULL,
                updated_at timestamptz,
                CONSTRAINT order_fulfillments_order_seller_key UNIQUE (order_id, seller_id)
            )
            """,
            "CREATE INDEX order_fulfillments_seller_feed_idx ON order_fulfillments (seller_id, created_at DESC, id DESC)",
            "CREATE INDEX order_fulfillments_seller_status_idx ON order_fulfillments (seller_id, status, created_at DESC, id DESC)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute([
            "DROP TABLE IF EXISTS order_fulfillments",
            "DROP TABLE IF EXISTS order_items",
            "DROP TABLE IF EXISTS orders",
        ])
        try await database.enum("order_status").delete()
    }
}

/// Every webhook event a payment provider delivered, keyed by `(provider, event_id)`.
/// Inserting the row and applying the event happen in one transaction, so redeliveries are no-ops.
struct CreatePaymentEvents: AsyncMigration {
    var name: String { "2026_11_03_0940_CreatePaymentEvents" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            """
            CREATE TABLE payment_events (
                id uuid PRIMARY KEY,
                provider text NOT NULL,
                event_id text NOT NULL,
                type text NOT NULL,
                order_id uuid REFERENCES orders(id) ON DELETE SET NULL,
                payload jsonb NOT NULL,
                received_at timestamptz NOT NULL DEFAULT now(),
                CONSTRAINT payment_events_provider_event_key UNIQUE (provider, event_id)
            )
            """,
            "CREATE INDEX payment_events_order_id_idx ON payment_events (order_id) WHERE order_id IS NOT NULL",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute(["DROP TABLE IF EXISTS payment_events"])
    }
}

struct CreateEntitlements: AsyncMigration {
    var name: String { "2026_11_03_0950_CreateEntitlements" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            """
            CREATE TABLE entitlements (
                id uuid PRIMARY KEY,
                user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                product_id uuid NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
                app_store_product_id text NOT NULL,
                original_transaction_id text NOT NULL,
                transaction_id text NOT NULL,
                purchased_at timestamptz NOT NULL,
                latest_purchase_at timestamptz NOT NULL,
                expires_at timestamptz,
                revoked_at timestamptz,
                environment text NOT NULL,
                created_at timestamptz NOT NULL,
                updated_at timestamptz,
                CONSTRAINT entitlements_original_transaction_id_key UNIQUE (original_transaction_id)
            )
            """,
            "CREATE INDEX entitlements_user_product_idx ON entitlements (user_id, product_id)",
            "CREATE INDEX entitlements_product_id_idx ON entitlements (product_id)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute(["DROP TABLE IF EXISTS entitlements"])
    }
}
