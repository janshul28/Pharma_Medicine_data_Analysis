-- ============================================================================
-- 11_inventory_analysis.sql
-- Business Module: Inventory Analytics (Synthetic Operational Data)
-- Reference Snapshot Date: DATE '2026-11-30' (end of operational simulation)
-- ============================================================================

-- Q01: Current Stock Overview & Inventory Valuation (Cost vs Retail MRP)
SELECT
    COUNT(*) AS total_batch_lots,
    COUNT(*) FILTER (WHERE i.quantity_on_hand > 0) AS active_in_stock_lots,
    COUNT(DISTINCT i.medicine_id) FILTER (WHERE i.quantity_on_hand > 0) AS distinct_skus_in_stock,
    SUM(i.quantity_on_hand) AS total_units_on_hand,
    SUM(i.quantity_on_hand * i.unit_cost_inr) AS inventory_cost_value_inr,
    SUM(i.quantity_on_hand * COALESCE(m.mrp_inr, 0)) AS inventory_retail_mrp_value_inr
FROM inventory i
JOIN medicines m ON i.medicine_id = m.medicine_id;

-- Q02: Branch-wise Inventory Valuation & Stock Health
WITH sku_branch AS (
    SELECT
        branch_id,
        medicine_id,
        SUM(quantity_on_hand) AS total_on_hand,
        MAX(reorder_level) AS reorder_level,
        SUM(quantity_on_hand * unit_cost_inr) AS stock_cost_inr
    FROM inventory
    GROUP BY branch_id, medicine_id
)
SELECT
    b.branch_code,
    b.branch_name,
    COUNT(*) AS stocked_skus,
    SUM(sb.total_on_hand) AS units_on_hand,
    SUM(sb.stock_cost_inr) AS stock_cost_value_inr,
    COUNT(*) FILTER (WHERE sb.total_on_hand = 0) AS out_of_stock_skus,
    COUNT(*) FILTER (WHERE sb.total_on_hand > 0 AND sb.total_on_hand <= sb.reorder_level) AS low_stock_skus
FROM sku_branch sb
JOIN branches b ON sb.branch_id = b.branch_id
GROUP BY b.branch_id, b.branch_code, b.branch_name
ORDER BY stock_cost_value_inr DESC;

-- Q03: Low-Stock Products Requiring Replenishment (Top 30 urgent SKUs)
WITH sku_branch AS (
    SELECT
        i.branch_id,
        i.medicine_id,
        SUM(i.quantity_on_hand) AS total_on_hand,
        MAX(i.reorder_level) AS reorder_level,
        ROUND(AVG(i.unit_cost_inr), 2) AS avg_unit_cost_inr
    FROM inventory i
    GROUP BY i.branch_id, i.medicine_id
)
SELECT
    b.branch_code,
    m.sku_code,
    m.medicine_name,
    c.category_name,
    sb.total_on_hand,
    sb.reorder_level,
    (sb.reorder_level - sb.total_on_hand) AS deficit_below_reorder,
    sb.avg_unit_cost_inr
FROM sku_branch sb
JOIN branches b ON sb.branch_id = b.branch_id
JOIN medicines m ON sb.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
WHERE sb.total_on_hand > 0
  AND sb.total_on_hand <= sb.reorder_level
ORDER BY deficit_below_reorder DESC, sb.total_on_hand ASC
LIMIT 30;

-- Q04: Out-of-Stock SKU-Branch Locations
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
    b.branch_code,
    b.city,
    m.sku_code,
    m.medicine_name,
    c.category_name,
    sb.reorder_level
FROM sku_branch sb
JOIN branches b ON sb.branch_id = b.branch_id
JOIN medicines m ON sb.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
WHERE sb.total_on_hand = 0
ORDER BY b.branch_code, m.medicine_name
LIMIT 30;

-- Q05: Expiry Risk Bucket Summary (relative to snapshot date 2026-11-30)
SELECT
    CASE
        WHEN expiry_date < DATE '2026-11-30' THEN '1. Expired (< 2026-11-30)'
        WHEN expiry_date <= DATE '2026-11-30' + INTERVAL '30 days' THEN '2. Critical (0-30 Days)'
        WHEN expiry_date <= DATE '2026-11-30' + INTERVAL '60 days' THEN '3. High Risk (31-60 Days)'
        WHEN expiry_date <= DATE '2026-11-30' + INTERVAL '90 days' THEN '4. Watchlist (61-90 Days)'
        ELSE '5. Safe (> 90 Days)'
    END AS expiry_risk_bucket,
    COUNT(*) AS active_batch_count,
    SUM(quantity_on_hand) AS units_at_risk,
    SUM(quantity_on_hand * unit_cost_inr) AS cost_value_at_risk_inr
FROM inventory
WHERE quantity_on_hand > 0
GROUP BY 1
ORDER BY 1;

-- Q06: Detailed Top 25 Expiring / Expired Inventory Lots (<= 90 days)
SELECT
    b.branch_code,
    m.sku_code,
    m.medicine_name,
    i.batch_number,
    i.expiry_date,
    (i.expiry_date - DATE '2026-11-30') AS days_to_expiry,
    i.quantity_on_hand,
    (i.quantity_on_hand * i.unit_cost_inr) AS cost_at_risk_inr
FROM inventory i
JOIN branches b ON i.branch_id = b.branch_id
JOIN medicines m ON i.medicine_id = m.medicine_id
WHERE i.quantity_on_hand > 0
  AND i.expiry_date <= DATE '2026-11-30' + INTERVAL '90 days'
ORDER BY i.expiry_date ASC, cost_at_risk_inr DESC
LIMIT 25;

-- Q07: Inventory Turnover & Days of Inventory Held by Category
WITH cat_inv AS (
    SELECT
        m.category_id,
        SUM(i.quantity_on_hand) AS ending_units,
        SUM(i.quantity_on_hand * i.unit_cost_inr) AS ending_inv_cost_inr
    FROM inventory i
    JOIN medicines m ON i.medicine_id = m.medicine_id
    GROUP BY m.category_id
),
cat_cogs AS (
    SELECT
        m.category_id,
        SUM(si.quantity) AS units_sold,
        SUM(si.quantity * si.unit_cost_inr) AS total_cogs_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY m.category_id
)
SELECT
    c.category_name,
    ci.ending_units,
    COALESCE(cc.units_sold, 0) AS units_sold,
    ci.ending_inv_cost_inr,
    COALESCE(cc.total_cogs_inr, 0.00) AS total_cogs_inr,
    ROUND(COALESCE(cc.total_cogs_inr, 0) / NULLIF(ci.ending_inv_cost_inr, 0), 2) AS inventory_turnover_ratio
FROM cat_inv ci
JOIN categories c ON ci.category_id = c.category_id
LEFT JOIN cat_cogs cc ON ci.category_id = cc.category_id
ORDER BY total_cogs_inr DESC
LIMIT 25;

-- Q08: Inventory Ageing Distribution (based on manufacture_date to 2026-11-30)
SELECT
    CASE
        WHEN (DATE '2026-11-30' - manufacture_date) <= 180 THEN '1. Fresh (0-6 Months)'
        WHEN (DATE '2026-11-30' - manufacture_date) <= 365 THEN '2. Standard (6-12 Months)'
        WHEN (DATE '2026-11-30' - manufacture_date) <= 730 THEN '3. Ageing (12-24 Months)'
        ELSE '4. Old Stock (24+ Months)'
    END AS batch_age_bucket,
    COUNT(*) AS active_batches,
    SUM(quantity_on_hand) AS units_on_hand,
    SUM(quantity_on_hand * unit_cost_inr) AS inventory_value_inr
FROM inventory
WHERE quantity_on_hand > 0
GROUP BY 1
ORDER BY 1;

-- Q09: Reorder Recommendations (Assumption: 14-day safety buffer + 5-day avg lead time on 90-day velocity)
WITH trailing_90d_demand AS (
    SELECT
        s.branch_id,
        si.medicine_id,
        SUM(si.quantity) AS units_sold_90d
    FROM sales s
    JOIN sales_items si ON s.sale_id = si.sale_id
    WHERE s.order_status = 'COMPLETED'
      AND s.order_date BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
    GROUP BY s.branch_id, si.medicine_id
),
current_stock AS (
    SELECT
        branch_id,
        medicine_id,
        SUM(quantity_on_hand) AS on_hand,
        MAX(reorder_level) AS reorder_level,
        ROUND(AVG(unit_cost_inr), 2) AS avg_unit_cost_inr
    FROM inventory
    GROUP BY branch_id, medicine_id
)
SELECT
    b.branch_code,
    m.sku_code,
    m.medicine_name,
    cs.on_hand,
    cs.reorder_level,
    COALESCE(td.units_sold_90d, 0) AS demand_90d_units,
    ROUND(COALESCE(td.units_sold_90d, 0) / 90.0, 2) AS daily_velocity,
    GREATEST(
        cs.reorder_level * 2 - cs.on_hand,
        CEIL((COALESCE(td.units_sold_90d, 0) / 90.0) * 19)::INTEGER - cs.on_hand
    ) AS recommended_order_qty,
    ROUND(
        GREATEST(
            cs.reorder_level * 2 - cs.on_hand,
            CEIL((COALESCE(td.units_sold_90d, 0) / 90.0) * 19)::INTEGER - cs.on_hand
        ) * cs.avg_unit_cost_inr,
        2
    ) AS est_procurement_cost_inr
FROM current_stock cs
JOIN branches b ON cs.branch_id = b.branch_id
JOIN medicines m ON cs.medicine_id = m.medicine_id
LEFT JOIN trailing_90d_demand td ON cs.branch_id = td.branch_id AND cs.medicine_id = td.medicine_id
WHERE cs.on_hand <= cs.reorder_level
ORDER BY demand_90d_units DESC, cs.on_hand ASC
LIMIT 30;
