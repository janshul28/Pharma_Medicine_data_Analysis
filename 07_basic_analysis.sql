-- ============================================================================
-- 07_basic_analysis.sql
-- Module A: Basic SQL Analysis (15 Business Queries)
-- Demonstrates: SELECT, WHERE, ORDER BY, DISTINCT, LIMIT, COUNT, SUM, AVG,
--               MIN, MAX, GROUP BY, HAVING, CASE WHEN.
-- Data Scope: Real public medicine catalogue (categories, manufacturers,
--             medicines) plus basic discount check on synthetic sales_items.
-- ============================================================================

-- Q01: Total number of medicines in the cleaned catalogue
SELECT
    COUNT(*) AS total_medicines,
    COUNT(*) FILTER (WHERE is_price_available) AS priced_medicines,
    COUNT(*) FILTER (WHERE NOT is_price_available) AS unpriced_medicines,
    SUM(raw_duplicate_count) AS raw_records_consolidated
FROM medicines;

-- Q02: Number of unique manufacturers in the catalogue
SELECT
    COUNT(DISTINCT manufacturer_id) AS unique_manufacturers,
    COUNT(DISTINCT LOWER(TRIM(manufacturer_name))) AS unique_normalized_names
FROM manufacturers;

-- Q03: Number of therapeutic product categories and parent groups
SELECT
    COUNT(DISTINCT category_id) AS total_categories,
    COUNT(DISTINCT parent_group) AS total_parent_groups
FROM categories;

-- Q04: Top 15 most expensive medicines (INR)
SELECT
    m.sku_code,
    m.medicine_name,
    mf.manufacturer_name,
    c.category_name,
    m.dosage_form,
    m.mrp_inr
FROM medicines m
JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
JOIN categories c ON m.category_id = c.category_id
WHERE m.mrp_inr IS NOT NULL
ORDER BY m.mrp_inr DESC, m.medicine_name ASC
LIMIT 15;

-- Q05: Top 15 cheapest medicines (INR)
SELECT
    m.sku_code,
    m.medicine_name,
    mf.manufacturer_name,
    c.category_name,
    m.dosage_form,
    m.mrp_inr
FROM medicines m
JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
JOIN categories c ON m.category_id = c.category_id
WHERE m.mrp_inr IS NOT NULL
ORDER BY m.mrp_inr ASC, m.medicine_name ASC
LIMIT 15;

-- Q06: Overall medicine price summary statistics (INR)
SELECT
    COUNT(mrp_inr) AS priced_sku_count,
    ROUND(AVG(mrp_inr), 2) AS avg_mrp_inr,
    MIN(mrp_inr) AS min_mrp_inr,
    MAX(mrp_inr) AS max_mrp_inr,
    ROUND(STDDEV_SAMP(mrp_inr), 2) AS stddev_mrp_inr
FROM medicines
WHERE mrp_inr IS NOT NULL;

-- Q07: Medicines and average price by manufacturer (manufacturers with >= 25 SKUs)
SELECT
    mf.manufacturer_name,
    COUNT(m.medicine_id) AS total_skus,
    COUNT(m.mrp_inr) AS priced_skus,
    ROUND(AVG(m.mrp_inr), 2) AS avg_mrp_inr,
    MIN(m.mrp_inr) AS min_mrp_inr,
    MAX(m.mrp_inr) AS max_mrp_inr
FROM manufacturers mf
JOIN medicines m ON mf.manufacturer_id = m.manufacturer_id
GROUP BY mf.manufacturer_id, mf.manufacturer_name
HAVING COUNT(m.medicine_id) >= 25
ORDER BY total_skus DESC, avg_mrp_inr DESC
LIMIT 25;

-- Q08: Products count and share by category (top 25 categories)
SELECT
    c.category_name,
    c.parent_group,
    COUNT(m.medicine_id) AS product_count,
    ROUND(COUNT(m.medicine_id) * 100.0 / SUM(COUNT(m.medicine_id)) OVER (), 2) AS catalog_share_pct
FROM categories c
JOIN medicines m ON c.category_id = m.category_id
GROUP BY c.category_id, c.category_name, c.parent_group
ORDER BY product_count DESC
LIMIT 25;

-- Q09: Products with missing price or missing patient review information
SELECT
    COUNT(*) AS total_skus,
    COUNT(*) FILTER (WHERE mrp_inr IS NULL) AS missing_price_count,
    COUNT(*) FILTER (WHERE review_count = 0) AS zero_reviews_count,
    COUNT(*) FILTER (WHERE mrp_inr IS NULL AND review_count = 0) AS missing_both_count,
    COUNT(*) FILTER (WHERE strength_text IS NULL OR TRIM(strength_text) = '') AS missing_strength_count
FROM medicines;

-- Q10: Medicines priced strictly above overall average MRP (top 25 ordered by MRP)
SELECT
    m.sku_code,
    m.medicine_name,
    c.category_name,
    m.mrp_inr,
    ROUND(m.mrp_inr - (SELECT AVG(mrp_inr) FROM medicines WHERE mrp_inr IS NOT NULL), 2) AS premium_above_avg_inr
FROM medicines m
JOIN categories c ON m.category_id = c.category_id
WHERE m.mrp_inr > (SELECT AVG(mrp_inr) FROM medicines WHERE mrp_inr IS NOT NULL)
ORDER BY m.mrp_inr DESC
LIMIT 25;

-- Q11: Category-wise average pricing (categories with >= 15 priced products)
SELECT
    c.category_name,
    COUNT(m.mrp_inr) AS priced_skus,
    ROUND(AVG(m.mrp_inr), 2) AS avg_mrp_inr,
    MIN(m.mrp_inr) AS min_mrp_inr,
    MAX(m.mrp_inr) AS max_mrp_inr
FROM categories c
JOIN medicines m ON c.category_id = m.category_id
WHERE m.mrp_inr IS NOT NULL
GROUP BY c.category_id, c.category_name
HAVING COUNT(m.mrp_inr) >= 15
ORDER BY avg_mrp_inr DESC
LIMIT 25;

-- Q12: Top 15 manufacturers with the highest product count
SELECT
    mf.manufacturer_name,
    COUNT(m.medicine_id) AS medicine_count,
    COUNT(DISTINCT m.category_id) AS categories_covered,
    ROUND(AVG(m.mrp_inr), 2) AS avg_mrp_inr
FROM manufacturers mf
JOIN medicines m ON mf.manufacturer_id = m.manufacturer_id
GROUP BY mf.manufacturer_id, mf.manufacturer_name
ORDER BY medicine_count DESC
LIMIT 15;

-- Q13: Medicine price classification using CASE WHEN
SELECT
    CASE
        WHEN mrp_inr IS NULL THEN '1. Unpriced'
        WHEN mrp_inr < 50 THEN '2. Budget (<50 INR)'
        WHEN mrp_inr < 150 THEN '3. Standard (50-149 INR)'
        WHEN mrp_inr < 500 THEN '4. Mid-Premium (150-499 INR)'
        WHEN mrp_inr < 2000 THEN '5. High-Value (500-1999 INR)'
        ELSE '6. Specialty (2000+ INR)'
    END AS price_band,
    COUNT(*) AS sku_count,
    ROUND(AVG(mrp_inr), 2) AS avg_mrp_inr,
    MIN(mrp_inr) AS min_mrp_inr,
    MAX(mrp_inr) AS max_mrp_inr
FROM medicines
GROUP BY 1
ORDER BY 1;

-- Q14: Products sold with retail discounts (synthetic operational data)
SELECT
    m.sku_code,
    m.medicine_name,
    COUNT(si.sales_item_id) AS discounted_line_count,
    SUM(si.quantity) AS units_sold_discounted,
    ROUND(AVG(si.discount_pct), 2) AS avg_discount_pct,
    SUM(si.discount_amount_inr) AS total_discount_given_inr
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
WHERE s.order_status = 'COMPLETED'
  AND si.discount_pct > 0
GROUP BY m.medicine_id, m.sku_code, m.medicine_name
ORDER BY total_discount_given_inr DESC
LIMIT 20;

-- Q15: Top 20 salt compositions by product count
SELECT
    salt_composition,
    COUNT(*) AS product_count,
    COUNT(DISTINCT manufacturer_id) AS competing_manufacturers,
    ROUND(AVG(mrp_inr), 2) AS avg_mrp_inr,
    MIN(mrp_inr) AS min_mrp_inr,
    MAX(mrp_inr) AS max_mrp_inr
FROM medicines
GROUP BY salt_composition
ORDER BY product_count DESC
LIMIT 20;
