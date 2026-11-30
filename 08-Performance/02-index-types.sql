-- ----------------------------------------------------------------------------
-- INDEX TYPES
-- ----------------------------------------------------------------------------
-- An index is a separate structure that helps PostgreSQL find rows without
-- reading the whole table. Cost: extra disk space and slower INSERT / UPDATE.
--
--   Type    | Best for
--   --------+--------------------------------------------------------------
--   B-tree  | Default. =, <, >, BETWEEN, ORDER BY, prefix LIKE 'abc%'
--   Hash    | Only equality (=)
--   BRIN    | Very large tables whose values are stored in order (dates, IDs)
--   GIN     | Values with many parts: JSONB, arrays, full-text search
--   GiST    | Geometric data, ranges, nearest-neighbour search
--   SP-GiST | Non-balanced structures (phone prefixes, IP addresses)
--
-- GIN, GiST and SP-GiST are covered later with JSONB and full-text search.


-- Indexes that already exist on our tables (created in 01-DDL/05-index.sql)
SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN ('products', 'orders', 'order_items', 'customers')
ORDER BY tablename, indexname;


-- ----------------------------------------------------------------------------
-- 1. B-TREE (default)
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_products_price ON products (price);

-- ----------------------------------------------------------------------------
-- 2. COMPOSITE INDEX (more than one column)
-- ----------------------------------------------------------------------------
-- Column order matters: this index helps filters on "status" or on
-- "status + order_date", but not on "order_date" alone.
CREATE INDEX IF NOT EXISTS idx_orders_status_date ON orders (status, order_date);

-- ----------------------------------------------------------------------------
-- 3. PARTIAL INDEX (only some rows)
-- ----------------------------------------------------------------------------
-- Smaller and faster when queries always look at the same subset.
CREATE INDEX IF NOT EXISTS idx_orders_pending ON orders (order_date) WHERE status = 'pending';

-- ----------------------------------------------------------------------------
-- 4. UNIQUE INDEX
-- ----------------------------------------------------------------------------
-- Enforces uniqueness (here: no two customers share a phone number; NULLs are allowed).
CREATE UNIQUE INDEX IF NOT EXISTS idx_customers_phone_unique ON customers (phone) WHERE phone IS NOT NULL;

-- ----------------------------------------------------------------------------
-- 5. EXPRESSION INDEX
-- ----------------------------------------------------------------------------
-- Makes WHERE LOWER(email) = '...' fast (case-insensitive email search).
CREATE INDEX IF NOT EXISTS idx_customers_email_lower ON customers (LOWER(email));

-- ----------------------------------------------------------------------------
-- 6. COVERING INDEX (INCLUDE)
-- ----------------------------------------------------------------------------
-- Extra columns are stored in the index, so the query can use an Index Only Scan.
CREATE INDEX IF NOT EXISTS idx_products_category_covering
ON products (category_id) INCLUDE (product_name, price);

-- ----------------------------------------------------------------------------
-- 7. HASH INDEX
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_customers_state_hash ON customers USING HASH (state);

-- ----------------------------------------------------------------------------
-- 8. BRIN INDEX
-- ----------------------------------------------------------------------------
-- Tiny index that stores min/max values per block of rows.
CREATE INDEX IF NOT EXISTS idx_orders_date_brin ON orders USING BRIN (order_date);


-- Refresh statistics so the planner knows about the new indexes
ANALYZE;


-- ----------------------------------------------------------------------------
-- SEE THE INDEXES IN ACTION
-- (sequential scans are switched off only to force the index plan on tiny tables)
-- ----------------------------------------------------------------------------
SET enable_seqscan = OFF;

EXPLAIN SELECT * FROM products WHERE price > 3000;                                 -- B-tree
EXPLAIN SELECT * FROM orders WHERE status = 'completed' AND order_date >= DATE '2025-06-01';   -- composite
EXPLAIN SELECT * FROM orders WHERE status = 'pending' ORDER BY order_date;         -- partial
EXPLAIN SELECT * FROM customers WHERE LOWER(email) = 'aditi.sharma@example.in';    -- expression
EXPLAIN SELECT product_name, price FROM products WHERE category_id = 1;            -- covering
EXPLAIN SELECT * FROM customers WHERE state = 'Delhi';                             -- hash

RESET enable_seqscan;


-- ----------------------------------------------------------------------------
-- INDEX SIZE AND USAGE
-- ----------------------------------------------------------------------------
SELECT
    relname       AS table_name,
    indexrelname  AS index_name,
    idx_scan      AS times_used,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
ORDER BY relname, indexrelname;

-- Indexes with idx_scan = 0 over a long time are candidates for removal.


-- ----------------------------------------------------------------------------
-- MAINTENANCE (examples, not executed)
-- ----------------------------------------------------------------------------
-- REINDEX INDEX idx_products_price;                               -- rebuild one index
-- REINDEX TABLE products;                                         -- rebuild all indexes of a table
-- CREATE INDEX CONCURRENTLY idx_x ON orders (shipping_city);      -- no write lock; cannot run inside BEGIN ... COMMIT


-- ----------------------------------------------------------------------------
-- CLEANUP (removes the practice indexes created in this file)
-- ----------------------------------------------------------------------------
DROP INDEX IF EXISTS idx_products_price;
DROP INDEX IF EXISTS idx_orders_status_date;
DROP INDEX IF EXISTS idx_orders_pending;
DROP INDEX IF EXISTS idx_customers_phone_unique;
DROP INDEX IF EXISTS idx_customers_email_lower;
DROP INDEX IF EXISTS idx_products_category_covering;
DROP INDEX IF EXISTS idx_customers_state_hash;
DROP INDEX IF EXISTS idx_orders_date_brin;

-- PERFORMANCE END
