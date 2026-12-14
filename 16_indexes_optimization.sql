-- ============================================================================
-- 16_indexes_optimization.sql
-- Purpose: Performance optimization via targeted B-Tree, composite, partial,
--          and GIN trigram indexes, plus EXPLAIN (ANALYZE, BUFFERS) comparison.
-- ============================================================================

-- ============================================================================
-- PART 1: BASELINE EXPLAIN ANALYZE (BEFORE SECONDARY INDEXES)
-- ============================================================================

-- Drop secondary indexes if re-running benchmark reproducibly
DROP INDEX IF EXISTS idx_sales_status_date_branch;
DROP INDEX IF EXISTS idx_sales_customer_status;
DROP INDEX IF EXISTS idx_sales_items_medicine_sale;
DROP INDEX IF EXISTS idx_medicines_category_mrp;
DROP INDEX IF EXISTS idx_medicines_manufacturer;
DROP INDEX IF EXISTS idx_medicines_name_trgm;
DROP INDEX IF EXISTS idx_medicines_salt_trgm;
DROP INDEX IF EXISTS idx_inventory_expiry_positive;
DROP INDEX IF EXISTS idx_purchases_supplier_status;
DROP INDEX IF EXISTS idx_inv_movements_med_date;

ANALYZE;

-- Benchmark Query A (Before Indexing): Filtered date-range + branch + category revenue aggregation
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    b.branch_name,
    c.category_name,
    SUM(si.quantity) AS units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr
FROM sales s
JOIN branches b ON s.branch_id = b.branch_id
JOIN sales_items si ON s.sale_id = si.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
  AND s.order_date BETWEEN DATE '2026-06-01' AND DATE '2026-11-30'
  AND s.branch_id = 1
GROUP BY b.branch_name, c.category_name
ORDER BY net_revenue_inr DESC
LIMIT 15;

-- Benchmark Query B (Before Indexing): Trigram substring search across salt_composition & medicine_name
EXPLAIN (ANALYZE, BUFFERS)
SELECT sku_code, medicine_name, salt_composition, mrp_inr
FROM medicines
WHERE salt_composition ILIKE '%paracetamol%'
  AND mrp_inr IS NOT NULL
ORDER BY mrp_inr ASC
LIMIT 20;

-- Benchmark Query C (Before Indexing): Active inventory expiry scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT branch_id, medicine_id, batch_number, expiry_date, quantity_on_hand
FROM inventory
WHERE quantity_on_hand > 0
  AND expiry_date <= DATE '2027-02-28'
ORDER BY expiry_date;

-- ============================================================================
-- PART 2: CREATE TARGETED PRODUCTION INDEXES
-- ============================================================================

-- 1. Composite covering/filtering index for time-series & branch sales analytics
CREATE INDEX idx_sales_status_date_branch
    ON sales (order_status, order_date, branch_id)
    INCLUDE (net_amount_inr);

-- 2. Customer order history & repeat-rate index
CREATE INDEX idx_sales_customer_status
    ON sales (customer_id, order_status, order_date);

-- 3. Fact line-item foreign key & medicine revenue aggregation index
CREATE INDEX idx_sales_items_medicine_sale
    ON sales_items (medicine_id, sale_id)
    INCLUDE (quantity, line_total_inr, unit_cost_inr);

-- 4. Catalogue category + price filter index (partial index on priced SKUs)
CREATE INDEX idx_medicines_category_mrp
    ON medicines (category_id, mrp_inr)
    WHERE mrp_inr IS NOT NULL;

-- 5. Catalogue manufacturer foreign-key index
CREATE INDEX idx_medicines_manufacturer
    ON medicines (manufacturer_id);

-- 6. GIN Trigram indexes for fast ILIKE '%...%' medicine & salt search
CREATE INDEX idx_medicines_name_trgm
    ON medicines USING GIN (medicine_name gin_trgm_ops);

CREATE INDEX idx_medicines_salt_trgm
    ON medicines USING GIN (salt_composition gin_trgm_ops);

-- 7. Partial index for active expiring inventory lots (excludes zero-stock batches)
CREATE INDEX idx_inventory_expiry_positive
    ON inventory (expiry_date, branch_id)
    WHERE quantity_on_hand > 0;

-- 8. Supplier procurement status index
CREATE INDEX idx_purchases_supplier_status
    ON purchases (supplier_id, purchase_status, order_date);

-- 9. Inventory ledger audit trail index
CREATE INDEX idx_inv_movements_med_date
    ON inventory_movements (medicine_id, movement_date);

ANALYZE;

-- ============================================================================
-- PART 3: POST-INDEXING EXPLAIN ANALYZE (AFTER INDEXES)
-- ============================================================================

-- Benchmark Query A (After Indexing)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    b.branch_name,
    c.category_name,
    SUM(si.quantity) AS units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr
FROM sales s
JOIN branches b ON s.branch_id = b.branch_id
JOIN sales_items si ON s.sale_id = si.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
  AND s.order_date BETWEEN DATE '2026-06-01' AND DATE '2026-11-30'
  AND s.branch_id = 1
GROUP BY b.branch_name, c.category_name
ORDER BY net_revenue_inr DESC
LIMIT 15;

-- Benchmark Query B (After Indexing - GIN pg_trgm)
EXPLAIN (ANALYZE, BUFFERS)
SELECT sku_code, medicine_name, salt_composition, mrp_inr
FROM medicines
WHERE salt_composition ILIKE '%paracetamol%'
  AND mrp_inr IS NOT NULL
ORDER BY mrp_inr ASC
LIMIT 20;

-- Benchmark Query C (After Indexing - Partial Index)
EXPLAIN (ANALYZE, BUFFERS)
SELECT branch_id, medicine_id, batch_number, expiry_date, quantity_on_hand
FROM inventory
WHERE quantity_on_hand > 0
  AND expiry_date <= DATE '2027-02-28'
ORDER BY expiry_date;
