-- ============================================================================
-- 06_data_validation.sql
-- Purpose: Automated SQL Data Quality & Referential Integrity Checks
-- Returns: check_id, check_name, severity, failed_count, status ('PASS'/'FAIL')
-- ============================================================================

WITH quality_checks AS (
    -- 1. Primary Key / Business Key Uniqueness
    SELECT 'CHK-01' AS check_id, 'Unique medicine sku_code' AS check_name, 'CRITICAL' AS severity,
           (SELECT COUNT(*) - COUNT(DISTINCT sku_code) FROM medicines) AS failed_count
    UNION ALL
    SELECT 'CHK-02', 'Unique sales order_number', 'CRITICAL',
           (SELECT COUNT(*) - COUNT(DISTINCT order_number) FROM sales)
    UNION ALL
    SELECT 'CHK-03', 'Unique purchase po_number', 'CRITICAL',
           (SELECT COUNT(*) - COUNT(DISTINCT po_number) FROM purchases)
    UNION ALL
    -- 2. Foreign Key & Orphan Checks
    SELECT 'CHK-04', 'Orphan medicines without valid category', 'CRITICAL',
           (SELECT COUNT(*) FROM medicines m LEFT JOIN categories c ON m.category_id = c.category_id WHERE c.category_id IS NULL)
    UNION ALL
    SELECT 'CHK-05', 'Orphan medicines without valid manufacturer', 'CRITICAL',
           (SELECT COUNT(*) FROM medicines m LEFT JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id WHERE mf.manufacturer_id IS NULL)
    UNION ALL
    SELECT 'CHK-06', 'Orphan sales_items without valid sale or medicine', 'CRITICAL',
           (SELECT COUNT(*) FROM sales_items si LEFT JOIN sales s ON si.sale_id = s.sale_id LEFT JOIN medicines m ON si.medicine_id = m.medicine_id WHERE s.sale_id IS NULL OR m.medicine_id IS NULL)
    UNION ALL
    -- 3. Invalid Prices, Quantities & Discounts
    SELECT 'CHK-07', 'Non-positive medicine MRP (when priced)', 'CRITICAL',
           (SELECT COUNT(*) FROM medicines WHERE mrp_inr IS NOT NULL AND mrp_inr <= 0)
    UNION ALL
    SELECT 'CHK-08', 'Invalid sales_items quantities or prices', 'CRITICAL',
           (SELECT COUNT(*) FROM sales_items WHERE quantity <= 0 OR unit_mrp_inr <= 0 OR unit_selling_price_inr <= 0 OR unit_cost_inr <= 0 OR discount_pct < 0 OR discount_pct > 100)
    UNION ALL
    SELECT 'CHK-09', 'Invalid purchase_items quantities or costs', 'CRITICAL',
           (SELECT COUNT(*) FROM purchase_items WHERE quantity_ordered <= 0 OR quantity_received < 0 OR quantity_received > quantity_ordered OR unit_cost_inr <= 0)
    UNION ALL
    -- 4. Stock & Date Integrity
    SELECT 'CHK-10', 'Negative inventory quantity_on_hand', 'CRITICAL',
           (SELECT COUNT(*) FROM inventory WHERE quantity_on_hand < 0)
    UNION ALL
    SELECT 'CHK-11', 'Invalid batch dates (expiry_date <= manufacture_date)', 'CRITICAL',
           (SELECT COUNT(*) FROM inventory WHERE expiry_date <= manufacture_date)
           + (SELECT COUNT(*) FROM purchase_items WHERE expiry_date <= manufacture_date)
    UNION ALL
    SELECT 'CHK-12', 'Delivery before PO order_date', 'CRITICAL',
           (SELECT COUNT(*) FROM purchases WHERE actual_delivery_date IS NOT NULL AND actual_delivery_date < order_date)
    UNION ALL
    -- 5. Order Total Reconciliation (Header vs Sum of Line Items)
    SELECT 'CHK-13', 'Sales header vs sales_items total mismatch', 'CRITICAL',
           (SELECT COUNT(*)
            FROM sales s
            JOIN (
                SELECT sale_id,
                       ROUND(SUM(quantity * unit_mrp_inr), 2) AS calc_gross,
                       ROUND(SUM(discount_amount_inr), 2) AS calc_disc,
                       ROUND(SUM(line_total_inr), 2) AS calc_net
                FROM sales_items
                GROUP BY sale_id
            ) agg ON s.sale_id = agg.sale_id
            WHERE ABS(s.gross_amount_inr - agg.calc_gross) > 0.02
               OR ABS(s.discount_amount_inr - agg.calc_disc) > 0.02
               OR ABS(s.net_amount_inr - agg.calc_net) > 0.02)
    UNION ALL
    -- 6. Provenance Integrity (Real vs Synthetic separation)
    SELECT 'CHK-14', 'Real catalogue accidentally flagged synthetic', 'CRITICAL',
           (SELECT COUNT(*) FROM medicines WHERE is_synthetic = TRUE OR data_source <> 'REAL_CATALOG')
    UNION ALL
    SELECT 'CHK-15', 'Synthetic operational rows missing synthetic flag', 'CRITICAL',
           (SELECT COUNT(*) FROM sales WHERE is_synthetic = FALSE OR data_source <> 'SYNTHETIC')
           + (SELECT COUNT(*) FROM purchases WHERE is_synthetic = FALSE OR data_source <> 'SYNTHETIC')
           + (SELECT COUNT(*) FROM inventory WHERE is_synthetic = FALSE OR data_source <> 'SYNTHETIC')
    UNION ALL
    -- 7. Informational Check: Unpriced Real Catalogue SKUs (documented limitation)
    SELECT 'CHK-16', 'Real catalogue SKUs missing MRP (documented NULL)', 'INFO',
           (SELECT COUNT(*) FROM medicines WHERE mrp_inr IS NULL)
)
SELECT
    check_id,
    check_name,
    severity,
    failed_count,
    CASE
        WHEN severity = 'INFO' THEN 'INFO'
        WHEN failed_count = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS status
FROM quality_checks
ORDER BY check_id;
