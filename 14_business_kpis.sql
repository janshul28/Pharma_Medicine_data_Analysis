-- ============================================================================
-- 14_business_kpis.sql
-- Purpose: Execute and display all 15 Business KPIs from the reusable views
--          defined in sql/15_views.sql.
-- ============================================================================

-- Q01: KPI 1 - Total Revenue, Discounts, Refunds & Cost-Based Gross Profit
SELECT * FROM vw_kpi_total_revenue;

-- Q02: KPI 2 - Total Orders Breakdown
SELECT * FROM vw_kpi_total_orders;

-- Q03: KPI 3 - Total Medicines in Real Catalogue
SELECT * FROM vw_kpi_total_medicines;

-- Q04: KPI 4 - Total Units Sold
SELECT * FROM vw_kpi_total_units_sold;

-- Q05: KPI 5 - Average Order Value (AOV)
SELECT * FROM vw_kpi_average_order_value;

-- Q06: KPI 6 - Average Selling Price (ASP)
SELECT * FROM vw_kpi_average_selling_price;

-- Q07: KPI 7 - Monthly Revenue Growth
SELECT * FROM vw_kpi_monthly_revenue_growth;

-- Q08: KPI 8 - Top 10 Selling Medicines (Volume)
SELECT * FROM vw_kpi_top_10_selling_medicines;

-- Q09: KPI 9 - Top 10 Revenue Generating Medicines
SELECT * FROM vw_kpi_top_10_revenue_medicines;

-- Q10: KPI 10 - Top 20 Manufacturers
SELECT * FROM vw_kpi_top_manufacturers LIMIT 20;

-- Q11: KPI 11 - Top 20 Category Revenue Contribution
SELECT * FROM vw_kpi_category_revenue_contribution LIMIT 20;

-- Q12: KPI 12 - Current Inventory Value
SELECT * FROM vw_kpi_current_inventory_value;

-- Q13: KPI 13 - Low Stock & Out-of-Stock Count
SELECT * FROM vw_kpi_low_stock_count;

-- Q14: KPI 14 - Expiring Products Summary
SELECT * FROM vw_kpi_expiring_products;

-- Q15: KPI 15 - Repeat Customer Rate
SELECT * FROM vw_kpi_repeat_customer_rate;
