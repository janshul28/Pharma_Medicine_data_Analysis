# License & Data Provenance Notes

## 1. Project Code & Documentation
Unless otherwise specified, the SQL scripts, Python ETL/analytics scripts, schema designs, and documentation in this repository are original project work created for portfolio and educational purposes.

## 2. Real Medicine Catalogue Dataset
- **Dataset Name:** PharmaLens: 200k Medicine Catalog (`base_catalog.json`)
- **Source Repository:** [https://huggingface.co/datasets/sinhal/indian-pharma-dataset-2026-augast](https://huggingface.co/datasets/sinhal/indian-pharma-dataset-2026-augast)
- **Author / Maintainer:** `sinhal` (Hugging Face Hub)
- **License:** MIT License
- **Download Method:** Official Hugging Face HTTPS `resolve/main/base_catalog.json` via `scripts/download_dataset.py` (no authentication bypass, no scraping).
- **Preservation Rule:** The downloaded file in `data/raw/base_catalog.json` is preserved completely unchanged. Provenance metadata and SHA-256 checksums are recorded in `data/raw/dataset_manifest.json`.
- **Known Limitations of Source Data:**
  1. Retail prices are point-in-time reference MRP/retail values in INR and may not reflect live pharmacy pricing or discounts.
  2. Not all records include market prices or patient reviews.
  3. Does **not** contain actual Tata 1mg company sales, customer orders, warehouse stock, supplier contracts, or financial metrics.

## 3. Synthetic Operational Business Data
- **Files:** Stored separately in `data/synthetic/` (`customers.csv`, `suppliers.csv`, `branches.csv`, `sales.csv`, `sales_items.csv`, `purchases.csv`, `purchase_items.csv`, `inventory.csv`, `inventory_movements.csv`, `price_history.csv`, `calendar.csv`).
- **Generation:** Created deterministically using Python (`Faker`, `NumPy`, `Pandas`) with a fixed random seed (`RANDOM_SEED=42`).
- **Disclaimer:** All operational, customer, supplier, branch, order, purchase, and inventory records are **100% synthetic** (`is_synthetic = TRUE` / `data_source = 'SYNTHETIC'`) and must **never** be interpreted or presented as actual Tata 1mg business records.

## 4. Medical Disclaimer
This project is strictly for **SQL data engineering, relational database design, and business analytics** demonstration. Nothing in this repository constitutes medical advice, clinical guidance, or patient diagnosis.
