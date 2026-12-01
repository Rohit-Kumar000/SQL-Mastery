-- ----------------------------------------------------------------------------
-- RETURNING: get the affected rows back from INSERT / UPDATE / DELETE
-- ----------------------------------------------------------------------------
-- No second SELECT is needed. Very useful to get generated IDs and default values.
-- Every example runs inside BEGIN ... ROLLBACK, so the sample data stays unchanged.


-- ----------------------------------------------------------------------------
-- 1. INSERT ... RETURNING: read the generated ID and default values
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO customers (first_name, last_name, email, city, state)
VALUES ('Nikhil', 'Joshi', 'nikhil.joshi@example.in', 'Pune', 'Maharashtra')
RETURNING customer_id, first_name, email, signup_date, loyalty_points;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 2. MULTIPLE ROWS
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO categories (category_name, description) VALUES
    ('Stationery', 'Notebooks, pens and office supplies'),
    ('Toys & Games', 'Board games, puzzles and toys for all ages')
RETURNING category_id, category_name;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 3. UPDATE ... RETURNING: see exactly which rows changed
-- ----------------------------------------------------------------------------
-- Increase all Books prices by 10%
BEGIN;

UPDATE products
SET price = ROUND(price * 1.10, 2)
WHERE category_id = 3
RETURNING product_id, product_name, price AS new_price;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 4. DELETE ... RETURNING: keep a record of what was deleted
-- ----------------------------------------------------------------------------
BEGIN;

DELETE FROM payments
WHERE status = 'failed'
RETURNING payment_id, order_id, amount, payment_method;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 5. INSERT ... SELECT ... RETURNING
-- ----------------------------------------------------------------------------
-- Copy the items of order 1 into a new order and see the new rows
BEGIN;

INSERT INTO orders (customer_id, employee_id, order_date, status, shipping_city)
VALUES (1, 5, CURRENT_DATE, 'pending', 'Delhi')
RETURNING order_id;

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT currval('orders_order_id_seq'), product_id, quantity, unit_price
FROM order_items
WHERE order_id = 1
RETURNING order_item_id, order_id, product_id, quantity;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 6. CTE WITH RETURNING: use the new ID in the next statement
-- ----------------------------------------------------------------------------
BEGIN;

WITH new_order AS (
    INSERT INTO orders (customer_id, employee_id, order_date, status, shipping_city)
    VALUES (3, 4, CURRENT_DATE, 'processing', 'Ahmedabad')
    RETURNING order_id
)
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT order_id, 12, 1, 899.00
FROM new_order
RETURNING order_item_id, order_id, product_id, quantity, unit_price;

ROLLBACK;


-- ----------------------------------------------------------------------------
-- 7. UPSERT + RETURNING
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO categories (category_name, description)
VALUES ('Books', 'Books for learning, career and personal growth')
ON CONFLICT (category_name)
DO UPDATE SET description = EXCLUDED.description
RETURNING category_id, category_name, description;

ROLLBACK;

-- UPSERT END
