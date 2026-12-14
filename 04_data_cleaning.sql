-- ============================================================================
-- 04_data_cleaning.sql
-- Purpose: SQL-side hygiene normalization, CRUD audit demonstration, and
--          in-database verification of cleaned catalogue records.
-- ============================================================================

BEGIN;

-- 1. Ensure leading/trailing and multi-space normalization across text columns
UPDATE categories
SET category_name = TRIM(REGEXP_REPLACE(category_name, '\s+', ' ', 'g'))
WHERE category_name <> TRIM(REGEXP_REPLACE(category_name, '\s+', ' ', 'g'));

UPDATE manufacturers
SET manufacturer_name = TRIM(REGEXP_REPLACE(manufacturer_name, '\s+', ' ', 'g')),
    normalized_name = LOWER(TRIM(REGEXP_REPLACE(manufacturer_name, '[^a-zA-Z0-9 ]', '', 'g')))
WHERE manufacturer_name <> TRIM(REGEXP_REPLACE(manufacturer_name, '\s+', ' ', 'g'));

UPDATE medicines
SET medicine_name    = TRIM(REGEXP_REPLACE(medicine_name, '\s+', ' ', 'g')),
    salt_composition = TRIM(REGEXP_REPLACE(salt_composition, '\s+', ' ', 'g')),
    is_price_available = (mrp_inr IS NOT NULL AND mrp_inr > 0)
WHERE medicine_name <> TRIM(REGEXP_REPLACE(medicine_name, '\s+', ' ', 'g'))
   OR salt_composition <> TRIM(REGEXP_REPLACE(salt_composition, '\s+', ' ', 'g'))
   OR is_price_available IS DISTINCT FROM (mrp_inr IS NOT NULL AND mrp_inr > 0);

-- 2. Demonstrate safe SQL CRUD lifecycle on a non-destructive audit table
CREATE TABLE IF NOT EXISTS data_cleaning_log (
    log_id          SERIAL PRIMARY KEY,
    executed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    stage_name      VARCHAR(80) NOT NULL,
    records_checked INTEGER     NOT NULL,
    notes           TEXT        NOT NULL
);

DELETE FROM data_cleaning_log WHERE stage_name = 'SQL_POST_IMPORT_HYGIENE';

INSERT INTO data_cleaning_log (stage_name, records_checked, notes)
SELECT
    'SQL_POST_IMPORT_HYGIENE',
    COUNT(*),
    FORMAT(
        'Verified %s unique medicines consolidated from %s raw records (%s priced, %s unpriced).',
        COUNT(*),
        COALESCE(SUM(raw_duplicate_count), 0),
        COUNT(*) FILTER (WHERE is_price_available),
        COUNT(*) FILTER (WHERE NOT is_price_available)
    )
FROM medicines;

COMMIT;

SELECT * FROM data_cleaning_log ORDER BY log_id DESC LIMIT 5;
