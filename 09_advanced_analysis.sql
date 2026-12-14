-- ============================================================================
-- 09_advanced_analysis.sql
-- Module C: Advanced SQL Analysis (20 Business Queries)
-- Demonstrates: WITH / Multiple CTEs, WITH RECURSIVE, ROW_NUMBER, RANK,
--               DENSE_RANK, NTILE, LAG, LEAD, FIRST_VALUE, LAST_VALUE,
--               Running Totals, Moving Averages, PERCENTILE_CONT, and
--               Conditional Aggregation.
-- ============================================================================

-- Q01: Top 5 medicines by revenue within top therapeutic categories (DENSE_RANK)
WITH med_rev AS (
    SELECT
        c.category_name,
        m.sku_code,
        m.medicine_name,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    JOIN categories c ON m.category_id = c.category_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.category_name, m.medicine_id, m.sku_code, m.medicine_name
),
ranked AS (
    SELECT
        *,
        DENSE_RANK() OVER (PARTITION BY category_name ORDER BY net_revenue_inr DESC) AS cat_rev_rank
    FROM med_rev
)
SELECT
    category_name,
    cat_rev_rank,
    sku_code,
    medicine_name,
    units_sold,
    net_revenue_inr
FROM ranked
WHERE cat_rev_rank <= 5
ORDER BY category_name, cat_rev_rank
LIMIT 60;

-- Q02: Continuous monthly revenue series using WITH RECURSIVE + LAG
WITH RECURSIVE month_spine AS (
    SELECT DATE '2024-02-01' AS month_start
    UNION ALL
    SELECT (month_start + INTERVAL '1 month')::DATE
    FROM month_spine
    WHERE month_start < DATE '2026-11-01'
),
monthly_sales AS (
    SELECT
        DATE_TRUNC('month', order_date)::DATE AS month_start,
        COUNT(*) AS completed_orders,
        SUM(net_amount_inr) AS net_revenue_inr
    FROM sales
    WHERE order_status = 'COMPLETED'
    GROUP BY 1
)
SELECT
    TO_CHAR(ms.month_start, 'YYYY-MM') AS year_month,
    COALESCE(m.completed_orders, 0) AS completed_orders,
    COALESCE(m.net_revenue_inr, 0.00) AS net_revenue_inr,
    COALESCE(m.net_revenue_inr, 0.00) - LAG(COALESCE(m.net_revenue_inr, 0.00)) OVER (ORDER BY ms.month_start) AS mom_delta_inr
FROM month_spine ms
LEFT JOIN monthly_sales m ON ms.month_start = m.month_start
ORDER BY ms.month_start;

-- Q03: Month-over-month growth percentage with LAG and LEAD lookahead
WITH monthly AS (
    SELECT
        TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM') AS year_month,
        SUM(net_amount_inr) AS net_revenue_inr
    FROM sales
    WHERE order_status = 'COMPLETED'
    GROUP BY 1
)
SELECT
    year_month,
    net_revenue_inr,
    LAG(net_revenue_inr) OVER (ORDER BY year_month) AS prev_month_revenue_inr,
    LEAD(net_revenue_inr) OVER (ORDER BY year_month) AS next_month_revenue_inr,
    ROUND(
        (net_revenue_inr - LAG(net_revenue_inr) OVER (ORDER BY year_month)) * 100.0
        / NULLIF(LAG(net_revenue_inr) OVER (ORDER BY year_month), 0),
        2
    ) AS mom_growth_pct
FROM monthly
ORDER BY year_month;

-- Q04: Quarterly sales trends and Quarter-over-Quarter growth
WITH quarterly AS (
    SELECT
        c.year,
        c.quarter,
        c.year || '-Q' || c.quarter AS year_quarter,
        COUNT(DISTINCT s.sale_id) AS completed_orders,
        SUM(s.net_amount_inr) AS net_revenue_inr,
        ROUND(AVG(s.net_amount_inr), 2) AS avg_order_value_inr
    FROM sales s
    JOIN calendar c ON s.order_date = c.calendar_date
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.year, c.quarter
)
SELECT
    year_quarter,
    completed_orders,
    net_revenue_inr,
    avg_order_value_inr,
    LAG(net_revenue_inr) OVER (ORDER BY year, quarter) AS prev_quarter_revenue_inr,
    ROUND(
        (net_revenue_inr - LAG(net_revenue_inr) OVER (ORDER BY year, quarter)) * 100.0
        / NULLIF(LAG(net_revenue_inr) OVER (ORDER BY year, quarter), 0),
        2
    ) AS qoq_growth_pct
FROM quarterly
ORDER BY year, quarter;

-- Q05: Running cumulative revenue across calendar months
WITH monthly AS (
    SELECT
        c.year,
        c.year_month,
        SUM(s.net_amount_inr) AS monthly_revenue_inr
    FROM sales s
    JOIN calendar c ON s.order_date = c.calendar_date
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.year, c.year_month
)
SELECT
    year,
    year_month,
    monthly_revenue_inr,
    SUM(monthly_revenue_inr) OVER (PARTITION BY year ORDER BY year_month) AS ytd_cumulative_revenue_inr,
    SUM(monthly_revenue_inr) OVER (ORDER BY year_month) AS all_time_cumulative_revenue_inr
FROM monthly
ORDER BY year_month;

-- Q06: Top performing manufacturers with RANK, DENSE_RANK, and gap vs #1 leader (FIRST_VALUE)
WITH mfr_perf AS (
    SELECT
        mf.manufacturer_name,
        COUNT(DISTINCT m.medicine_id) AS skus_sold,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr,
        SUM(si.line_total_inr - si.quantity * si.unit_cost_inr) AS gross_profit_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    JOIN manufacturers mf ON m.manufacturer_id = mf.manufacturer_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY mf.manufacturer_id, mf.manufacturer_name
)
SELECT
    RANK() OVER (ORDER BY net_revenue_inr DESC) AS rev_rank,
    DENSE_RANK() OVER (ORDER BY net_revenue_inr DESC) AS rev_dense_rank,
    manufacturer_name,
    skus_sold,
    units_sold,
    net_revenue_inr,
    gross_profit_inr,
    FIRST_VALUE(manufacturer_name) OVER (ORDER BY net_revenue_inr DESC) AS top_manufacturer,
    ROUND(
        net_revenue_inr * 100.0
        / NULLIF(FIRST_VALUE(net_revenue_inr) OVER (ORDER BY net_revenue_inr DESC), 0),
        2
    ) AS pct_of_leader_revenue
FROM mfr_perf
ORDER BY rev_rank
LIMIT 25;

-- Q07: Customer spending quartiles using NTILE(4)
WITH cust_spend AS (
    SELECT
        cu.customer_id,
        cu.customer_code,
        cu.loyalty_tier,
        COUNT(s.sale_id) AS completed_orders,
        SUM(s.net_amount_inr) AS total_spend_inr
    FROM customers cu
    JOIN sales s ON cu.customer_id = s.customer_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY cu.customer_id, cu.customer_code, cu.loyalty_tier
),
quartiled AS (
    SELECT
        *,
        NTILE(4) OVER (ORDER BY total_spend_inr DESC) AS spend_quartile
    FROM cust_spend
)
SELECT
    spend_quartile,
    CASE spend_quartile
        WHEN 1 THEN 'Q1 - Top 25% VIP'
        WHEN 2 THEN 'Q2 - Upper Mid'
        WHEN 3 THEN 'Q3 - Core Regular'
        ELSE 'Q4 - Entry / Light'
    END AS segment_label,
    COUNT(*) AS customer_count,
    ROUND(AVG(completed_orders), 2) AS avg_orders,
    ROUND(MIN(total_spend_inr), 2) AS min_spend_inr,
    ROUND(AVG(total_spend_inr), 2) AS avg_spend_inr,
    ROUND(MAX(total_spend_inr), 2) AS max_spend_inr,
    SUM(total_spend_inr) AS segment_revenue_inr
FROM quartiled
GROUP BY spend_quartile
ORDER BY spend_quartile;

-- Q08: ABC Inventory & Revenue Classification (80% A / 15% B / 5% C)
WITH sku_rev AS (
    SELECT
        m.medicine_id,
        m.sku_code,
        m.medicine_name,
        c.category_name,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    JOIN categories c ON m.category_id = c.category_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY m.medicine_id, m.sku_code, m.medicine_name, c.category_name
),
pareto AS (
    SELECT
        *,
        SUM(net_revenue_inr) OVER (ORDER BY net_revenue_inr DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_rev_inr,
        SUM(net_revenue_inr) OVER () AS total_rev_inr
    FROM sku_rev
),
classified AS (
    SELECT
        *,
        ROUND(running_rev_inr * 100.0 / NULLIF(total_rev_inr, 0), 2) AS cum_rev_pct,
        CASE
            WHEN (running_rev_inr - net_revenue_inr) / NULLIF(total_rev_inr, 0) < 0.80 THEN 'A (Top 80% Revenue)'
            WHEN (running_rev_inr - net_revenue_inr) / NULLIF(total_rev_inr, 0) < 0.95 THEN 'B (Next 15% Revenue)'
            ELSE 'C (Bottom 5% Revenue)'
        END AS abc_class
    FROM pareto
)
SELECT
    abc_class,
    COUNT(*) AS sku_count,
    SUM(units_sold) AS total_units_sold,
    SUM(net_revenue_inr) AS class_revenue_inr,
    ROUND(SUM(net_revenue_inr) * 100.0 / MAX(total_rev_inr), 2) AS actual_revenue_share_pct
FROM classified
GROUP BY abc_class
ORDER BY abc_class;

-- Q09: Slow-moving medicines (stocked SKUs with lowest turnover ratio)
WITH stock_summary AS (
    SELECT
        medicine_id,
        SUM(quantity_on_hand) AS current_on_hand,
        SUM(quantity_on_hand * unit_cost_inr) AS stock_cost_value_inr
    FROM inventory
    GROUP BY medicine_id
),
sales_summary AS (
    SELECT
        si.medicine_id,
        COALESCE(SUM(si.quantity), 0) AS total_units_sold,
        MAX(s.order_date) AS last_sold_date
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY si.medicine_id
)
SELECT
    m.sku_code,
    m.medicine_name,
    c.category_name,
    st.current_on_hand,
    COALESCE(sa.total_units_sold, 0) AS total_units_sold,
    ROUND(COALESCE(sa.total_units_sold, 0)::NUMERIC / NULLIF(st.current_on_hand + COALESCE(sa.total_units_sold, 0), 0), 4) AS sell_through_ratio,
    st.stock_cost_value_inr,
    sa.last_sold_date
FROM stock_summary st
JOIN medicines m ON st.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
LEFT JOIN sales_summary sa ON st.medicine_id = sa.medicine_id
WHERE st.current_on_hand > 0
ORDER BY sell_through_ratio ASC, st.stock_cost_value_inr DESC
LIMIT 25;

-- Q10: Fast-moving medicines (highest sell-through velocity & units sold)
WITH sales_vel AS (
    SELECT
        si.medicine_id,
        SUM(si.quantity) AS units_sold,
        COUNT(DISTINCT si.sale_id) AS order_appearances,
        SUM(si.line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY si.medicine_id
),
stock_now AS (
    SELECT medicine_id, SUM(quantity_on_hand) AS current_on_hand
    FROM inventory
    GROUP BY medicine_id
)
SELECT
    RANK() OVER (ORDER BY sv.units_sold DESC) AS volume_rank,
    m.sku_code,
    m.medicine_name,
    c.category_name,
    sv.units_sold,
    sv.order_appearances,
    COALESCE(sn.current_on_hand, 0) AS current_on_hand,
    sv.net_revenue_inr
FROM sales_vel sv
JOIN medicines m ON sv.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
LEFT JOIN stock_now sn ON sv.medicine_id = sn.medicine_id
ORDER BY volume_rank
LIMIT 25;

-- Q11: Medicine sales ranking overall and percentile within dosage form
WITH med_sales AS (
    SELECT
        m.dosage_form,
        m.sku_code,
        m.medicine_name,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY m.medicine_id, m.dosage_form, m.sku_code, m.medicine_name
)
SELECT
    dosage_form,
    sku_code,
    medicine_name,
    units_sold,
    net_revenue_inr,
    ROW_NUMBER() OVER (PARTITION BY dosage_form ORDER BY net_revenue_inr DESC) AS rank_in_dosage_form,
    ROUND((PERCENT_RANK() OVER (ORDER BY net_revenue_inr) * 100)::NUMERIC, 2) AS overall_revenue_percentile
FROM med_sales
ORDER BY net_revenue_inr DESC
LIMIT 30;

-- Q12: Supplier purchase & delivery performance ranking
WITH sup_metrics AS (
    SELECT
        sp.supplier_code,
        sp.supplier_name,
        COUNT(DISTINCT p.purchase_id) AS po_count,
        SUM(p.total_cost_inr) AS total_spend_inr,
        ROUND(AVG(p.actual_delivery_date - p.order_date), 2) AS avg_actual_lead_days,
        ROUND(
            COUNT(*) FILTER (WHERE p.actual_delivery_date <= p.expected_delivery_date) * 100.0
            / NULLIF(COUNT(*) FILTER (WHERE p.actual_delivery_date IS NOT NULL), 0),
            2
        ) AS on_time_delivery_pct
    FROM suppliers sp
    JOIN purchases p ON sp.supplier_id = p.supplier_id
    WHERE p.purchase_status IN ('RECEIVED', 'PARTIAL')
    GROUP BY sp.supplier_id, sp.supplier_code, sp.supplier_name
)
SELECT
    DENSE_RANK() OVER (ORDER BY total_spend_inr DESC) AS spend_rank,
    DENSE_RANK() OVER (ORDER BY on_time_delivery_pct DESC) AS timeliness_rank,
    supplier_code,
    supplier_name,
    po_count,
    total_spend_inr,
    avg_actual_lead_days,
    on_time_delivery_pct
FROM sup_metrics
ORDER BY spend_rank;

-- Q13: Category revenue contribution percentage & cumulative share
WITH cat_rev AS (
    SELECT
        c.category_name,
        SUM(si.line_total_inr) AS net_revenue_inr,
        SUM(si.quantity) AS units_sold
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    JOIN medicines m ON si.medicine_id = m.medicine_id
    JOIN categories c ON m.category_id = c.category_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.category_id, c.category_name
)
SELECT
    ROW_NUMBER() OVER (ORDER BY net_revenue_inr DESC) AS rev_rank,
    category_name,
    units_sold,
    net_revenue_inr,
    ROUND(net_revenue_inr * 100.0 / SUM(net_revenue_inr) OVER (), 2) AS revenue_share_pct,
    ROUND(
        SUM(net_revenue_inr) OVER (ORDER BY net_revenue_inr DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
        * 100.0 / SUM(net_revenue_inr) OVER (),
        2
    ) AS cumulative_share_pct
FROM cat_rev
ORDER BY rev_rank
LIMIT 25;

-- Q14: Price outlier identification using PERCENTILE_CONT IQR fence per category
WITH cat_iqr AS (
    SELECT
        category_id,
        COUNT(*) AS priced_count,
        PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY mrp_inr) AS q1,
        PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY mrp_inr) AS median_mrp,
        PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY mrp_inr) AS q3
    FROM medicines
    WHERE mrp_inr IS NOT NULL
    GROUP BY category_id
    HAVING COUNT(*) >= 15
)
SELECT
    m.sku_code,
    m.medicine_name,
    c.category_name,
    m.mrp_inr,
    ROUND(ci.median_mrp::NUMERIC, 2) AS category_median_mrp,
    ROUND((ci.q3 + 1.5 * (ci.q3 - ci.q1))::NUMERIC, 2) AS iqr_upper_fence,
    ROUND((m.mrp_inr / NULLIF(ci.median_mrp, 0))::NUMERIC, 2) AS multiple_of_cat_median
FROM medicines m
JOIN cat_iqr ci ON m.category_id = ci.category_id
JOIN categories c ON m.category_id = c.category_id
WHERE m.mrp_inr > (ci.q3 + 1.5 * (ci.q3 - ci.q1))
ORDER BY multiple_of_cat_median DESC, m.mrp_inr DESC
LIMIT 25;

-- Q15: Repeat customer inter-order interval analysis using LAG(order_date)
WITH customer_orders AS (
    SELECT
        customer_id,
        order_date,
        LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date, sale_id) AS prev_order_date
    FROM sales
    WHERE order_status = 'COMPLETED'
),
gaps AS (
    SELECT
        customer_id,
        (order_date - prev_order_date) AS days_between_orders
    FROM customer_orders
    WHERE prev_order_date IS NOT NULL
)
SELECT
    COUNT(*) AS repeat_order_events,
    COUNT(DISTINCT customer_id) AS repeat_customers_count,
    ROUND(AVG(days_between_orders), 1) AS avg_days_between_orders,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY days_between_orders) AS median_days_between_orders,
    MIN(days_between_orders) AS min_gap_days,
    MAX(days_between_orders) AS max_gap_days
FROM gaps;

-- Q16: Monthly AOV trend with FIRST_VALUE and LAST_VALUE benchmark comparison
WITH monthly_aov AS (
    SELECT
        TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM') AS year_month,
        COUNT(*) AS orders,
        ROUND(AVG(net_amount_inr), 2) AS aov_inr
    FROM sales
    WHERE order_status = 'COMPLETED'
    GROUP BY 1
)
SELECT
    year_month,
    orders,
    aov_inr,
    FIRST_VALUE(aov_inr) OVER (ORDER BY year_month) AS baseline_first_month_aov,
    LAST_VALUE(aov_inr) OVER (ORDER BY year_month ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS latest_month_aov,
    ROUND(aov_inr - FIRST_VALUE(aov_inr) OVER (ORDER BY year_month), 2) AS change_vs_baseline_inr
FROM monthly_aov
ORDER BY year_month;

-- Q17: Revenue concentration by SKU deciles (NTILE(10))
WITH sku_rev AS (
    SELECT
        medicine_id,
        SUM(line_total_inr) AS net_revenue_inr
    FROM sales_items si
    JOIN sales s ON si.sale_id = s.sale_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY medicine_id
),
deciled AS (
    SELECT
        medicine_id,
        net_revenue_inr,
        NTILE(10) OVER (ORDER BY net_revenue_inr DESC) AS revenue_decile
    FROM sku_rev
)
SELECT
    revenue_decile,
    COUNT(*) AS sku_count,
    SUM(net_revenue_inr) AS decile_revenue_inr,
    ROUND(SUM(net_revenue_inr) * 100.0 / SUM(SUM(net_revenue_inr)) OVER (), 2) AS revenue_share_pct
FROM deciled
GROUP BY revenue_decile
ORDER BY revenue_decile;

-- Q18: Branch performance ranking overall and within region
WITH branch_perf AS (
    SELECT
        b.branch_code,
        b.branch_name,
        b.region,
        b.city_tier,
        COUNT(DISTINCT s.sale_id) AS completed_orders,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr,
        SUM(si.line_total_inr - si.quantity * si.unit_cost_inr) AS gross_profit_inr
    FROM branches b
    JOIN sales s ON b.branch_id = s.branch_id
    JOIN sales_items si ON s.sale_id = si.sale_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY b.branch_id, b.branch_code, b.branch_name, b.region, b.city_tier
)
SELECT
    RANK() OVER (ORDER BY net_revenue_inr DESC) AS national_rank,
    RANK() OVER (PARTITION BY region ORDER BY net_revenue_inr DESC) AS regional_rank,
    branch_code,
    branch_name,
    region,
    city_tier,
    completed_orders,
    units_sold,
    net_revenue_inr,
    gross_profit_inr,
    ROUND(net_revenue_inr / NULLIF(completed_orders, 0), 2) AS branch_aov_inr
FROM branch_perf
ORDER BY national_rank;

-- Q19: 3-Month trailing moving average of monthly net revenue
WITH monthly AS (
    SELECT
        TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM') AS year_month,
        SUM(net_amount_inr) AS net_revenue_inr
    FROM sales
    WHERE order_status = 'COMPLETED'
    GROUP BY 1
)
SELECT
    year_month,
    net_revenue_inr,
    ROUND(AVG(net_revenue_inr) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS moving_avg_3m_inr
FROM monthly
ORDER BY year_month;

-- Q20: Year-over-Year (YoY) monthly revenue comparison (2024 vs 2025 vs 2026)
WITH ym AS (
    SELECT
        c.year,
        c.month,
        c.month_name,
        SUM(s.net_amount_inr) AS net_revenue_inr
    FROM sales s
    JOIN calendar c ON s.order_date = c.calendar_date
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.year, c.month, c.month_name
)
SELECT
    month,
    month_name,
    MAX(net_revenue_inr) FILTER (WHERE year = 2024) AS rev_2024_inr,
    MAX(net_revenue_inr) FILTER (WHERE year = 2025) AS rev_2025_inr,
    MAX(net_revenue_inr) FILTER (WHERE year = 2026) AS rev_2026_inr,
    ROUND(
        (MAX(net_revenue_inr) FILTER (WHERE year = 2025) - MAX(net_revenue_inr) FILTER (WHERE year = 2024)) * 100.0
        / NULLIF(MAX(net_revenue_inr) FILTER (WHERE year = 2024), 0),
        2
    ) AS yoy_2025_vs_2024_pct,
    ROUND(
        (MAX(net_revenue_inr) FILTER (WHERE year = 2026) - MAX(net_revenue_inr) FILTER (WHERE year = 2025)) * 100.0
        / NULLIF(MAX(net_revenue_inr) FILTER (WHERE year = 2025), 0),
        2
    ) AS yoy_2026_vs_2025_pct
FROM ym
GROUP BY month, month_name
ORDER BY month;
