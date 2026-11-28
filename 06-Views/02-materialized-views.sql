-- ----------------------------------------------------------------------------
-- MATERIALIZED VIEWS
-- ----------------------------------------------------------------------------
-- A materialized view stores the query RESULT on disk. Reads are fast, but
-- the data is a snapshot: it stays old until you run REFRESH.
--
--   Feature        | View                    | Materialized view
--   ---------------+-------------------------+--------------------------------
--   Stores data    | No                      | Yes
--   Speed          | Runs the query each time| Reads stored result (fast)
--   Data freshness | Always current          | Old until REFRESH
--   Can have index | No                      | Yes
--   Best for       | Simple reuse / security | Heavy reports and dashboards

-- Sales per category (completed orders only)
DROP MATERIALIZED VIEW IF EXISTS mv_category_sales;

CREATE MATERIALIZED VIEW mv_category_sales AS
SELECT
    cat.category_id,
    cat.category_name,
    COUNT(DISTINCT o.order_id)       AS completed_orders,
    SUM(oi.quantity * oi.unit_price) AS total_sales
FROM categories cat
JOIN products p     ON p.category_id = cat.category_id
JOIN order_items oi ON oi.product_id = p.product_id
JOIN orders o       ON o.order_id = oi.order_id
WHERE o.status = 'completed'
GROUP BY cat.category_id, cat.category_name;

SELECT * FROM mv_category_sales ORDER BY total_sales DESC;


-- Monthly sales
DROP MATERIALIZED VIEW IF EXISTS mv_monthly_sales;

CREATE MATERIALIZED VIEW mv_monthly_sales AS
SELECT
    CAST(DATE_TRUNC('month', o.order_date) AS DATE) AS sales_month,
    COUNT(DISTINCT o.order_id)                      AS completed_orders,
    SUM(oi.quantity * oi.unit_price)                AS total_sales
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status = 'completed'
GROUP BY DATE_TRUNC('month', o.order_date);

SELECT * FROM mv_monthly_sales ORDER BY sales_month;


-- Indexes work on materialized views.
-- A UNIQUE index is required for REFRESH ... CONCURRENTLY.
CREATE UNIQUE INDEX idx_mv_category_sales_category_id ON mv_category_sales (category_id);
CREATE UNIQUE INDEX idx_mv_monthly_sales_month        ON mv_monthly_sales (sales_month);


-- ----------------------------------------------------------------------------
-- STALE DATA AND REFRESH
-- ----------------------------------------------------------------------------
-- Order 3 is 'processing'. We mark it completed inside a transaction:
-- the materialized view does not notice until it is refreshed.
BEGIN;

UPDATE orders SET status = 'completed' WHERE order_id = 3;

SELECT total_sales FROM mv_category_sales WHERE category_name = 'Electronics';   -- old value

REFRESH MATERIALIZED VIEW mv_category_sales;

SELECT total_sales FROM mv_category_sales WHERE category_name = 'Electronics';   -- new value

ROLLBACK;                                                                        -- undoes the update and the refresh

-- Normal refresh: locks the view while it rebuilds
REFRESH MATERIALIZED VIEW mv_category_sales;

-- Concurrent refresh: readers are not blocked (needs a UNIQUE index)
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_category_sales;


-- ----------------------------------------------------------------------------
-- MANAGE MATERIALIZED VIEWS
-- ----------------------------------------------------------------------------

-- List them and check whether they hold data
SELECT matviewname, ispopulated
FROM pg_matviews
WHERE schemaname = 'public'
ORDER BY matviewname;

-- Create without data first, fill it later
-- CREATE MATERIALIZED VIEW mv_example AS SELECT * FROM products WITH NO DATA;
-- REFRESH MATERIALIZED VIEW mv_example;

-- Drop (examples, not executed)
-- DROP MATERIALIZED VIEW IF EXISTS mv_category_sales;
-- DROP MATERIALIZED VIEW IF EXISTS mv_monthly_sales;

-- VIEWS END
