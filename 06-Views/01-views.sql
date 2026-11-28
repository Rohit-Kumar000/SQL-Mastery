/*
===============================================================================
SQL MASTERY | 06 - VIEWS
Database: PostgreSQL

Purpose: VIEW | MATERIALIZED VIEW
A view is a saved SELECT query. It stores no data of its own; the query runs
every time the view is used.
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- CREATE VIEW
-- ----------------------------------------------------------------------------

-- Complete order details in one place (hides five joins)
CREATE OR REPLACE VIEW v_order_details AS
SELECT
    o.order_id,
    o.order_date,
    o.status,
    c.customer_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    c.city,
    p.product_name,
    cat.category_name,
    oi.quantity,
    oi.unit_price,
    oi.quantity * oi.unit_price AS line_total
FROM orders o
JOIN customers c    ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p     ON p.product_id = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id;

-- Use it like a normal table
SELECT * FROM v_order_details ORDER BY order_id, product_name;

SELECT customer_name, SUM(line_total) AS total_spent
FROM v_order_details
WHERE status = 'completed'
GROUP BY customer_name
ORDER BY total_spent DESC;


-- Customer spending summary (customers without completed orders show 0)
CREATE OR REPLACE VIEW v_customer_spending AS
SELECT
    c.customer_id,
    c.first_name,
    c.last_name,
    c.city,
    COUNT(DISTINCT o.order_id)                  AS completed_orders,
    COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS total_spent
FROM customers c
LEFT JOIN orders o       ON o.customer_id = c.customer_id AND o.status = 'completed'
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY c.customer_id, c.first_name, c.last_name, c.city;

SELECT * FROM v_customer_spending ORDER BY total_spent DESC;


-- Employee directory: shows who works where, but hides salary, email and phone
CREATE OR REPLACE VIEW v_employee_directory AS
SELECT
    e.employee_id,
    e.first_name || ' ' || e.last_name AS employee_name,
    e.job_title,
    d.department_name,
    m.first_name || ' ' || m.last_name AS manager_name
FROM employees e
LEFT JOIN departments d ON d.department_id = e.department_id
LEFT JOIN employees m   ON m.employee_id = e.manager_id;

SELECT * FROM v_employee_directory ORDER BY employee_id;


-- Low stock alert
CREATE OR REPLACE VIEW v_low_stock_products AS
SELECT
    product_id,
    product_name,
    stock_quantity,
    CASE
        WHEN stock_quantity = 0 THEN 'Out of stock'
        ELSE 'Low stock'
    END AS stock_status
FROM products
WHERE stock_quantity < 20;

SELECT * FROM v_low_stock_products ORDER BY stock_quantity;


-- ----------------------------------------------------------------------------
-- UPDATABLE VIEW AND WITH CHECK OPTION
-- ----------------------------------------------------------------------------
-- A simple view (one table, no GROUP BY / DISTINCT / aggregates) can be
-- updated directly. WITH CHECK OPTION stops changes that would make a row
-- disappear from the view.

CREATE OR REPLACE VIEW v_active_products AS
SELECT product_id, category_id, product_name, price, stock_quantity, is_active
FROM products
WHERE is_active = TRUE
WITH CHECK OPTION;

BEGIN;

UPDATE v_active_products SET price = price + 100 WHERE product_id = 1;

SELECT product_id, product_name, price FROM products WHERE product_id = 1;    -- 899.00 inside the transaction

ROLLBACK;                                                                     -- back to 799.00

-- This fails because the updated row would no longer match is_active = TRUE:
-- UPDATE v_active_products SET is_active = FALSE WHERE product_id = 1;


-- ----------------------------------------------------------------------------
-- MANAGE VIEWS
-- ----------------------------------------------------------------------------

-- List all views in the public schema
SELECT table_name AS view_name
FROM information_schema.views
WHERE table_schema = 'public'
ORDER BY table_name;

-- See the query behind a view
SELECT pg_get_viewdef('v_low_stock_products'::regclass, TRUE);

-- Rename a view (and rename it back)
ALTER VIEW v_low_stock_products RENAME TO v_low_stock;
ALTER VIEW v_low_stock RENAME TO v_low_stock_products;

-- CREATE OR REPLACE can add columns at the END of a view,
-- but cannot rename, reorder or remove existing columns (use DROP VIEW for that).

-- Drop a view (examples, not executed)
-- DROP VIEW IF EXISTS v_low_stock_products;
-- DROP VIEW IF EXISTS v_active_products;
