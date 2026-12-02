/*
===============================================================================
SQL MASTERY | 10 - FUNCTIONS, PROCEDURES AND TRIGGERS
Database: PostgreSQL

Purpose: CREATE FUNCTION | CREATE PROCEDURE | CREATE TRIGGER | PL/pgSQL
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- SQL FUNCTIONS
-- ----------------------------------------------------------------------------
-- A function stores reusable logic inside the database and returns a value.
--   * LANGUAGE SQL      : the body is plain SQL (simple and fast)
--   * $$ ... $$         : "dollar quoting", so the body can contain single quotes
--   * Volatility hints  : IMMUTABLE (same input -> same output, no table reads)
--                         STABLE    (reads tables, but does not change data)
--                         VOLATILE  (default; may change data or give different results)

-- 1. Scalar function with a default parameter: price with GST
CREATE OR REPLACE FUNCTION fn_add_gst(p_price NUMERIC, p_rate NUMERIC DEFAULT 18)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
AS $$
    SELECT ROUND(p_price * (1 + p_rate / 100), 2);
$$;

SELECT fn_add_gst(1000);                                  -- 1180.00 (default 18%)
SELECT fn_add_gst(1000, 5);                               -- 1050.00
SELECT fn_add_gst(p_rate => 12, p_price => 500);          -- named arguments

SELECT product_name, price, fn_add_gst(price) AS price_with_gst
FROM products
ORDER BY price DESC
LIMIT 5;


-- 2. Loyalty tier of a customer
CREATE OR REPLACE FUNCTION fn_loyalty_tier(p_points INT)
RETURNS TEXT
LANGUAGE SQL
IMMUTABLE
AS $$
    SELECT CASE
        WHEN p_points >= 400 THEN 'Gold'
        WHEN p_points >= 200 THEN 'Silver'
        WHEN p_points >= 100 THEN 'Bronze'
        ELSE 'Basic'
    END;
$$;

SELECT first_name, loyalty_points, fn_loyalty_tier(loyalty_points) AS tier
FROM customers
ORDER BY loyalty_points DESC;


-- 3. Function that reads a table: total spent by a customer
CREATE OR REPLACE FUNCTION fn_customer_total_spent(p_customer_id INT)
RETURNS NUMERIC
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(SUM(oi.quantity * oi.unit_price), 0)
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.customer_id = p_customer_id
      AND o.status = 'completed';
$$;

SELECT customer_id, first_name, fn_customer_total_spent(customer_id) AS total_spent
FROM customers
ORDER BY total_spent DESC;


-- 4. Function that returns a table: best selling products
CREATE OR REPLACE FUNCTION fn_top_products(p_limit INT DEFAULT 5)
RETURNS TABLE (product_name VARCHAR, units_sold BIGINT, revenue NUMERIC)
LANGUAGE SQL
STABLE
AS $$
    SELECT
        p.product_name,
        SUM(oi.quantity),
        SUM(oi.quantity * oi.unit_price)
    FROM products p
    JOIN order_items oi ON oi.product_id = p.product_id
    JOIN orders o       ON o.order_id = oi.order_id
    WHERE o.status = 'completed'
    GROUP BY p.product_name
    ORDER BY SUM(oi.quantity * oi.unit_price) DESC
    LIMIT p_limit;
$$;

SELECT * FROM fn_top_products(3);
SELECT * FROM fn_top_products();                          -- uses the default (5)

-- A table function can be used like a table: filter, join, aggregate
SELECT * FROM fn_top_products(10) WHERE revenue > 5000;


-- ----------------------------------------------------------------------------
-- MANAGE FUNCTIONS
-- ----------------------------------------------------------------------------

-- List the functions created so far (in psql you can also use: \df fn_*)
SELECT
    p.proname                          AS function_name,
    pg_get_function_arguments(p.oid)   AS arguments,
    pg_get_function_result(p.oid)      AS returns
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname LIKE 'fn\_%'
ORDER BY p.proname;

-- Overloading: same name, different argument types, is allowed.
-- Dropping needs the argument types because of overloading (examples, not executed):
--   DROP FUNCTION IF EXISTS fn_add_gst(NUMERIC, NUMERIC);
--   DROP FUNCTION IF EXISTS fn_loyalty_tier(INT);
--
-- CREATE OR REPLACE FUNCTION can change the body, but not the return type.
-- To change the return type, DROP the function and create it again.
