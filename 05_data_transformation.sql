-- ============================================================================
-- 05_data_transformation.sql
-- Purpose: Derive analytical attributes and enrichment helper structures
--          (price tiers, salt ingredient counts, batch expiry status).
-- ============================================================================

BEGIN;

-- Add derived analytical columns idempotently on medicines
ALTER TABLE medicines
    ADD COLUMN IF NOT EXISTS price_tier VARCHAR(25),
    ADD COLUMN IF NOT EXISTS salt_ingredient_count SMALLINT,
    ADD COLUMN IF NOT EXISTS has_multi_price_variants BOOLEAN NOT NULL DEFAULT FALSE;

-- Populate price_tier via CASE WHEN classification
UPDATE medicines
SET price_tier = CASE
    WHEN mrp_inr IS NULL THEN 'Unpriced'
    WHEN mrp_inr < 50 THEN 'Budget (<₹50)'
    WHEN mrp_inr < 150 THEN 'Standard (₹50-₹149)'
    WHEN mrp_inr < 500 THEN 'Mid-Premium (₹150-₹499)'
    WHEN mrp_inr < 2000 THEN 'High-Value (₹500-₹1,999)'
    ELSE 'Specialty (₹2,000+)'
END;

-- Count active salt components separated by '+'
UPDATE medicines
SET salt_ingredient_count = ARRAY_LENGTH(STRING_TO_ARRAY(salt_composition, '+'), 1);

-- Flag SKUs that share (medicine_name, salt_composition, manufacturer_id) across multiple pack prices
WITH multi_variant_groups AS (
    SELECT medicine_name, salt_composition, manufacturer_id
    FROM medicines
    GROUP BY medicine_name, salt_composition, manufacturer_id
    HAVING COUNT(*) > 1
)
UPDATE medicines m
SET has_multi_price_variants = TRUE
FROM multi_variant_groups g
WHERE m.medicine_name = g.medicine_name
  AND m.salt_composition = g.salt_composition
  AND m.manufacturer_id = g.manufacturer_id;

COMMIT;

-- Summary check of transformed medicine attributes
SELECT
    price_tier,
    COUNT(*) AS sku_count,
    ROUND(AVG(mrp_inr), 2) AS avg_mrp_inr,
    COUNT(*) FILTER (WHERE has_multi_price_variants) AS multi_price_variant_skus
FROM medicines
GROUP BY price_tier
ORDER BY avg_mrp_inr NULLS LAST;
