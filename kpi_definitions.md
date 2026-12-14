# Pharmaceutical Analytics KPI Definitions

All monetary metrics are denominated in **INR (`₹`)** using exact `NUMERIC(14,2)` / `NUMERIC(12,2)` types (never floating-point).

> **Data Provenance Note:** Catalogue KPIs (`Total Medicines`, `Manufacturer Count`, `Category Count`, `MRP`) reflect the cleaned public Hugging Face catalogue (`data_source = 'REAL_CATALOG'`). Operational KPIs (`Total Revenue`, `Orders`, `Inventory Value`, `Supplier Costs`) reflect clearly labelled simulated transactions (`is_synthetic = TRUE`).

---

## Core KPI Formulas & Accounting Distinctions

| # | KPI Name | SQL View | Exact Formula & Accounting Basis |
| :--- | :--- | :--- | :--- |
| 1 | **Total Revenue (Net)** | `vw_kpi_total_revenue` | `SUM(si.line_total_inr)` for `s.order_status = 'COMPLETED'`, where `line_total_inr = ROUND(quantity * unit_mrp_inr * (1 - discount_pct / 100.0), 2)`. Excludes cancelled/refunded orders (`order_status IN ('CANCELLED', 'REFUNDED')`). |
| 2 | **Gross Sales vs Discounts vs Refunds** | `vw_kpi_total_revenue` | **Gross Sales** = `SUM(quantity * unit_mrp_inr)` on completed orders; **Total Discounts** = `SUM(discount_amount_inr)` on completed orders; **Refunded Amount** = `SUM(net_amount_inr)` where `order_status = 'REFUNDED'`. **Net Revenue** = Gross Sales - Discounts (excluding cancelled/refunded orders). |
| 3 | **Gross Profit & Margin** | `vw_kpi_total_revenue` | Calculated **only** against documented weighted/batch purchase unit cost (`si.unit_cost_inr` derived from `purchases`/`purchase_items`): `SUM(si.line_total_inr - (si.quantity * si.unit_cost_inr))`. Never estimated without cost basis. |
| 4 | **Total Orders** | `vw_kpi_total_orders` | `COUNT(DISTINCT sale_id)` for completed orders (plus separate counts for `CANCELLED` and `REFUNDED` orders). |
| 5 | **Total Medicines** | `vw_kpi_total_medicines` | `COUNT(*)` in `medicines` (broken down into priced vs unpriced and discontinued status). |
| 6 | **Total Units Sold** | `vw_kpi_total_units_sold` | `SUM(si.quantity)` across `order_status = 'COMPLETED'`. |
| 7 | **Average Order Value (AOV)** | `vw_kpi_average_order_value` | `ROUND(SUM(s.net_amount_inr) / NULLIF(COUNT(DISTINCT s.sale_id), 0), 2)` for `order_status = 'COMPLETED'`. |
| 8 | **Average Selling Price (ASP)** | `vw_kpi_average_selling_price` | `ROUND(SUM(si.line_total_inr) / NULLIF(SUM(si.quantity), 0), 2)` (weighted ASP per unit sold) alongside unweighted mean catalogue MRP. |
| 9 | **Monthly Revenue Growth (%)** | `vw_kpi_monthly_revenue_growth` | `ROUND((curr_rev - prev_rev) * 100.0 / NULLIF(prev_rev, 0), 2)` using `LAG(monthly_revenue)` ordered by `year_month`. |
| 10 | **Top 10 Selling Medicines** | `vw_kpi_top_10_selling_medicines` | Top 10 `medicines` ranked by `SUM(si.quantity)` (`DENSE_RANK()`) across completed orders. |
| 11 | **Top 10 Revenue Generating Medicines** | `vw_kpi_top_10_revenue_medicines` | Top 10 `medicines` ranked by `SUM(si.line_total_inr)` across completed orders. |
| 12 | **Top Manufacturers** | `vw_kpi_top_manufacturers` | Manufacturers ranked by completed net revenue, units sold, and active catalogue SKU count. |
| 13 | **Category Revenue Contribution (%)** | `vw_kpi_category_revenue_contribution` | `ROUND(category_revenue * 100.0 / NULLIF(SUM(category_revenue) OVER (), 0), 2)` per category. |
| 14 | **Current Inventory Value** | `vw_kpi_current_inventory_value` | **Cost Valuation** = `SUM(quantity_on_hand * unit_cost_inr)`; **Retail MRP Valuation** = `SUM(quantity_on_hand * m.mrp_inr)` across non-expired active batches. |
| 15 | **Low Stock Count** | `vw_kpi_low_stock_count` | Number of `(branch_id, medicine_id)` SKU-locations where `total_on_hand > 0 AND total_on_hand <= reorder_level`, plus separate count of `out_of_stock` (`total_on_hand = 0`). |
| 16 | **Expiring Products** | `vw_kpi_expiring_products` | Active inventory batches (`quantity_on_hand > 0`) with `expiry_date` already expired (`< reference_date`) or expiring within `30`, `60`, or `90` days. |
| 17 | **Repeat Customer Rate (%)** | `vw_kpi_repeat_customer_rate` | `ROUND(COUNT(*) FILTER (WHERE completed_orders >= 2) * 100.0 / NULLIF(COUNT(*) FILTER (WHERE completed_orders >= 1), 0), 2)` across customers. |
