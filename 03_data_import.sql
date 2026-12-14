-- ============================================================================
-- 03_data_import.sql
-- Purpose: Reference psql \copy commands to load cleaned real catalogue CSVs
--          and synthetic operational CSVs from relative project paths.
-- Usage:   Run from Tata_1mg_SQL_Analytics/ root directory:
--          psql -h localhost -U postgres -d tata_1mg_pharma_analytics -f sql/03_data_import.sql
-- ============================================================================

BEGIN;

TRUNCATE TABLE
    price_history,
    inventory_movements,
    inventory,
    sales_items,
    sales,
    purchase_items,
    purchases,
    customers,
    suppliers,
    branches,
    calendar,
    medicines,
    manufacturers,
    categories
RESTART IDENTITY CASCADE;

\copy categories (category_id, category_name, parent_group, data_source, is_synthetic) FROM 'data/processed/categories.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy manufacturers (manufacturer_id, manufacturer_name, normalized_name, country, is_active, data_source, is_synthetic) FROM 'data/processed/manufacturers.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy medicines (medicine_id, sku_code, medicine_name, clean_product_name, salt_composition, clean_salt, dosage_form, strength_text, pack_variant_seq, category_id, manufacturer_id, mrp_inr, price_raw, is_price_available, description, side_effects, drug_interactions, review_count, avg_rating, raw_duplicate_count, is_discontinued, data_source, is_synthetic) FROM 'data/processed/medicines.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');

\copy calendar (calendar_date, year, quarter, month, month_name, year_month, week_of_year, day_of_month, day_of_week, day_name, is_weekend) FROM 'data/synthetic/calendar.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy branches (branch_id, branch_code, branch_name, city, state, region, city_tier, branch_type, opened_date, is_active, data_source, is_synthetic) FROM 'data/synthetic/branches.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy suppliers (supplier_id, supplier_code, supplier_name, contact_person, phone, email, city, state, gstin, lead_time_days, reliability_score, is_active, data_source, is_synthetic) FROM 'data/synthetic/suppliers.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy customers (customer_id, customer_code, full_name, gender, age_group, phone, email, city, state, pincode, registration_date, loyalty_tier, data_source, is_synthetic) FROM 'data/synthetic/customers.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy purchases (purchase_id, po_number, supplier_id, branch_id, order_date, expected_delivery_date, actual_delivery_date, purchase_status, total_cost_inr, data_source, is_synthetic) FROM 'data/synthetic/purchases.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy purchase_items (purchase_item_id, purchase_id, medicine_id, batch_number, manufacture_date, expiry_date, quantity_ordered, quantity_received, unit_cost_inr, line_cost_inr, data_source, is_synthetic) FROM 'data/synthetic/purchase_items.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy inventory (inventory_id, branch_id, medicine_id, batch_number, manufacture_date, expiry_date, quantity_on_hand, reorder_level, unit_cost_inr, last_updated, data_source, is_synthetic) FROM 'data/synthetic/inventory.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy sales (sale_id, order_number, customer_id, branch_id, order_date, order_timestamp, order_status, payment_method, gross_amount_inr, discount_amount_inr, net_amount_inr, data_source, is_synthetic) FROM 'data/synthetic/sales.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy sales_items (sales_item_id, sale_id, medicine_id, quantity, unit_mrp_inr, discount_pct, unit_selling_price_inr, unit_cost_inr, discount_amount_inr, line_total_inr, data_source, is_synthetic) FROM 'data/synthetic/sales_items.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy inventory_movements (movement_id, branch_id, medicine_id, batch_number, movement_date, movement_type, quantity_change, reference_type, reference_id, notes, data_source, is_synthetic) FROM 'data/synthetic/inventory_movements.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');
\copy price_history (price_history_id, medicine_id, effective_date, old_mrp_inr, new_mrp_inr, change_pct, change_reason, data_source, is_synthetic) FROM 'data/synthetic/price_history.csv' WITH (FORMAT CSV, HEADER TRUE, NULL '');

-- Reset sequences after explicit-ID COPY loads
SELECT setval(pg_get_serial_sequence('categories', 'category_id'), COALESCE(MAX(category_id), 1)) FROM categories;
SELECT setval(pg_get_serial_sequence('manufacturers', 'manufacturer_id'), COALESCE(MAX(manufacturer_id), 1)) FROM manufacturers;
SELECT setval(pg_get_serial_sequence('medicines', 'medicine_id'), COALESCE(MAX(medicine_id), 1)) FROM medicines;
SELECT setval(pg_get_serial_sequence('branches', 'branch_id'), COALESCE(MAX(branch_id), 1)) FROM branches;
SELECT setval(pg_get_serial_sequence('suppliers', 'supplier_id'), COALESCE(MAX(supplier_id), 1)) FROM suppliers;
SELECT setval(pg_get_serial_sequence('customers', 'customer_id'), COALESCE(MAX(customer_id), 1)) FROM customers;
SELECT setval(pg_get_serial_sequence('purchases', 'purchase_id'), COALESCE(MAX(purchase_id), 1)) FROM purchases;
SELECT setval(pg_get_serial_sequence('purchase_items', 'purchase_item_id'), COALESCE(MAX(purchase_item_id), 1)) FROM purchase_items;
SELECT setval(pg_get_serial_sequence('inventory', 'inventory_id'), COALESCE(MAX(inventory_id), 1)) FROM inventory;
SELECT setval(pg_get_serial_sequence('sales', 'sale_id'), COALESCE(MAX(sale_id), 1)) FROM sales;
SELECT setval(pg_get_serial_sequence('sales_items', 'sales_item_id'), COALESCE(MAX(sales_item_id), 1)) FROM sales_items;
SELECT setval(pg_get_serial_sequence('inventory_movements', 'movement_id'), COALESCE(MAX(movement_id), 1)) FROM inventory_movements;
SELECT setval(pg_get_serial_sequence('price_history', 'price_history_id'), COALESCE(MAX(price_history_id), 1)) FROM price_history;

COMMIT;
