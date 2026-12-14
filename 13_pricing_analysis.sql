-- ============================================================================
-- 13_pricing_analysis.sql
-- Business Module: Pricing & Discount Analytics
-- Combines real public catalogue MRP data with simulated retail discounts
-- and simulated price_history revisions.
-- ============================================================================

-- Q01: Average, Median & Range of Catalogue MRP by Parent Therapeutic Group (Real Catalogue)
SELECT
    c.parent_group,
    COUNT(m.medicine_id) AS total_skus,
    COUNT(m.mrp_inr) AS priced_skus,
    ROUND(AVG(m.mrp_inr), 2) AS avg_mrp_inr,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY m.mrp_inr)::NUMERIC, 2) AS median_mrp_inr,
    MIN(m.mrp_inr) AS min_mrp_inr,
    MAX(m.mrp_inr) AS max_mrp_inr
FROM categories c
JOIN medicines m ON c.category_id = m.category_id
WHERE m.mrp_inr IS NOT NULL
GROUP BY c.parent_group
ORDER BY median_mrp_inr DESC;

-- Q02: Manufacturer-wise Catalogue Pricing Strategy (Manufacturers with >= 25 priced SKUs)
SELECT
    mf.manufacturer_name,
    COUNT(m.mrp_inr) AS priced_skus,
    ROUND(AVG(m.mrp_inr), 2) AS avg_mrp_inr,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY m.mrp_inr)::NUMERIC, 2) AS median_mrp_inr,
    MIN(m.mrp_inr) AS min_mrp_inr,
    MAX(m.mrp_inr) AS max_mrp_inr
FROM manufacturers mf
JOIN medicines m ON mf.manufacturer_id = m.manufacturer_id
WHERE m.mrp_inr IS NOT NULL
GROUP BY mf.manufacturer_id, mf.manufacturer_name
HAVING COUNT(m.mrp_inr) >= 25
ORDER BY avg_mrp_inr DESC
LIMIT 25;

-- Q03: Retail Discount Distribution across Completed Order Line Items (Synthetic)
SELECT
    CASE
        WHEN si.discount_pct = 0 THEN '0% (No Discount)'
        WHEN si.discount_pct <= 5 THEN '1-5%'
        WHEN si.discount_pct <= 10 THEN '6-10%'
        WHEN si.discount_pct <= 15 THEN '11-15%'
        ELSE '16-20%'
    END AS discount_bucket,
    COUNT(*) AS line_item_count,
    SUM(si.quantity) AS units_sold,
    SUM(si.discount_amount_inr) AS total_discount_inr,
    SUM(si.line_total_inr) AS net_revenue_inr
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
WHERE s.order_status = 'COMPLETED'
GROUP BY 1
ORDER BY MIN(si.discount_pct);

-- Q04: Pack-Size / Multi-Price Variants Sharing Same Brand, Salt & Manufacturer (Real Catalogue)
SELECT
    m.medicine_name,
    mf.manufacturer_name,
    m.salt_composition,
    COUNT(*) AS variant_count,
    MIN(m.mrp_inr) AS lowest_pack_mrp_inr,
    MAX(m.mrp_inr) AS highest_pack_mrp_inr,
    ROUND(MAX(m.mrp_inr) - MIN(m.mrp_inr), 2) AS price_spread_inr,
    ROUND(MAX(m.mrp_inr) / NULLIF(MIN(m.mrp_inr), 0), 2) AS price_ratio
FROM medicines m
JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
WHERE m.has_multi_price_variants = TRUE
  AND m.mrp_inr IS NOT NULL
GROUP BY m.medicine_name, mf.manufacturer_name, m.salt_composition
HAVING COUNT(*) >= 2
ORDER BY price_spread_inr DESC
LIMIT 25;

-- Q05: Generic Bio-Equivalent Salt Price Spread Across Manufacturers (Real Catalogue)
SELECT
    m.salt_composition,
    COUNT(*) AS branded_sku_count,
    COUNT(DISTINCT m.manufacturer_id) AS manufacturer_count,
    MIN(m.mrp_inr) AS cheapest_brand_mrp_inr,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY m.mrp_inr)::NUMERIC, 2) AS median_brand_mrp_inr,
    MAX(m.mrp_inr) AS costliest_brand_mrp_inr,
    ROUND((MAX(m.mrp_inr) - MIN(m.mrp_inr)) * 100.0 / NULLIF(MAX(m.mrp_inr), 0), 2) AS max_generic_savings_pct
FROM medicines m
WHERE m.mrp_inr IS NOT NULL
GROUP BY m.salt_composition
HAVING COUNT(DISTINCT m.manufacturer_id) >= 5
ORDER BY (MAX(m.mrp_inr) - MIN(m.mrp_inr)) DESC
LIMIT 25;

-- Q06: Simulated Historical MRP Revisions Summary (Synthetic price_history)
SELECT
    change_reason,
    COUNT(*) AS revision_events,
    ROUND(AVG(old_mrp_inr), 2) AS avg_old_mrp_inr,
    ROUND(AVG(new_mrp_inr), 2) AS avg_new_mrp_inr,
    ROUND(AVG(change_pct), 2) AS avg_change_pct,
    MIN(change_pct) AS min_change_pct,
    MAX(change_pct) AS max_change_pct
FROM price_history
GROUP BY change_reason
ORDER BY revision_events DESC;

-- Q07: Unusual / Extreme Catalogue Price Outliers (Z-Score >= 3.0 across Priced SKUs)
WITH stats AS (
    SELECT
        AVG(mrp_inr) AS mean_mrp,
        STDDEV_SAMP(mrp_inr) AS std_mrp
    FROM medicines
    WHERE mrp_inr IS NOT NULL
)
SELECT
    m.sku_code,
    m.medicine_name,
    mf.manufacturer_name,
    c.category_name,
    m.mrp_inr,
    ROUND((m.mrp_inr - st.mean_mrp) / NULLIF(st.std_mrp, 0), 2) AS z_score
FROM medicines m
CROSS JOIN stats st
JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
JOIN categories c ON m.category_id = c.category_id
WHERE m.mrp_inr IS NOT NULL
  AND (m.mrp_inr - st.mean_mrp) / NULLIF(st.std_mrp, 0) >= 3.0
ORDER BY m.mrp_inr DESC
LIMIT 25;
