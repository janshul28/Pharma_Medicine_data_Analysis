-- ============================================================================
-- 02_schema_creation.sql
-- Purpose: Create normalized 3NF relational schema (14 tables) with strict
--          primary keys, foreign keys, UNIQUE, NOT NULL, and CHECK constraints.
-- Currency: All monetary fields are exact NUMERIC in Indian Rupees (INR).
-- Provenance: Real catalogue tables carry data_source = 'REAL_CATALOG'
--             (is_synthetic = FALSE); operational tables carry
--             data_source = 'SYNTHETIC' (is_synthetic = TRUE).
-- ============================================================================

DROP TABLE IF EXISTS price_history CASCADE;
DROP TABLE IF EXISTS inventory_movements CASCADE;
DROP TABLE IF EXISTS inventory CASCADE;
DROP TABLE IF EXISTS purchase_items CASCADE;
DROP TABLE IF EXISTS purchases CASCADE;
DROP TABLE IF EXISTS sales_items CASCADE;
DROP TABLE IF EXISTS sales CASCADE;
DROP TABLE IF EXISTS calendar CASCADE;
DROP TABLE IF EXISTS branches CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS suppliers CASCADE;
DROP TABLE IF EXISTS medicines CASCADE;
DROP TABLE IF EXISTS manufacturers CASCADE;
DROP TABLE IF EXISTS categories CASCADE;

-- Also drop staging table if present
DROP TABLE IF EXISTS stg_raw_medicines CASCADE;

-- ============================================================================
-- 1. MASTER CATALOGUE DIMENSIONS (REAL PUBLIC DATA)
-- ============================================================================

-- Grain: 1 row per canonical therapeutic category
CREATE TABLE categories (
    category_id     SERIAL PRIMARY KEY,
    category_name   VARCHAR(150) NOT NULL UNIQUE,
    parent_group    VARCHAR(100) NOT NULL DEFAULT 'General Therapeutics',
    data_source     VARCHAR(30)  NOT NULL DEFAULT 'REAL_CATALOG' CHECK (data_source = 'REAL_CATALOG'),
    is_synthetic    BOOLEAN      NOT NULL DEFAULT FALSE CHECK (is_synthetic = FALSE),
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Grain: 1 row per canonical pharmaceutical manufacturer
CREATE TABLE manufacturers (
    manufacturer_id   SERIAL PRIMARY KEY,
    manufacturer_name VARCHAR(200) NOT NULL UNIQUE,
    normalized_name   VARCHAR(200) NOT NULL,
    country           VARCHAR(80)  NOT NULL DEFAULT 'India',
    is_active         BOOLEAN      NOT NULL DEFAULT TRUE,
    data_source       VARCHAR(30)  NOT NULL DEFAULT 'REAL_CATALOG' CHECK (data_source = 'REAL_CATALOG'),
    is_synthetic      BOOLEAN      NOT NULL DEFAULT FALSE CHECK (is_synthetic = FALSE),
    created_at        TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Grain: 1 row per unique medicine product SKU (consolidating verbatim duplicates,
--        preserving distinct manufacturers and pack-price variants)
CREATE TABLE medicines (
    medicine_id          SERIAL PRIMARY KEY,
    sku_code             VARCHAR(24)   NOT NULL UNIQUE,
    medicine_name        VARCHAR(300)  NOT NULL,
    clean_product_name   VARCHAR(300),
    salt_composition     VARCHAR(500)  NOT NULL,
    clean_salt           VARCHAR(500),
    dosage_form          VARCHAR(60)   NOT NULL DEFAULT 'Other',
    strength_text        VARCHAR(120),
    pack_variant_seq     SMALLINT      NOT NULL DEFAULT 1 CHECK (pack_variant_seq >= 1),
    category_id          INTEGER       NOT NULL REFERENCES categories(category_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    manufacturer_id      INTEGER       NOT NULL REFERENCES manufacturers(manufacturer_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    mrp_inr              NUMERIC(12,2) CHECK (mrp_inr IS NULL OR mrp_inr > 0),
    price_raw            VARCHAR(50),
    is_price_available   BOOLEAN       NOT NULL DEFAULT FALSE,
    description          TEXT,
    side_effects         TEXT,
    drug_interactions    TEXT,
    review_count         INTEGER       NOT NULL DEFAULT 0 CHECK (review_count >= 0),
    avg_rating           NUMERIC(4,2)  CHECK (avg_rating IS NULL OR (avg_rating >= 0 AND avg_rating <= 10)),
    raw_duplicate_count  INTEGER       NOT NULL DEFAULT 1 CHECK (raw_duplicate_count >= 1),
    is_discontinued      BOOLEAN       NOT NULL DEFAULT FALSE,
    data_source          VARCHAR(30)   NOT NULL DEFAULT 'REAL_CATALOG' CHECK (data_source = 'REAL_CATALOG'),
    is_synthetic         BOOLEAN       NOT NULL DEFAULT FALSE CHECK (is_synthetic = FALSE),
    created_at           TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_medicine_natural UNIQUE (medicine_name, salt_composition, manufacturer_id, pack_variant_seq)
);

-- ============================================================================
-- 2. OPERATIONAL ENTITIES & CALENDAR (SYNTHETIC BUSINESS DATA)
-- ============================================================================

-- Grain: 1 row per pharmaceutical wholesale supplier
CREATE TABLE suppliers (
    supplier_id       SERIAL PRIMARY KEY,
    supplier_code     VARCHAR(20)  NOT NULL UNIQUE,
    supplier_name     VARCHAR(200) NOT NULL UNIQUE,
    contact_person    VARCHAR(120) NOT NULL,
    phone             VARCHAR(25)  NOT NULL,
    email             VARCHAR(150) NOT NULL,
    city              VARCHAR(100) NOT NULL,
    state             VARCHAR(100) NOT NULL,
    gstin             VARCHAR(20)  NOT NULL UNIQUE,
    lead_time_days    SMALLINT     NOT NULL CHECK (lead_time_days BETWEEN 1 AND 30),
    reliability_score NUMERIC(4,2) NOT NULL CHECK (reliability_score BETWEEN 0.00 AND 100.00),
    is_active         BOOLEAN      NOT NULL DEFAULT TRUE,
    data_source       VARCHAR(30)  NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic      BOOLEAN      NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at        TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Grain: 1 row per registered e-pharmacy customer
CREATE TABLE customers (
    customer_id       SERIAL PRIMARY KEY,
    customer_code     VARCHAR(20)  NOT NULL UNIQUE,
    full_name         VARCHAR(150) NOT NULL,
    gender            VARCHAR(20)  NOT NULL CHECK (gender IN ('Male', 'Female', 'Other')),
    age_group         VARCHAR(20)  NOT NULL CHECK (age_group IN ('18-25', '26-35', '36-45', '46-60', '60+')),
    phone             VARCHAR(25)  NOT NULL,
    email             VARCHAR(150) NOT NULL,
    city              VARCHAR(100) NOT NULL,
    state             VARCHAR(100) NOT NULL,
    pincode           VARCHAR(10)  NOT NULL,
    registration_date DATE         NOT NULL,
    loyalty_tier      VARCHAR(20)  NOT NULL CHECK (loyalty_tier IN ('Standard', 'Silver', 'Gold', 'CarePlan')),
    data_source       VARCHAR(30)  NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic      BOOLEAN      NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at        TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Grain: 1 row per fulfilment hub / pharmacy branch
CREATE TABLE branches (
    branch_id    SERIAL PRIMARY KEY,
    branch_code  VARCHAR(20)  NOT NULL UNIQUE,
    branch_name  VARCHAR(150) NOT NULL UNIQUE,
    city         VARCHAR(100) NOT NULL,
    state        VARCHAR(100) NOT NULL,
    region       VARCHAR(50)  NOT NULL CHECK (region IN ('North', 'West', 'South', 'East', 'Central')),
    city_tier    VARCHAR(20)  NOT NULL CHECK (city_tier IN ('Tier-1', 'Tier-2')),
    branch_type  VARCHAR(40)  NOT NULL CHECK (branch_type IN ('Fulfillment Center', 'Dark Store', 'Flagship Pharmacy')),
    opened_date  DATE         NOT NULL,
    is_active    BOOLEAN      NOT NULL DEFAULT TRUE,
    data_source  VARCHAR(30)  NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic BOOLEAN      NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Grain: 1 row per calendar date across the analytics window
CREATE TABLE calendar (
    calendar_date DATE        PRIMARY KEY,
    year          SMALLINT    NOT NULL,
    quarter       SMALLINT    NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    month         SMALLINT    NOT NULL CHECK (month BETWEEN 1 AND 12),
    month_name    VARCHAR(15) NOT NULL,
    year_month    CHAR(7)     NOT NULL,
    week_of_year  SMALLINT    NOT NULL CHECK (week_of_year BETWEEN 1 AND 53),
    day_of_month  SMALLINT    NOT NULL CHECK (day_of_month BETWEEN 1 AND 31),
    day_of_week   SMALLINT    NOT NULL CHECK (day_of_week BETWEEN 1 AND 7),
    day_name      VARCHAR(15) NOT NULL,
    is_weekend    BOOLEAN     NOT NULL
);

-- ============================================================================
-- 3. TRANSACTION FACT TABLES & INVENTORY LEDGER (SYNTHETIC BUSINESS DATA)
-- ============================================================================

-- Grain: 1 row per customer order header
CREATE TABLE sales (
    sale_id             BIGSERIAL     PRIMARY KEY,
    order_number        VARCHAR(30)   NOT NULL UNIQUE,
    customer_id         INTEGER       NOT NULL REFERENCES customers(customer_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    branch_id           INTEGER       NOT NULL REFERENCES branches(branch_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    order_date          DATE          NOT NULL REFERENCES calendar(calendar_date) ON UPDATE CASCADE ON DELETE RESTRICT,
    order_timestamp     TIMESTAMP     NOT NULL,
    order_status        VARCHAR(20)   NOT NULL CHECK (order_status IN ('COMPLETED', 'CANCELLED', 'REFUNDED')),
    payment_method      VARCHAR(30)   NOT NULL CHECK (payment_method IN ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'COD', 'Wallet')),
    gross_amount_inr    NUMERIC(14,2) NOT NULL CHECK (gross_amount_inr >= 0),
    discount_amount_inr NUMERIC(14,2) NOT NULL CHECK (discount_amount_inr >= 0),
    net_amount_inr      NUMERIC(14,2) NOT NULL CHECK (net_amount_inr >= 0),
    data_source         VARCHAR(30)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic        BOOLEAN       NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at          TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_sale_totals CHECK (net_amount_inr = ROUND(gross_amount_inr - discount_amount_inr, 2))
);

-- Grain: 1 row per medicine SKU line item within a customer order
CREATE TABLE sales_items (
    sales_item_id          BIGSERIAL     PRIMARY KEY,
    sale_id                BIGINT        NOT NULL REFERENCES sales(sale_id) ON UPDATE CASCADE ON DELETE CASCADE,
    medicine_id            INTEGER       NOT NULL REFERENCES medicines(medicine_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    quantity               INTEGER       NOT NULL CHECK (quantity > 0),
    unit_mrp_inr           NUMERIC(12,2) NOT NULL CHECK (unit_mrp_inr > 0),
    discount_pct           NUMERIC(5,2)  NOT NULL CHECK (discount_pct >= 0 AND discount_pct <= 100),
    unit_selling_price_inr NUMERIC(12,2) NOT NULL CHECK (unit_selling_price_inr > 0),
    unit_cost_inr          NUMERIC(12,2) NOT NULL CHECK (unit_cost_inr > 0),
    discount_amount_inr    NUMERIC(12,2) NOT NULL CHECK (discount_amount_inr >= 0),
    line_total_inr         NUMERIC(14,2) NOT NULL CHECK (line_total_inr >= 0),
    data_source            VARCHAR(30)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic           BOOLEAN       NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    CONSTRAINT uq_sale_medicine UNIQUE (sale_id, medicine_id)
);

-- Grain: 1 row per supplier purchase order header
CREATE TABLE purchases (
    purchase_id            BIGSERIAL     PRIMARY KEY,
    po_number              VARCHAR(30)   NOT NULL UNIQUE,
    supplier_id            INTEGER       NOT NULL REFERENCES suppliers(supplier_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    branch_id              INTEGER       NOT NULL REFERENCES branches(branch_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    order_date             DATE          NOT NULL REFERENCES calendar(calendar_date) ON UPDATE CASCADE ON DELETE RESTRICT,
    expected_delivery_date DATE          NOT NULL,
    actual_delivery_date   DATE,
    purchase_status        VARCHAR(20)   NOT NULL CHECK (purchase_status IN ('RECEIVED', 'PARTIAL', 'CANCELLED')),
    total_cost_inr         NUMERIC(14,2) NOT NULL CHECK (total_cost_inr >= 0),
    data_source            VARCHAR(30)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic           BOOLEAN       NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at             TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_purchase_dates CHECK (expected_delivery_date >= order_date)
);

-- Grain: 1 row per medicine batch line item on a supplier purchase order
CREATE TABLE purchase_items (
    purchase_item_id  BIGSERIAL     PRIMARY KEY,
    purchase_id       BIGINT        NOT NULL REFERENCES purchases(purchase_id) ON UPDATE CASCADE ON DELETE CASCADE,
    medicine_id       INTEGER       NOT NULL REFERENCES medicines(medicine_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    batch_number      VARCHAR(40)   NOT NULL,
    manufacture_date  DATE          NOT NULL,
    expiry_date       DATE          NOT NULL,
    quantity_ordered  INTEGER       NOT NULL CHECK (quantity_ordered > 0),
    quantity_received INTEGER       NOT NULL CHECK (quantity_received >= 0 AND quantity_received <= quantity_ordered),
    unit_cost_inr     NUMERIC(12,2) NOT NULL CHECK (unit_cost_inr > 0),
    line_cost_inr     NUMERIC(14,2) NOT NULL CHECK (line_cost_inr >= 0),
    data_source       VARCHAR(30)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic      BOOLEAN       NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    CONSTRAINT chk_batch_dates CHECK (expiry_date > manufacture_date),
    CONSTRAINT uq_po_medicine_batch UNIQUE (purchase_id, medicine_id, batch_number)
);

-- Grain: 1 row per (branch_id, medicine_id, batch_number) current inventory batch
CREATE TABLE inventory (
    inventory_id     BIGSERIAL     PRIMARY KEY,
    branch_id        INTEGER       NOT NULL REFERENCES branches(branch_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    medicine_id      INTEGER       NOT NULL REFERENCES medicines(medicine_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    batch_number     VARCHAR(40)   NOT NULL,
    manufacture_date DATE          NOT NULL,
    expiry_date      DATE          NOT NULL,
    quantity_on_hand INTEGER       NOT NULL CHECK (quantity_on_hand >= 0),
    reorder_level    INTEGER       NOT NULL CHECK (reorder_level >= 0),
    unit_cost_inr    NUMERIC(12,2) NOT NULL CHECK (unit_cost_inr > 0),
    last_updated     TIMESTAMP     NOT NULL DEFAULT NOW(),
    data_source      VARCHAR(30)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic     BOOLEAN       NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    CONSTRAINT chk_inv_dates CHECK (expiry_date > manufacture_date),
    CONSTRAINT uq_inventory_branch_med_batch UNIQUE (branch_id, medicine_id, batch_number)
);

-- Grain: 1 row per stock ledger movement event
CREATE TABLE inventory_movements (
    movement_id     BIGSERIAL   PRIMARY KEY,
    branch_id       INTEGER     NOT NULL REFERENCES branches(branch_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    medicine_id     INTEGER     NOT NULL REFERENCES medicines(medicine_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    batch_number    VARCHAR(40) NOT NULL,
    movement_date   DATE        NOT NULL REFERENCES calendar(calendar_date) ON UPDATE CASCADE ON DELETE RESTRICT,
    movement_type   VARCHAR(30) NOT NULL CHECK (movement_type IN ('PURCHASE_IN', 'SALE_OUT', 'RETURN_IN', 'EXPIRY_WRITEOFF', 'ADJUSTMENT')),
    quantity_change INTEGER     NOT NULL CHECK (quantity_change <> 0),
    reference_type  VARCHAR(30) NOT NULL,
    reference_id    BIGINT,
    notes           VARCHAR(250),
    data_source     VARCHAR(30) NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic    BOOLEAN     NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Grain: 1 row per simulated historical MRP revision event
CREATE TABLE price_history (
    price_history_id BIGSERIAL     PRIMARY KEY,
    medicine_id      INTEGER       NOT NULL REFERENCES medicines(medicine_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    effective_date   DATE          NOT NULL REFERENCES calendar(calendar_date) ON UPDATE CASCADE ON DELETE RESTRICT,
    old_mrp_inr      NUMERIC(12,2) CHECK (old_mrp_inr IS NULL OR old_mrp_inr > 0),
    new_mrp_inr      NUMERIC(12,2) NOT NULL CHECK (new_mrp_inr > 0),
    change_pct       NUMERIC(6,2),
    change_reason    VARCHAR(100)  NOT NULL,
    data_source      VARCHAR(30)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_source = 'SYNTHETIC'),
    is_synthetic     BOOLEAN       NOT NULL DEFAULT TRUE CHECK (is_synthetic = TRUE),
    created_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
