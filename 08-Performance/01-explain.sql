/*
===============================================================================
SQL MASTERY | 08 - PERFORMANCE
Database: PostgreSQL

Purpose: EXPLAIN | EXPLAIN ANALYZE | INDEX TYPES
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- UPDATE STATISTICS
-- ----------------------------------------------------------------------------
-- The planner chooses a plan using table statistics. ANALYZE refreshes them.
ANALYZE;


-- ----------------------------------------------------------------------------
-- EXPLAIN: show the plan WITHOUT running the query
-- ----------------------------------------------------------------------------
EXPLAIN
SELECT * FROM products WHERE price > 3000;

-- How to read a plan:
--   Seq Scan      : reads the whole table
--   Index Scan    : uses an index, then reads matching rows from the table
--   Index Only Scan: answers from the index alone
--   Bitmap Heap Scan: collects row locations from an index, then reads the table in order
--   Nested Loop / Hash Join / Merge Join : the three join methods
--   cost=0.00..1.30 : estimated start-up cost .. total cost (arbitrary units)
--   rows            : estimated number of rows
--   width           : estimated row size in bytes


-- ----------------------------------------------------------------------------
-- EXPLAIN ANALYZE: RUN the query and show real timings
-- ----------------------------------------------------------------------------
EXPLAIN ANALYZE
SELECT * FROM orders WHERE customer_id = 1;

-- Extra detail: memory/disk blocks used
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE customer_id = 1;

-- Plan of a join with a filter and an aggregate
EXPLAIN ANALYZE
SELECT c.category_name, SUM(oi.quantity * oi.unit_price) AS total_sales
FROM categories c
JOIN products p     ON p.category_id = c.category_id
JOIN order_items oi ON oi.product_id = p.product_id
JOIN orders o       ON o.order_id = oi.order_id
WHERE o.status = 'completed'
GROUP BY c.category_name;

-- Machine-readable format (used by plan visualizer tools)
EXPLAIN (ANALYZE, FORMAT JSON)
SELECT * FROM orders WHERE customer_id = 1;

-- IMPORTANT: EXPLAIN ANALYZE really executes the statement.
-- For INSERT / UPDATE / DELETE, wrap it in a transaction and roll back.
BEGIN;

EXPLAIN ANALYZE
UPDATE products SET stock_quantity = stock_quantity WHERE product_id = 1;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- WHY DOES POSTGRESQL USE A SEQ SCAN ON OUR SMALL TABLES?
-- ----------------------------------------------------------------------------
-- With only a few rows, reading the whole table is cheaper than using an index,
-- so the planner correctly ignores the index. To SEE the index plan, turn off
-- sequential scans for this session only (for learning, never in production).

SET enable_seqscan = OFF;

EXPLAIN ANALYZE
SELECT * FROM orders WHERE customer_id = 1;      -- now uses idx_orders_customer_id

RESET enable_seqscan;


-- ----------------------------------------------------------------------------
-- COMMON REASONS AN INDEX IS NOT USED
-- ----------------------------------------------------------------------------
--   * The table is small (as here)
--   * The query reads a large part of the table
--   * A function is applied to the column:  WHERE LOWER(email) = '...'
--     (fix: create an expression index, see 02-index-types.sql)
--   * LIKE starts with a wildcard:          WHERE product_name LIKE '%mouse'
--   * Data types do not match, or statistics are outdated (run ANALYZE)
--
-- Other useful tools:
--   VACUUM ANALYZE;                    -- clean dead rows and refresh statistics
--   SELECT * FROM pg_stat_user_tables; -- how often tables are scanned
