/*
===============================================================================
SQL MASTERY | 13 - SCHEMAS AND SEQUENCES
Database: PostgreSQL

Purpose: CREATE SCHEMA | search_path | CREATE SEQUENCE | IDENTITY
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- SCHEMAS
-- ----------------------------------------------------------------------------
-- A schema is a namespace (a folder) inside a database that groups tables,
-- views, functions and types. Our store tables live in the "public" schema.
--
-- Typical uses:
--   * Separate areas of an application (sales, hr, analytics)
--   * Keep staging / raw data away from clean data
--   * Allow the same table name in two places (staging.customers, public.customers)
--   * Give different roles access to different schemas

-- Clean start (these are practice schemas, the public schema is never dropped)
DROP SCHEMA IF EXISTS analytics CASCADE;
DROP SCHEMA IF EXISTS staging   CASCADE;

CREATE SCHEMA analytics;
CREATE SCHEMA staging;

-- List the schemas
SELECT schema_name
FROM information_schema.schemata
WHERE schema_name NOT LIKE 'pg\_%'
  AND schema_name <> 'information_schema'
ORDER BY schema_name;

-- Where am I?
SELECT current_database() AS database_name, current_schema() AS current_schema, current_user AS user_name;


-- ----------------------------------------------------------------------------
-- OBJECTS INSIDE A SCHEMA (use schema_name.object_name)
-- ----------------------------------------------------------------------------
CREATE TABLE analytics.daily_sales (
    sale_date    DATE PRIMARY KEY,
    total_orders INT NOT NULL,
    total_sales  NUMERIC(12, 2) NOT NULL
);

INSERT INTO analytics.daily_sales (sale_date, total_orders, total_sales)
SELECT
    o.order_date,
    COUNT(DISTINCT o.order_id),
    SUM(oi.quantity * oi.unit_price)
FROM public.orders o
JOIN public.order_items oi ON oi.order_id = o.order_id
WHERE o.status = 'completed'
GROUP BY o.order_date;

CREATE VIEW analytics.v_monthly_sales AS
SELECT
    CAST(DATE_TRUNC('month', sale_date) AS DATE) AS sales_month,
    SUM(total_orders)                           AS total_orders,
    SUM(total_sales)                            AS total_sales
FROM analytics.daily_sales
GROUP BY DATE_TRUNC('month', sale_date);

SELECT * FROM analytics.v_monthly_sales ORDER BY sales_month;

-- Tables of every practice schema
SELECT schemaname, tablename
FROM pg_tables
WHERE schemaname IN ('analytics', 'staging')
ORDER BY schemaname, tablename;


-- ----------------------------------------------------------------------------
-- search_path: which schemas are searched for names without a prefix
-- ----------------------------------------------------------------------------
SHOW search_path;                                          -- "$user", public

-- Same table name in two schemas
CREATE TABLE staging.customers (LIKE public.customers);

INSERT INTO staging.customers
SELECT * FROM public.customers
WHERE customer_id <= 3;

SELECT COUNT(*) AS public_customers  FROM public.customers;       -- 15
SELECT COUNT(*) AS staging_customers FROM staging.customers;      -- 3

-- Without a prefix, the first schema in search_path that has the table wins
SET search_path TO staging, public;
SELECT COUNT(*) AS customers_found FROM customers;                -- 3 (staging.customers)

SET search_path TO analytics, public;
SELECT COUNT(*) AS days_with_sales FROM daily_sales;              -- no prefix needed now

RESET search_path;                                                -- back to the default

-- Make a setting permanent (examples, not executed):
--   ALTER DATABASE sql_mastery SET search_path TO public, analytics;
--   ALTER ROLE analyst_user SET search_path TO analytics, public;


-- ----------------------------------------------------------------------------
-- MANAGING SCHEMAS
-- ----------------------------------------------------------------------------

-- Move a table to another schema
ALTER TABLE staging.customers SET SCHEMA analytics;
SELECT schemaname, tablename FROM pg_tables WHERE tablename = 'customers' ORDER BY schemaname;

-- Rename a schema (and rename it back)
ALTER SCHEMA analytics RENAME TO reporting;
ALTER SCHEMA reporting RENAME TO analytics;

-- Permissions work per schema (examples, not executed):
--   GRANT USAGE ON SCHEMA analytics TO readonly_role;
--   GRANT SELECT ON ALL TABLES IN SCHEMA analytics TO readonly_role;
--   REVOKE ALL ON SCHEMA analytics FROM readonly_role;

-- DROP SCHEMA name;           fails if the schema still has objects
-- DROP SCHEMA name CASCADE;   drops the schema and everything inside it


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP SCHEMA IF EXISTS analytics CASCADE;
DROP SCHEMA IF EXISTS staging   CASCADE;
