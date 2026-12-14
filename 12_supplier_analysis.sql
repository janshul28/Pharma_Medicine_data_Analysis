-- ============================================================================
-- 12_supplier_analysis.sql
-- Business Module: Supplier & Procurement Analytics (Synthetic Data)
-- ============================================================================

-- Q01: Supplier Purchase Volume, Total Spend & Contribution %
WITH sup_spend AS (
    SELECT
        sp.supplier_id,
        sp.supplier_code,
        sp.supplier_name,
        sp.city,
        sp.state,
        COUNT(DISTINCT p.purchase_id) AS po_count,
        SUM(pi.quantity_ordered) AS total_units_ordered,
        SUM(pi.quantity_received) AS total_units_received,
        SUM(pi.line_cost_inr) AS total_procurement_cost_inr,
        ROUND(SUM(pi.line_cost_inr) / NULLIF(SUM(pi.quantity_received), 0), 2) AS weighted_avg_unit_cost_inr
    FROM suppliers sp
    LEFT JOIN purchases p ON sp.supplier_id = p.supplier_id AND p.purchase_status IN ('RECEIVED', 'PARTIAL')
    LEFT JOIN purchase_items pi ON p.purchase_id = pi.purchase_id
    GROUP BY sp.supplier_id, sp.supplier_code, sp.supplier_name, sp.city, sp.state
)
SELECT
    DENSE_RANK() OVER (ORDER BY COALESCE(total_procurement_cost_inr, 0) DESC) AS spend_rank,
    supplier_code,
    supplier_name,
    city,
    po_count,
    COALESCE(total_units_ordered, 0) AS total_units_ordered,
    COALESCE(total_units_received, 0) AS total_units_received,
    COALESCE(total_procurement_cost_inr, 0.00) AS total_procurement_cost_inr,
    ROUND(COALESCE(total_procurement_cost_inr, 0) * 100.0 / NULLIF(SUM(COALESCE(total_procurement_cost_inr, 0)) OVER (), 0), 2) AS spend_share_pct,
    weighted_avg_unit_cost_inr
FROM sup_spend
ORDER BY spend_rank, supplier_code;

-- Q02: Supplier Delivery Timeliness & Fill-Rate Performance
SELECT
    sp.supplier_code,
    sp.supplier_name,
    sp.lead_time_days AS contracted_lead_days,
    sp.reliability_score AS profile_reliability_score,
    COUNT(DISTINCT p.purchase_id) AS delivered_pos,
    ROUND(AVG(p.actual_delivery_date - p.order_date), 2) AS avg_actual_lead_days,
    ROUND(AVG(p.actual_delivery_date - p.expected_delivery_date), 2) AS avg_delay_days,
    ROUND(
        COUNT(*) FILTER (WHERE p.actual_delivery_date <= p.expected_delivery_date) * 100.0
        / NULLIF(COUNT(*), 0),
        2
    ) AS on_time_delivery_pct
FROM suppliers sp
JOIN purchases p ON sp.supplier_id = p.supplier_id
WHERE p.purchase_status IN ('RECEIVED', 'PARTIAL')
  AND p.actual_delivery_date IS NOT NULL
GROUP BY sp.supplier_id, sp.supplier_code, sp.supplier_name, sp.lead_time_days, sp.reliability_score
ORDER BY on_time_delivery_pct DESC, delivered_pos DESC;

-- Q03: Supplier Fill Rate (Received vs Ordered Units) & Cancelled PO Rate
SELECT
    sp.supplier_code,
    sp.supplier_name,
    COUNT(DISTINCT p.purchase_id) AS total_pos,
    COUNT(DISTINCT p.purchase_id) FILTER (WHERE p.purchase_status = 'CANCELLED') AS cancelled_pos,
    SUM(pi.quantity_ordered) AS units_ordered,
    SUM(pi.quantity_received) AS units_received,
    ROUND(SUM(pi.quantity_received) * 100.0 / NULLIF(SUM(pi.quantity_ordered), 0), 2) AS unit_fill_rate_pct
FROM suppliers sp
JOIN purchases p ON sp.supplier_id = p.supplier_id
JOIN purchase_items pi ON p.purchase_id = pi.purchase_id
GROUP BY sp.supplier_id, sp.supplier_code, sp.supplier_name
ORDER BY unit_fill_rate_pct ASC, total_pos DESC;

-- Q04: Monthly Procurement Spend Trend
SELECT
    c.year_month,
    COUNT(DISTINCT p.purchase_id) AS po_count,
    SUM(pi.quantity_received) AS units_received,
    SUM(pi.line_cost_inr) AS procurement_spend_inr
FROM purchases p
JOIN calendar c ON p.order_date = c.calendar_date
JOIN purchase_items pi ON p.purchase_id = pi.purchase_id
WHERE p.purchase_status IN ('RECEIVED', 'PARTIAL')
GROUP BY c.year_month
ORDER BY c.year_month;

-- Q05: Top 20 Medicines by Total Procurement Cost
SELECT
    m.sku_code,
    m.medicine_name,
    c.category_name,
    COUNT(DISTINCT p.supplier_id) AS supplier_count,
    SUM(pi.quantity_received) AS total_units_procured,
    ROUND(AVG(pi.unit_cost_inr), 2) AS avg_unit_cost_inr,
    m.mrp_inr AS current_mrp_inr,
    SUM(pi.line_cost_inr) AS total_procurement_cost_inr
FROM purchase_items pi
JOIN purchases p ON pi.purchase_id = p.purchase_id
JOIN medicines m ON pi.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
WHERE p.purchase_status IN ('RECEIVED', 'PARTIAL')
GROUP BY m.medicine_id, m.sku_code, m.medicine_name, c.category_name, m.mrp_inr
ORDER BY total_procurement_cost_inr DESC
LIMIT 20;
