-- ============================================================================
-- 01_database_setup.sql
-- Purpose: Create the PostgreSQL database and core extensions for
--          Tata 1mg - Pharmaceutical Data Analytics Using SQL.
-- Dialect: PostgreSQL 17
-- Note:    Run database creation against the 'postgres' maintenance database
--          first, then reconnect to 'tata_1mg_pharma_analytics'.
-- ============================================================================

-- Create database if not already created (run via psql or setup script)
-- SELECT 'CREATE DATABASE tata_1mg_pharma_analytics ENCODING ''UTF8'' TEMPLATE template0'
-- WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tata_1mg_pharma_analytics')\gexec

-- Useful PostgreSQL extensions for text search & analytics
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Set standard session defaults
SET timezone = 'Asia/Kolkata';
