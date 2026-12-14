# Tata 1mg – Pharmaceutical Data Analytics Using SQL

An end-to-end, production-grade **PostgreSQL Data Engineering & SQL Analytics** portfolio project inspired by **Tata 1mg**. It combines a **real, MIT-licensed 195,605-record Indian pharmaceutical medicine catalogue** with a **normalized 14-table 3NF relational schema**, reproducible Python ETL pipelines, **clearly labelled synthetic e-pharmacy operations**, **96 executed SQL analytical queries**, **15 reusable KPI views**, `EXPLAIN (ANALYZE, BUFFERS)` indexing benchmarks, and automated `pytest` + SQL data quality validation.

---

## 1. Business Problem & Objectives

Online pharmacies must balance three competing operational pillars:
1. **Catalogue & Pricing Intelligence:** Standardizing tens of thousands of branded drugs, salt compositions, pack variants, and therapeutic categories while identifying generic bio-equivalent cost-saving opportunities.
2. **Revenue, Margin & Customer Retention:** Tracking Gross Sales vs. Discounts vs. Refunds vs. Cost-Based Gross Profit, Pareto SKU concentration (ABC analysis), branch performance, and repeat buyer retention.
3. **Inventory & Supplier Risk Management:** Monitoring non-negative batch stock, out-of-stock / low-stock alerts, FEFO expiry exposure (30/60/90-day buckets), and supplier on-time delivery.

---

## 2. Technology Stack

- **Database:** PostgreSQL 17.12 (`pg_trgm` extension, `NUMERIC(12,2)`/`NUMERIC(14,2)` exact INR currency types)
- **ETL & Data Engineering:** Python 3.9, `pandas`, `numpy`, `psycopg2-binary`, `Faker` (`en_IN`, fixed `RANDOM_SEED=42`), `python-dotenv`
- **Testing & Quality Assurance:** `pytest` (6 automated schema & quality tests) + `sql/06_data_validation.sql` (16 SQL audit checks)
- **Documentation & BI:** Mermaid ER diagram, Data Dictionary, Power BI 4-page dashboard specification & KPI definitions

---

## 3. Dataset Source, License & Integrity Rule

- **Real Medicine Catalogue:** [sinhal/indian-pharma-dataset-2026-augast](https://huggingface.co/datasets/sinhal/indian-pharma-dataset-2026-augast) (`base_catalog.json`, **MIT License**, `195,605` raw JSON records). Preserved untouched in `data/raw/` with SHA-256 checksum recorded in `data/raw/dataset_manifest.json`.
- **Limitations:** Real catalogue prices represent point-in-time retail MRP snapshots (`1440` unique SKUs lack MRP in source and remain `NULL`). The public dataset does **not** include company orders, customers, suppliers, purchases, or warehouse stock.
- **Strict Provenance Separation:**
  - Real catalogue tables (`categories`, `manufacturers`, `medicines`) carry `data_source = 'REAL_CATALOG'` and `is_synthetic = FALSE` (enforced by PostgreSQL `CHECK` constraints).
  - Simulated operational tables (`customers`, `suppliers`, `branches`, `sales`, `sales_items`, `purchases`, `purchase_items`, `inventory`, `inventory_movements`, `price_history`, `calendar`) carry `data_source = 'SYNTHETIC'` and `is_synthetic = TRUE`. They are **never** presented as actual Tata 1mg company records.

---

## 4. Project Architecture

```text
Tata_1mg_SQL_Analytics/
├── config/database_config.example.json
├── dashboard/
│   ├── dashboard_requirements.md
│   └── kpi_definitions.md
├── data/
│   ├── raw/                  # Untouched base_catalog.json + dataset_manifest.json
│   ├── processed/            # Cleaned categories.csv, manufacturers.csv, medicines.csv
│   └── synthetic/            # Seeded (42) synthetic operational CSVs
├── documentation/
│   ├── assumptions_and_limitations.md
│   ├── data_dictionary.md
│   ├── database_schema.md
│   ├── er_diagram.mmd
│   └── project_methodology.md
├── reports/
│   ├── query_results/        # 96 actual executed CSV outputs + EXPLAIN ANALYZE log
│   ├── business_insights.md
│   ├── data_profiling_report.md
│   ├── data_quality_summary.csv
│   └── final_project_audit.md
├── scripts/
│   ├── download_dataset.py
│   ├── inspect_dataset.py
│   ├── clean_dataset.py
│   ├── generate_synthetic_data.py
│   ├── load_data.py
│   ├── validate_database.py
│   └── export_reports.py
├── sql/
│   ├── 01_database_setup.sql ... 16_indexes_optimization.sql
└── tests/
    ├── test_database.py
    ├── test_data_quality.py
    └── test_sql_queries.md
```

---

## 5. Database Schema (14 Normalized Tables)

See [documentation/er_diagram.mmd](documentation/er_diagram.mmd) and [documentation/database_schema.md](documentation/database_schema.md) for full details.

- **Real Master Catalogue:** `categories` (252), `manufacturers` (986), `medicines` (7,636)
- **Operational Dimensions:** `calendar` (1,065), `branches` (8), `suppliers` (25), `customers` (1,500)
- **Procurement & Inventory:** `purchases` (1,250), `purchase_items` (4,386), `inventory` (4,229), `inventory_movements` (15,888)
- **Sales & Pricing History:** `sales` (4,718), `sales_items` (11,217), `price_history` (1,065)

---

## 6. Data Cleaning Methodology

Profiling (`scripts/inspect_dataset.py`) uncovered **`187,969` verbatim exact duplicates** out of `195,605` raw rows, `₹`-prefixed string prices, whitespace inconsistencies (`8,249` salt rows, `4,252` product name rows), and **`143` multi-price pack variants** sharing identical `(product_name, salt_composition, manufacturer)` at different pack prices.

`scripts/clean_dataset.py` + `sql/04_data_cleaning.sql` + `sql/05_data_transformation.sql`:
1. Trims and normalizes whitespace and canonical dimension keys (`categories`, `manufacturers`).
2. Parses `₹` strings into exact `NUMERIC(12,2)` `mrp_inr` (retaining `NULL` for `1,440` unpriced SKUs).
3. Consolidates `187,969` verbatim duplicates into `7,636` unique SKUs (`raw_duplicate_count` preserved) while keeping multi-price pack variants via `pack_variant_seq`.
4. Derives `dosage_form`, `strength_text`, `price_tier`, `salt_ingredient_count`, and `has_multi_price_variants`.

---

## 7. SQL Concepts Demonstrated

- **Basic (`07_basic_analysis.sql`, 15 queries):** `SELECT`, `WHERE`, `DISTINCT`, `GROUP BY`, `HAVING`, `ORDER BY`, `LIMIT`, `CASE WHEN`, `FILTER (WHERE ...)`, `STDDEV_SAMP`.
- **Intermediate (`08_intermediate_analysis.sql`, 15 queries):** `INNER JOIN`, `LEFT JOIN` anti-join, `RIGHT JOIN`, multi-table joins, scalar & correlated subqueries, `UNION ALL`, `DATE_TRUNC`, `INITCAP`/`STRING_TO_ARRAY`.
- **Advanced (`09_advanced_analysis.sql`, 20 queries):** Multiple CTEs, `WITH RECURSIVE` month spine, `ROW_NUMBER`, `RANK`, `DENSE_RANK`, `NTILE(4)`/`NTILE(10)`, `LAG`, `LEAD`, `FIRST_VALUE`, `LAST_VALUE`, running totals, 3-month & 7-day moving averages (`ROWS BETWEEN`), `PERCENTILE_CONT`, `PERCENT_RANK`.
- **Domain Modules (`10`–`13`):** Sales & YoY growth, FEFO inventory & reorder recommendations, supplier OTIF & fill-rate scorecards, bio-equivalent generic price dispersion & Z-score outliers.
- **Views & Optimization (`14`–`16`):** 15 `vw_kpi_*` views, 1 `mv_monthly_sales_summary` materialized view, composite/partial/GIN `pg_trgm` indexes with `EXPLAIN (ANALYZE, BUFFERS)`.

---

## 8. Key Findings Snapshot

| Metric | Observed Result | Provenance |
| :--- | :--- | :--- |
| Cleaned Unique Medicines / Raw Consolidated | **7,636** unique SKUs (from **195,605** raw) | `REAL_CATALOG` |
| Manufacturers / Therapeutic Categories | **986** manufacturers / **252** categories | `REAL_CATALOG` |
| Catalogue MRP Range (Priced SKUs: 6,196) | **₹1.06** – **₹236,500.00** (Mean **₹911.29**) | `REAL_CATALOG` |
| Completed Net Revenue / Gross Margin | **₹15,619,328.42** / **₹3,398,657.01** (**21.76%**) | `SYNTHETIC` |
| Completed Orders / Units Sold / AOV | **4,298** orders / **21,812** units / **₹3,634.09** AOV | `SYNTHETIC` |
| Repeat Customer Rate | **67.57%** (`725` of `1,073` active buyers) | `SYNTHETIC` |
| ABC Class A Concentration | **51 SKUs** drive **80.01%** of net revenue | `SYNTHETIC` |
| Current Inventory Cost / Retail Value | **₹293.74M** cost / **₹400.38M** MRP (`332,720` units) | `SYNTHETIC` |
| Trigram Index (`pg_trgm`) Search Speedup | **13.55 ms -> 0.97 ms** (**14.0x faster**, 95.8% fewer buffers) | PostgreSQL `EXPLAIN ANALYZE` |

---

## 9. Screenshots & Query Outputs

All 96 executed query outputs are saved as CSVs under `reports/query_results/` (indexed in `reports/query_results/execution_manifest.csv`), alongside `reports/query_results/16_optimization_benchmark.txt`. Power BI dashboard pages and KPI mappings are specified in `dashboard/dashboard_requirements.md`.

*(When publishing to GitHub, add Power BI `.pbix` screenshots or `psql` terminal screenshots into a `docs/images/` folder and link them here.)*

---

## 10. Setup & Execution Instructions

1. **Install Prerequisites:** Python 3.9+ and PostgreSQL 15+ (with `psql` on `PATH` or portable binaries).
2. **Configure Environment:**
   ```bash
   pip install -r requirements.txt
   copy .env.example .env   # Fill in PGHOST, PGPORT, PGDATABASE, PGUSER, PGPASSWORD
   ```
3. **Run the End-to-End Pipeline:**
   ```bash
   python scripts/download_dataset.py
   python scripts/inspect_dataset.py
   python scripts/clean_dataset.py
   python scripts/generate_synthetic_data.py
   psql -h localhost -U postgres -d tata_1mg_pharma_analytics -f sql/01_database_setup.sql
   psql -h localhost -U postgres -d tata_1mg_pharma_analytics -f sql/02_schema_creation.sql
   python scripts/load_data.py
   psql -h localhost -U postgres -d tata_1mg_pharma_analytics -f sql/04_data_cleaning.sql
   psql -h localhost -U postgres -d tata_1mg_pharma_analytics -f sql/05_data_transformation.sql
   python scripts/export_reports.py
   python scripts/validate_database.py
   pytest -v tests
   ```

---

## 11. Limitations & Future Improvements

- **Limitations:** Operational transactions are simulated (`RANDOM_SEED=42`); 1,440 real catalogue SKUs lack source MRP and are excluded from retail transactions; clinical interaction strings are metadata only.
- **Future Improvements:** Parse `drug_interactions` JSON strings into a normalized `drug_interaction_pairs` graph table; connect the included Power BI specification directly to `mv_monthly_sales_summary`; add incremental CDC ETL orchestration (e.g., Airflow/Dagster).
