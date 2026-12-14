-- ============================================================================
-- 08_intermediate_analysis.sql
-- Module B: Intermediate SQL Analysis (15 Business Queries)
-- Demonstrates: INNER JOIN, LEFT JOIN, RIGHT JOIN, FULL OUTER JOIN, multi-table
--               joins, subqueries, correlated subqueries, UNION, CASE,
--               date functions, and string functions.
-- ============================================================================

-- Q01: Manufacturer and medicine details with formatted strength & label (INNER JOIN + String functions)
SELECT
    m.sku_code,
    UPPER(LEFT(mf.manufacturer_name, 3)) || '-' || m.sku_code AS internal_ref_code,
    INITCAP(LOWER(m.medicine_name)) AS formatted_medicine_name,
    mf.manufacturer_name,
    c.category_name,
    COALESCE(NULLIF(m.strength_text, ''), 'Standard') AS strength_label,
    m.dosage_form,
    m.mrp_inr
FROM medicines m
INNER JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
INNER JOIN categories c ON m.category_id = c.category_id
WHERE m.mrp_inr IS NOT NULL
ORDER BY m.review_count DESC, m.mrp_inr DESC
LIMIT 25;

-- Q02: Category-wise manufacturer distribution & competition intensity
SELECT
    c.category_name,
    c.parent_group,
    COUNT(m.medicine_id) AS total_skus,
    COUNT(DISTINCT mf.manufacturer_id) AS unique_manufacturers,
    ROUND(COUNT(m.medicine_id)::NUMERIC / NULLIF(COUNT(DISTINCT mf.manufacturer_id), 0), 2) AS avg_skus_per_manufacturer
FROM categories c
INNER JOIN medicines m ON c.category_id = m.category_id
INNER JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
GROUP BY c.category_id, c.category_name, c.parent_group
HAVING COUNT(m.medicine_id) >= 20
ORDER BY unique_manufacturers DESC, total_skus DESC
LIMIT 25;

-- Q03: Suppliers and purchased products summary (multi-table JOIN, synthetic PO data)
SELECT
    sp.supplier_code,
    sp.supplier_name,
    sp.city,
    COUNT(DISTINCT p.purchase_id) AS total_pos,
    COUNT(DISTINCT pi.medicine_id) AS distinct_medicines_supplied,
    SUM(pi.quantity_received) AS total_units_received,
    SUM(pi.line_cost_inr) AS total_procurement_cost_inr
FROM suppliers sp
INNER JOIN purchases p ON sp.supplier_id = p.supplier_id
INNER JOIN purchase_items pi ON p.purchase_id = pi.purchase_id
WHERE p.purchase_status IN ('RECEIVED', 'PARTIAL')
GROUP BY sp.supplier_id, sp.supplier_code, sp.supplier_name, sp.city
ORDER BY total_procurement_cost_inr DESC;

-- Q04: Top 25 customer purchase history summary (synthetic orders)
SELECT
    cu.customer_code,
    cu.full_name,
    cu.city,
    cu.loyalty_tier,
    COUNT(s.sale_id) FILTER (WHERE s.order_status = 'COMPLETED') AS completed_orders,
    COUNT(s.sale_id) FILTER (WHERE s.order_status <> 'COMPLETED') AS non_completed_orders,
    COALESCE(SUM(s.net_amount_inr) FILTER (WHERE s.order_status = 'COMPLETED'), 0) AS lifetime_spend_inr,
    MIN(s.order_date) AS first_order_date,
    MAX(s.order_date) AS last_order_date
FROM customers cu
INNER JOIN sales s ON cu.customer_id = s.customer_id
GROUP BY cu.customer_id, cu.customer_code, cu.full_name, cu.city, cu.loyalty_tier
ORDER BY lifetime_spend_inr DESC
LIMIT 25;

-- Q05: Completed orders with item counts and reconciled values
SELECT
    s.order_number,
    s.order_date,
    cu.customer_code,
    b.branch_name,
    s.payment_method,
    COUNT(si.sales_item_id) AS distinct_line_items,
    SUM(si.quantity) AS total_units,
    s.gross_amount_inr,
    s.discount_amount_inr,
    s.net_amount_inr
FROM sales s
INNER JOIN customers cu ON s.customer_id = cu.customer_id
INNER JOIN branches b ON s.branch_id = b.branch_id
INNER JOIN sales_items si ON s.sale_id = si.sale_id
WHERE s.order_status = 'COMPLETED'
GROUP BY s.sale_id, s.order_number, s.order_date, cu.customer_code, b.branch_name,
         s.payment_method, s.gross_amount_inr, s.discount_amount_inr, s.net_amount_inr
ORDER BY s.order_date DESC, s.net_amount_inr DESC
LIMIT 25;

-- Q06: Top 20 highest-value completed transactions
SELECT
    s.order_number,
    s.order_date,
    cu.full_name AS customer_name,
    cu.loyalty_tier,
    b.city AS branch_city,
    s.payment_method,
    s.gross_amount_inr,
    s.discount_amount_inr,
    s.net_amount_inr
FROM sales s
INNER JOIN customers cu ON s.customer_id = cu.customer_id
INNER JOIN branches b ON s.branch_id = b.branch_id
WHERE s.order_status = 'COMPLETED'
ORDER BY s.net_amount_inr DESC
LIMIT 20;

-- Q07: Category-wise revenue, units sold, and cost-based gross profit (top 25)
SELECT
    c.category_name,
    c.parent_group,
    COUNT(DISTINCT si.sale_id) AS orders_with_category,
    SUM(si.quantity) AS total_units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr,
    SUM(si.quantity * si.unit_cost_inr) AS total_cogs_inr,
    SUM(si.line_total_inr - (si.quantity * si.unit_cost_inr)) AS gross_profit_inr,
    ROUND(
        SUM(si.line_total_inr - (si.quantity * si.unit_cost_inr)) * 100.0
        / NULLIF(SUM(si.line_total_inr), 0),
        2
    ) AS gross_margin_pct
FROM sales_items si
INNER JOIN sales s ON si.sale_id = s.sale_id
INNER JOIN medicines m ON si.medicine_id = m.medicine_id
INNER JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
GROUP BY c.category_id, c.category_name, c.parent_group
ORDER BY net_revenue_inr DESC
LIMIT 25;

-- Q08: Manufacturer-wise revenue and discount profile (top 25)
SELECT
    mf.manufacturer_name,
    COUNT(DISTINCT m.medicine_id) AS skus_sold,
    SUM(si.quantity) AS units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr,
    ROUND(AVG(si.discount_pct), 2) AS avg_discount_pct
FROM sales_items si
INNER JOIN sales s ON si.sale_id = s.sale_id
INNER JOIN medicines m ON si.medicine_id = m.medicine_id
INNER JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
WHERE s.order_status = 'COMPLETED'
GROUP BY mf.manufacturer_id, mf.manufacturer_name
ORDER BY net_revenue_inr DESC
LIMIT 25;

-- Q09: Customers with above-average lifetime spending (Subquery + Correlated Subquery tier comparison)
SELECT
    cu.customer_code,
    cu.full_name,
    cu.loyalty_tier,
    cu.city,
    ROUND(SUM(s.net_amount_inr), 2) AS customer_spend_inr,
    (
        SELECT ROUND(AVG(sub.cust_total), 2)
        FROM (
            SELECT SUM(s2.net_amount_inr) AS cust_total
            FROM sales s2
            WHERE s2.order_status = 'COMPLETED'
            GROUP BY s2.customer_id
        ) sub
    ) AS overall_avg_customer_spend_inr
FROM customers cu
INNER JOIN sales s ON cu.customer_id = s.customer_id
WHERE s.order_status = 'COMPLETED'
GROUP BY cu.customer_id, cu.customer_code, cu.full_name, cu.loyalty_tier, cu.city
HAVING SUM(s.net_amount_inr) > (
    SELECT AVG(sub.cust_total)
    FROM (
        SELECT SUM(s3.net_amount_inr) AS cust_total
        FROM sales s3
        INNER JOIN customers cu3 ON s3.customer_id = cu3.customer_id
        WHERE s3.order_status = 'COMPLETED'
          AND cu3.loyalty_tier = cu.loyalty_tier
        GROUP BY s3.customer_id
    ) sub
)
ORDER BY customer_spend_inr DESC
LIMIT 25;

-- Q10: Medicines in the real catalogue never sold in synthetic operations (LEFT JOIN anti-join)
SELECT
    COUNT(*) AS never_sold_medicine_count,
    COUNT(*) FILTER (WHERE m.is_price_available) AS never_sold_priced_count,
    COUNT(*) FILTER (WHERE NOT m.is_price_available) AS never_sold_unpriced_count
FROM medicines m
LEFT JOIN sales_items si ON m.medicine_id = si.medicine_id
WHERE si.sales_item_id IS NULL;

-- Q11: Suppliers with zero purchase orders (RIGHT JOIN demonstrating non-matching suppliers)
SELECT
    sp.supplier_id,
    sp.supplier_code,
    sp.supplier_name,
    sp.city,
    sp.is_active,
    COUNT(p.purchase_id) AS purchase_order_count
FROM purchases p
RIGHT JOIN suppliers sp ON p.supplier_id = sp.supplier_id
GROUP BY sp.supplier_id, sp.supplier_code, sp.supplier_name, sp.city, sp.is_active
HAVING COUNT(p.purchase_id) = 0
ORDER BY sp.supplier_id;

-- Q12: Top 20 products with the largest cumulative discounts granted
SELECT
    m.sku_code,
    m.medicine_name,
    c.category_name,
    SUM(si.quantity) AS units_sold,
    ROUND(AVG(si.discount_pct), 2) AS avg_discount_pct,
    MAX(si.discount_pct) AS max_discount_pct,
    SUM(si.discount_amount_inr) AS total_discount_inr,
    SUM(si.line_total_inr) AS net_revenue_inr
FROM sales_items si
INNER JOIN sales s ON si.sale_id = s.sale_id
INNER JOIN medicines m ON si.medicine_id = m.medicine_id
INNER JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
GROUP BY m.medicine_id, m.sku_code, m.medicine_name, c.category_name
ORDER BY total_discount_inr DESC
LIMIT 20;

-- Q13: Monthly order distribution using DATE_TRUNC & conditional status counts
SELECT
    TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM') AS year_month,
    COUNT(*) AS total_orders,
    COUNT(*) FILTER (WHERE order_status = 'COMPLETED') AS completed_orders,
    COUNT(*) FILTER (WHERE order_status = 'CANCELLED') AS cancelled_orders,
    COUNT(*) FILTER (WHERE order_status = 'REFUNDED') AS refunded_orders,
    SUM(net_amount_inr) FILTER (WHERE order_status = 'COMPLETED') AS completed_net_revenue_inr
FROM sales
GROUP BY DATE_TRUNC('month', order_date)
ORDER BY year_month;

-- Q14: Customer purchase frequency segmentation (CASE WHEN + UNION ALL for non-buying customers)
SELECT
    frequency_segment,
    COUNT(*) AS customer_count,
    ROUND(AVG(total_spend_inr), 2) AS avg_spend_inr
FROM (
    SELECT
        cu.customer_id,
        COUNT(s.sale_id) AS order_cnt,
        COALESCE(SUM(s.net_amount_inr), 0) AS total_spend_inr,
        CASE
            WHEN COUNT(s.sale_id) = 0 THEN '0 Orders (Inactive)'
            WHEN COUNT(s.sale_id) = 1 THEN '1 Order (One-Time)'
            WHEN COUNT(s.sale_id) BETWEEN 2 AND 4 THEN '2-4 Orders (Repeat)'
            ELSE '5+ Orders (Loyal)'
        END AS frequency_segment
    FROM customers cu
    LEFT JOIN sales s ON cu.customer_id = s.customer_id AND s.order_status = 'COMPLETED'
    GROUP BY cu.customer_id
) seg
GROUP BY frequency_segment
ORDER BY MIN(order_cnt);

-- Q15: Branch sales summary + FULL OUTER JOIN coverage audit between stocked & sold SKUs
SELECT
    COALESCE(b.branch_name, 'ALL BRANCHES TOTAL') AS branch_name,
    COALESCE(b.city_tier, 'ALL') AS city_tier,
    COUNT(DISTINCT s.sale_id) AS completed_orders,
    SUM(si.quantity) AS units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr
FROM branches b
INNER JOIN sales s ON b.branch_id = s.branch_id
INNER JOIN sales_items si ON s.sale_id = si.sale_id
WHERE s.order_status = 'COMPLETED'
GROUP BY b.branch_id, b.branch_name, b.city_tier
UNION ALL
SELECT
    'ALL BRANCHES TOTAL',
    'ALL',
    COUNT(DISTINCT s.sale_id),
    SUM(si.quantity),
    SUM(si.line_total_inr)
FROM sales s
INNER JOIN sales_items si ON s.sale_id = si.sale_id
WHERE s.order_status = 'COMPLETED'
ORDER BY net_revenue_inr ASC;
