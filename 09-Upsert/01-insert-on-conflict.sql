/*
===============================================================================
SQL MASTERY | 09 - UPSERT AND RETURNING
Database: PostgreSQL

Purpose: INSERT ... ON CONFLICT | RETURNING
UPSERT = UPDATE if the row exists, otherwise INSERT.
Every example is wrapped in BEGIN ... ROLLBACK, so the sample data stays unchanged.
Change ROLLBACK to COMMIT only if you want to keep a change.
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- 1. WHAT HAPPENS WITHOUT ON CONFLICT
-- ----------------------------------------------------------------------------
-- 'Books' already exists and category_name is UNIQUE, so this statement fails:
--   INSERT INTO categories (category_name) VALUES ('Books');
--   ERROR: duplicate key value violates unique constraint "categories_category_name_key"


-- ----------------------------------------------------------------------------
-- 2. ON CONFLICT DO NOTHING: silently skip duplicates
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO categories (category_name, description)
VALUES ('Books', 'Duplicate attempt')
ON CONFLICT (category_name) DO NOTHING;                -- INSERT 0 0 (nothing inserted)

SELECT * FROM categories WHERE category_name = 'Books'; -- description is unchanged

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 3. ON CONFLICT DO UPDATE: update the existing row
-- ----------------------------------------------------------------------------
-- EXCLUDED is the row that we tried to insert.
BEGIN;

INSERT INTO categories (category_name, description)
VALUES ('Books', 'Books for learning, career and personal growth')
ON CONFLICT (category_name)
DO UPDATE SET description = EXCLUDED.description;

SELECT * FROM categories WHERE category_name = 'Books'; -- description is updated

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 4. NEW ROW: the same statement inserts when there is no conflict
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO categories (category_name, description)
VALUES ('Stationery', 'Notebooks, pens and office supplies')
ON CONFLICT (category_name)
DO UPDATE SET description = EXCLUDED.description;

SELECT * FROM categories ORDER BY category_id;          -- 'Stationery' is added

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 5. USING THE OLD VALUE: add loyalty points to an existing customer
-- ----------------------------------------------------------------------------
-- Inside DO UPDATE, "customers.loyalty_points" is the old value
-- and "EXCLUDED.loyalty_points" is the new value from the INSERT.
BEGIN;

INSERT INTO customers (first_name, last_name, email, phone, city, state, loyalty_points)
VALUES ('Aditi', 'Sharma', 'aditi.sharma@example.in', '9810001001', 'Delhi', 'Delhi', 50)
ON CONFLICT (email)
DO UPDATE SET loyalty_points = customers.loyalty_points + EXCLUDED.loyalty_points;

SELECT customer_id, first_name, loyalty_points FROM customers WHERE email = 'aditi.sharma@example.in';

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 6. MULTIPLE ROWS IN ONE STATEMENT
-- ----------------------------------------------------------------------------
-- One existing category (updated) and one new category (inserted)
BEGIN;

INSERT INTO categories (category_name, description) VALUES
    ('Electronics', 'Gadgets, computer accessories and devices'),
    ('Toys & Games', 'Board games, puzzles and toys for all ages')
ON CONFLICT (category_name)
DO UPDATE SET description = EXCLUDED.description;

SELECT * FROM categories ORDER BY category_id;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 7. CONFLICT ON A NAMED CONSTRAINT (order_items has UNIQUE (order_id, product_id))
-- ----------------------------------------------------------------------------
-- Adding the same product to an order again increases its quantity.
BEGIN;

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
VALUES (1, 1, 2, 799.00)
ON CONFLICT ON CONSTRAINT uq_order_product
DO UPDATE SET quantity = order_items.quantity + EXCLUDED.quantity;

SELECT * FROM order_items WHERE order_id = 1 AND product_id = 1;   -- quantity 1 + 2 = 3

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 8. CONDITIONAL UPDATE (DO UPDATE ... WHERE)
-- ----------------------------------------------------------------------------
-- Update the points only when the new value is higher
BEGIN;

INSERT INTO customers (first_name, last_name, email, loyalty_points)
VALUES ('Aditi', 'Sharma', 'aditi.sharma@example.in', 100)
ON CONFLICT (email)
DO UPDATE SET loyalty_points = EXCLUDED.loyalty_points
WHERE customers.loyalty_points < EXCLUDED.loyalty_points;          -- Aditi has more than 100, so no change

SELECT customer_id, loyalty_points FROM customers WHERE email = 'aditi.sharma@example.in';

ROLLBACK;


-- ----------------------------------------------------------------------------
-- NOTES
-- ----------------------------------------------------------------------------
--   * ON CONFLICT needs a UNIQUE index or constraint on the conflict columns
--   * Rolled-back or skipped inserts still use up SERIAL values (gaps in IDs are normal)
--   * PostgreSQL 15+ also has MERGE, a more flexible alternative (example below)
--
--   MERGE INTO products p
--   USING (VALUES ('Wireless Mouse', 849.00)) AS s (product_name, price)
--   ON p.product_name = s.product_name
--   WHEN MATCHED THEN UPDATE SET price = s.price
--   WHEN NOT MATCHED THEN INSERT (category_id, product_name, price) VALUES (1, s.product_name, s.price);
