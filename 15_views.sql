-- ============================================================================
-- 15_views.sql
-- Purpose: Create 15 reusable Business KPI Views + 1 Materialized View
--          for executive reporting and Power BI integration.
-- Accounting Rule:
--   * Completed Net Revenue excludes CANCELLED and REFUNDED orders.
--   * Gross Sales, Discounts, Refunds, and COGS-based Gross Profit are
--     explicitly separated.
-- ============================================================================

-- 1. KPI: Total Revenue (Gross, Discounts, Net Revenue, Refunds, Cost-Based Profit)
CREATE OR REPLACE VIEW vw_kpi_total_revenue AS
SELECT
    SUM(s.gross_amount_inr) FILTER (WHERE s.order_status = 'COMPLETED') AS gross_sales_inr,
    SUM(s.discount_amount_inr) FILTER (WHERE s.order_status = 'COMPLETED') AS total_discounts_inr,
    SUM(s.net_amount_inr) FILTER (WHERE s.order_status = 'COMPLETED') AS net_revenue_inr,
    SUM(s.net_amount_inr) FILTER (WHERE s.order_status = 'REFUNDED') AS refunded_amount_inr,
    SUM(s.net_amount_inr) FILTER (WHERE s.order_status = 'CANCELLED') AS cancelled_amount_inr,
    (
        SELECT SUM(si.quantity * si.unit_cost_inr)
        FROM sales_items si
        JOIN sales s2 ON si.sale_id = s2.sale_id
        WHERE s2.order_status = 'COMPLETED'
    ) AS total_cogs_inr,
    SUM(s.net_amount_inr) FILTER (WHERE s.order_status = 'COMPLETED') - (
        SELECT SUM(si.quantity * si.unit_cost_inr)
        FROM sales_items si
        JOIN sales s2 ON si.sale_id = s2.sale_id
        WHERE s2.order_status = 'COMPLETED'
    ) AS gross_profit_inr,
    'SYNTHETIC'::TEXT AS data_source
FROM sales s;

-- 2. KPI: Total Orders Breakdown
CREATE OR REPLACE VIEW vw_kpi_total_orders AS
SELECT
    COUNT(*) AS total_orders_all_statuses,
    COUNT(*) FILTER (WHERE order_status = 'COMPLETED') AS completed_orders,
    COUNT(*) FILTER (WHERE order_status = 'CANCELLED') AS cancelled_orders,
    COUNT(*) FILTER (WHERE order_status = 'REFUNDED') AS refunded_orders,
    ROUND(COUNT(*) FILTER (WHERE order_status = 'COMPLETED') * 100.0 / NULLIF(COUNT(*), 0), 2) AS completion_rate_pct,
    'SYNTHETIC'::TEXT AS data_source
FROM sales;

-- 3. KPI: Total Medicines in Real Catalogue
CREATE OR REPLACE VIEW vw_kpi_total_medicines AS
SELECT
    COUNT(*) AS total_medicines,
    COUNT(*) FILTER (WHERE is_price_available) AS priced_medicines,
    COUNT(*) FILTER (WHERE NOT is_price_available) AS unpriced_medicines,
    COUNT(DISTINCT category_id) AS total_categories,
    COUNT(DISTINCT manufacturer_id) AS total_manufacturers,
    'REAL_CATALOG'::TEXT AS data_source
FROM medicines;

-- 4. KPI: Total Units Sold (Completed Orders)
CREATE OR REPLACE VIEW vw_kpi_total_units_sold AS
SELECT
    SUM(si.quantity) AS total_units_sold,
    COUNT(DISTINCT si.medicine_id) AS distinct_skus_sold,
    COUNT(si.sales_item_id) AS total_order_line_items,
    'SYNTHETIC'::TEXT AS data_source
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
WHERE s.order_status = 'COMPLETED';

-- 5. KPI: Average Order Value (AOV)
CREATE OR REPLACE VIEW vw_kpi_average_order_value AS
SELECT
    COUNT(DISTINCT s.sale_id) AS completed_orders,
    SUM(s.net_amount_inr) AS net_revenue_inr,
    ROUND(SUM(s.net_amount_inr) / NULLIF(COUNT(DISTINCT s.sale_id), 0), 2) AS avg_order_value_inr,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY s.net_amount_inr)::NUMERIC, 2) AS median_order_value_inr,
    'SYNTHETIC'::TEXT AS data_source
FROM sales s
WHERE s.order_status = 'COMPLETED';

-- 6. KPI: Average Selling Price (ASP vs Catalogue Mean MRP)
CREATE OR REPLACE VIEW vw_kpi_average_selling_price AS
SELECT
    ROUND(SUM(si.line_total_inr) / NULLIF(SUM(si.quantity), 0), 2) AS weighted_avg_selling_price_inr,
    ROUND(AVG(si.unit_mrp_inr), 2) AS avg_sold_unit_mrp_inr,
    ROUND(AVG(si.discount_pct), 2) AS avg_line_discount_pct,
    (SELECT ROUND(AVG(mrp_inr), 2) FROM medicines WHERE mrp_inr IS NOT NULL) AS catalog_mean_mrp_inr
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
WHERE s.order_status = 'COMPLETED';

-- 7. KPI: Monthly Revenue Growth
CREATE OR REPLACE VIEW vw_kpi_monthly_revenue_growth AS
WITH monthly AS (
    SELECT
        c.year,
        c.month,
        c.year_month,
        COUNT(DISTINCT s.sale_id) AS completed_orders,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS monthly_revenue_inr
    FROM sales s
    JOIN calendar c ON s.order_date = c.calendar_date
    JOIN sales_items si ON s.sale_id = si.sale_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.year, c.month, c.year_month
)
SELECT
    year,
    month,
    year_month,
    completed_orders,
    units_sold,
    monthly_revenue_inr,
    LAG(monthly_revenue_inr) OVER (ORDER BY year_month) AS prev_month_revenue_inr,
    ROUND(
        (monthly_revenue_inr - LAG(monthly_revenue_inr) OVER (ORDER BY year_month)) * 100.0
        / NULLIF(LAG(monthly_revenue_inr) OVER (ORDER BY year_month), 0),
        2
    ) AS mom_growth_pct
FROM monthly
ORDER BY year_month;

-- 8. KPI: Top 10 Selling Medicines (by Units Sold)
CREATE OR REPLACE VIEW vw_kpi_top_10_selling_medicines AS
SELECT
    DENSE_RANK() OVER (ORDER BY SUM(si.quantity) DESC) AS volume_rank,
    m.sku_code,
    m.medicine_name,
    mf.manufacturer_name,
    c.category_name,
    SUM(si.quantity) AS total_units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
GROUP BY m.medicine_id, m.sku_code, m.medicine_name, mf.manufacturer_name, c.category_name
ORDER BY total_units_sold DESC
LIMIT 10;

-- 9. KPI: Top 10 Revenue Generating Medicines
CREATE OR REPLACE VIEW vw_kpi_top_10_revenue_medicines AS
SELECT
    DENSE_RANK() OVER (ORDER BY SUM(si.line_total_inr) DESC) AS revenue_rank,
    m.sku_code,
    m.medicine_name,
    mf.manufacturer_name,
    c.category_name,
    SUM(si.quantity) AS total_units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr,
    SUM(si.line_total_inr - si.quantity * si.unit_cost_inr) AS gross_profit_inr
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
GROUP BY m.medicine_id, m.sku_code, m.medicine_name, mf.manufacturer_name, c.category_name
ORDER BY net_revenue_inr DESC
LIMIT 10;

-- 10. KPI: Top Manufacturers (Catalogue + Synthetic Sales Performance)
CREATE OR REPLACE VIEW vw_kpi_top_manufacturers AS
WITH catalog_counts AS (
    SELECT manufacturer_id, COUNT(*) AS total_catalog_skus
    FROM medicines
    GROUP BY manufacturer_id
),
sales_perf AS (
    SELECT
        m.manufacturer_id,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY m.manufacturer_id
)
SELECT
    DENSE_RANK() OVER (ORDER BY COALESCE(sp.net_revenue_inr, 0) DESC) AS revenue_rank,
    mf.manufacturer_name,
    cc.total_catalog_skus,
    COALESCE(sp.units_sold, 0) AS units_sold,
    COALESCE(sp.net_revenue_inr, 0.00) AS net_revenue_inr
FROM manufacturers mf
JOIN catalog_counts cc ON mf.manufacturer_id = cc.manufacturer_id
LEFT JOIN sales_perf sp ON mf.manufacturer_id = sp.manufacturer_id
ORDER BY net_revenue_inr DESC, total_catalog_skus DESC;

-- 11. KPI: Category Revenue Contribution
CREATE OR REPLACE VIEW vw_kpi_category_revenue_contribution AS
WITH cat_sales AS (
    SELECT
        c.category_id,
        c.category_name,
        c.parent_group,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    JOIN categories c ON m.category_id = c.category_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.category_id, c.category_name, c.parent_group
)
SELECT
    category_name,
    parent_group,
    units_sold,
    net_revenue_inr,
    ROUND(net_revenue_inr * 100.0 / NULLIF(SUM(net_revenue_inr) OVER (), 0), 2) AS revenue_contribution_pct
FROM cat_sales
ORDER BY net_revenue_inr DESC;

-- 12. KPI: Current Inventory Value
CREATE OR REPLACE VIEW vw_kpi_current_inventory_value AS
SELECT
    COUNT(*) FILTER (WHERE i.quantity_on_hand > 0) AS active_batch_lots,
    SUM(i.quantity_on_hand) AS total_units_on_hand,
    SUM(i.quantity_on_hand * i.unit_cost_inr) AS total_cost_value_inr,
    SUM(i.quantity_on_hand * COALESCE(m.mrp_inr, 0)) AS total_retail_mrp_value_inr,
    SUM(i.quantity_on_hand * i.unit_cost_inr) FILTER (WHERE i.expiry_date >= DATE '2026-11-30') AS non_expired_cost_value_inr,
    'SYNTHETIC'::TEXT AS data_source
FROM inventory i
JOIN medicines m ON i.medicine_id = m.medicine_id;

-- 13. KPI: Low Stock & Out-of-Stock Count
CREATE OR REPLACE VIEW vw_kpi_low_stock_count AS
WITH sku_branch AS (
    SELECT
        branch_id,
        medicine_id,
        SUM(quantity_on_hand) AS total_on_hand,
        MAX(reorder_level) AS reorder_level
    FROM inventory
    GROUP BY branch_id, medicine_id
)
SELECT
    COUNT(*) AS total_sku_branch_pairs,
    COUNT(*) FILTER (WHERE total_on_hand = 0) AS out_of_stock_sku_branches,
    COUNT(*) FILTER (WHERE total_on_hand > 0 AND total_on_hand <= reorder_level) AS low_stock_sku_branches,
    COUNT(*) FILTER (WHERE total_on_hand > reorder_level) AS healthy_stock_sku_branches,
    'SYNTHETIC'::TEXT AS data_source
FROM sku_branch;

-- 14. KPI: Expiring Products Summary (Snapshot Date 2026-11-30)
CREATE OR REPLACE VIEW vw_kpi_expiring_products AS
SELECT
    COUNT(*) FILTER (WHERE expiry_date < DATE '2026-11-30') AS expired_batches,
    COALESCE(SUM(quantity_on_hand) FILTER (WHERE expiry_date < DATE '2026-11-30'), 0) AS expired_units,
    COUNT(*) FILTER (WHERE expiry_date BETWEEN DATE '2026-11-30' AND DATE '2026-11-30' + INTERVAL '30 days') AS expiring_30d_batches,
    COALESCE(SUM(quantity_on_hand) FILTER (WHERE expiry_date BETWEEN DATE '2026-11-30' AND DATE '2026-11-30' + INTERVAL '30 days'), 0) AS expiring_30d_units,
    COUNT(*) FILTER (WHERE expiry_date BETWEEN DATE '2026-11-30' AND DATE '2026-11-30' + INTERVAL '90 days') AS expiring_90d_batches,
    COALESCE(SUM(quantity_on_hand) FILTER (WHERE expiry_date BETWEEN DATE '2026-11-30' AND DATE '2026-11-30' + INTERVAL '90 days'), 0) AS expiring_90d_units,
    COALESCE(SUM(quantity_on_hand * unit_cost_inr) FILTER (WHERE expiry_date <= DATE '2026-11-30' + INTERVAL '90 days'), 0.00) AS total_value_at_risk_90d_inr
FROM inventory
WHERE quantity_on_hand > 0;

-- 15. KPI: Repeat Customer Rate
CREATE OR REPLACE VIEW vw_kpi_repeat_customer_rate AS
WITH cust_orders AS (
    SELECT
        customer_id,
        COUNT(*) FILTER (WHERE order_status = 'COMPLETED') AS completed_orders
    FROM sales
    GROUP BY customer_id
)
SELECT
    (SELECT COUNT(*) FROM customers) AS total_registered_customers,
    COUNT(*) FILTER (WHERE completed_orders >= 1) AS active_buying_customers,
    COUNT(*) FILTER (WHERE completed_orders >= 2) AS repeat_customers,
    ROUND(
        COUNT(*) FILTER (WHERE completed_orders >= 2) * 100.0
        / NULLIF(COUNT(*) FILTER (WHERE completed_orders >= 1), 0),
        2
    ) AS repeat_customer_rate_pct
FROM cust_orders;

-- 16. Materialized View: Pre-Aggregated Monthly Branch & Parent Group Sales Cube for BI
DROP MATERIALIZED VIEW IF EXISTS mv_monthly_sales_summary;
CREATE MATERIALIZED VIEW mv_monthly_sales_summary AS
SELECT
    c.year,
    c.quarter,
    c.year_month,
    b.branch_code,
    b.branch_name,
    b.region,
    cat.parent_group,
    COUNT(DISTINCT s.sale_id) AS completed_orders,
    SUM(si.quantity) AS units_sold,
    SUM(si.quantity * si.unit_mrp_inr) AS gross_sales_inr,
    SUM(si.discount_amount_inr) AS discount_amount_inr,
    SUM(si.line_total_inr) AS net_revenue_inr,
    SUM(si.quantity * si.unit_cost_inr) AS total_cogs_inr,
    SUM(si.line_total_inr - si.quantity * si.unit_cost_inr) AS gross_profit_inr
FROM sales s
JOIN calendar c ON s.order_date = c.calendar_date
JOIN branches b ON s.branch_id = b.branch_id
JOIN sales_items si ON s.sale_id = si.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
JOIN categories cat ON m.category_id = cat.category_id
WHERE s.order_status = 'COMPLETED'
GROUP BY c.year, c.quarter, c.year_month, b.branch_code, b.branch_name, b.region, cat.parent_group
ORDER BY c.year_month, b.branch_code, net_revenue_inr DESC;

CREATE UNIQUE INDEX idx_mv_monthly_sales_pk
    ON mv_monthly_sales_summary (year_month, branch_code, parent_group);
