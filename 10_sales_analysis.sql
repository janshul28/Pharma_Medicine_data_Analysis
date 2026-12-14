-- ============================================================================
-- 10_sales_analysis.sql
-- Business Module: Sales Analytics (Synthetic Operational Data)
-- Covers: Total revenue, orders, units sold, AOV, daily sales, monthly sales,
--         category revenue, medicine revenue, branch revenue, repeat customer
--         rate, MoM growth, payment method & order status breakdown.
-- ============================================================================

-- Q01: Overall Sales Performance Summary (Gross, Discounts, Net Revenue, Refunds)
SELECT
    COUNT(*) FILTER (WHERE order_status = 'COMPLETED') AS completed_orders,
    COUNT(*) FILTER (WHERE order_status = 'CANCELLED') AS cancelled_orders,
    COUNT(*) FILTER (WHERE order_status = 'REFUNDED') AS refunded_orders,
    SUM(gross_amount_inr) FILTER (WHERE order_status = 'COMPLETED') AS completed_gross_sales_inr,
    SUM(discount_amount_inr) FILTER (WHERE order_status = 'COMPLETED') AS completed_discounts_inr,
    SUM(net_amount_inr) FILTER (WHERE order_status = 'COMPLETED') AS completed_net_revenue_inr,
    SUM(net_amount_inr) FILTER (WHERE order_status = 'REFUNDED') AS refunded_amount_inr,
    ROUND(AVG(net_amount_inr) FILTER (WHERE order_status = 'COMPLETED'), 2) AS avg_order_value_inr
FROM sales;

-- Q02: Total Units Sold, Average Selling Price & Cost-Based Gross Margin
SELECT
    SUM(si.quantity) AS total_units_sold,
    ROUND(SUM(si.line_total_inr) / NULLIF(SUM(si.quantity), 0), 2) AS weighted_avg_selling_price_inr,
    SUM(si.line_total_inr) AS net_revenue_inr,
    SUM(si.quantity * si.unit_cost_inr) AS total_cogs_inr,
    SUM(si.line_total_inr - si.quantity * si.unit_cost_inr) AS gross_profit_inr,
    ROUND(SUM(si.line_total_inr - si.quantity * si.unit_cost_inr) * 100.0 / NULLIF(SUM(si.line_total_inr), 0), 2) AS gross_margin_pct
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
WHERE s.order_status = 'COMPLETED';

-- Q03: Recent 30 Daily Sales Trend with 7-day rolling average
WITH daily AS (
    SELECT
        order_date,
        COUNT(*) AS orders,
        SUM(net_amount_inr) AS net_revenue_inr
    FROM sales
    WHERE order_status = 'COMPLETED'
    GROUP BY order_date
)
SELECT
    order_date,
    orders,
    net_revenue_inr,
    ROUND(AVG(net_revenue_inr) OVER (ORDER BY order_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS rolling_7d_avg_inr
FROM daily
ORDER BY order_date DESC
LIMIT 30;

-- Q04: Monthly Sales & Month-over-Month Growth
WITH m AS (
    SELECT
        c.year_month,
        COUNT(DISTINCT s.sale_id) AS completed_orders,
        SUM(si.quantity) AS units_sold,
        SUM(si.line_total_inr) AS net_revenue_inr,
        ROUND(SUM(si.line_total_inr) / NULLIF(COUNT(DISTINCT s.sale_id), 0), 2) AS aov_inr
    FROM sales s
    JOIN calendar c ON s.order_date = c.calendar_date
    JOIN sales_items si ON s.sale_id = si.sale_id
    WHERE s.order_status = 'COMPLETED'
    GROUP BY c.year_month
)
SELECT
    year_month,
    completed_orders,
    units_sold,
    net_revenue_inr,
    aov_inr,
    ROUND((net_revenue_inr - LAG(net_revenue_inr) OVER (ORDER BY year_month)) * 100.0 / NULLIF(LAG(net_revenue_inr) OVER (ORDER BY year_month), 0), 2) AS mom_growth_pct
FROM m
ORDER BY year_month;

-- Q05: Top 15 Categories by Sales Revenue
SELECT
    c.category_name,
    c.parent_group,
    SUM(si.quantity) AS units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr,
    ROUND(SUM(si.line_total_inr) * 100.0 / SUM(SUM(si.line_total_inr)) OVER (), 2) AS revenue_share_pct
FROM sales_items si
JOIN sales s ON si.sale_id = s.sale_id
JOIN medicines m ON si.medicine_id = m.medicine_id
JOIN categories c ON m.category_id = c.category_id
WHERE s.order_status = 'COMPLETED'
GROUP BY c.category_id, c.category_name, c.parent_group
ORDER BY net_revenue_inr DESC
LIMIT 15;

-- Q06: Top 15 Medicines by Sales Revenue
SELECT
    m.sku_code,
    m.medicine_name,
    mf.manufacturer_name,
    c.category_name,
    SUM(si.quantity) AS units_sold,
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
LIMIT 15;

-- Q07: Branch Revenue, Orders, and Share
SELECT
    b.branch_code,
    b.branch_name,
    b.city,
    b.region,
    COUNT(DISTINCT s.sale_id) AS completed_orders,
    SUM(si.quantity) AS units_sold,
    SUM(si.line_total_inr) AS net_revenue_inr,
    ROUND(SUM(si.line_total_inr) * 100.0 / SUM(SUM(si.line_total_inr)) OVER (), 2) AS revenue_share_pct
FROM branches b
JOIN sales s ON b.branch_id = s.branch_id
JOIN sales_items si ON s.sale_id = si.sale_id
WHERE s.order_status = 'COMPLETED'
GROUP BY b.branch_id, b.branch_code, b.branch_name, b.city, b.region
ORDER BY net_revenue_inr DESC;

-- Q08: Repeat Customer Rate & Revenue Split (One-Time vs Repeat Buyers)
WITH cust_orders AS (
    SELECT
        customer_id,
        COUNT(*) AS completed_orders,
        SUM(net_amount_inr) AS total_spend_inr
    FROM sales
    WHERE order_status = 'COMPLETED'
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS active_buying_customers,
    COUNT(*) FILTER (WHERE completed_orders = 1) AS one_time_customers,
    COUNT(*) FILTER (WHERE completed_orders >= 2) AS repeat_customers,
    ROUND(COUNT(*) FILTER (WHERE completed_orders >= 2) * 100.0 / NULLIF(COUNT(*), 0), 2) AS repeat_customer_rate_pct,
    SUM(total_spend_inr) FILTER (WHERE completed_orders = 1) AS one_time_revenue_inr,
    SUM(total_spend_inr) FILTER (WHERE completed_orders >= 2) AS repeat_customer_revenue_inr
FROM cust_orders;

-- Q09: Payment Method Mix & Average Order Value
SELECT
    payment_method,
    COUNT(*) AS completed_orders,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS order_share_pct,
    SUM(net_amount_inr) AS net_revenue_inr,
    ROUND(AVG(net_amount_inr), 2) AS avg_order_value_inr
FROM sales
WHERE order_status = 'COMPLETED'
GROUP BY payment_method
ORDER BY net_revenue_inr DESC;
