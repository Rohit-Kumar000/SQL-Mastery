/*
===============================================================================
SQL MASTERY | 07 - NORMALIZATION
Database: PostgreSQL

Purpose: 1NF | 2NF | 3NF
Normalization removes duplicate data and prevents update, insert and delete
problems (anomalies) by splitting data into related tables.
All practice tables start with "norm_" and are dropped at the end.
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- CLEAN START
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS norm_3nf_order_items, norm_3nf_orders, norm_3nf_products,
                     norm_3nf_categories, norm_3nf_customers, norm_3nf_cities,
                     norm_2nf_order_items, norm_2nf_products, norm_2nf_orders,
                     norm_1nf_orders, norm_unnormalized_orders CASCADE;


-- ----------------------------------------------------------------------------
-- 0. UNNORMALIZED DATA (like a spreadsheet)
-- ----------------------------------------------------------------------------
-- Problems:
--   * "products" and "quantities" hold several values in one cell
--   * You cannot search, count or join them properly
CREATE TABLE norm_unnormalized_orders (
    order_id       INT,
    order_date     DATE,
    customer_name  VARCHAR(100),
    customer_city  VARCHAR(60),
    customer_state VARCHAR(60),
    products       VARCHAR(200),
    quantities     VARCHAR(50)
);

INSERT INTO norm_unnormalized_orders VALUES
    (1,  '2025-05-02', 'Aditi Sharma', 'Delhi', 'Delhi',         'Wireless Mouse, Learning SQL',             '1, 1'),
    (2,  '2025-05-04', 'Rahul Verma',  'Noida', 'Uttar Pradesh', 'Mechanical Keyboard, Cotton T-shirt',      '1, 2'),
    (16, '2025-06-02', 'Aditi Sharma', 'Delhi', 'Delhi',         'Bluetooth Headphones, Mechanical Keyboard','1, 1');

SELECT * FROM norm_unnormalized_orders;


-- ----------------------------------------------------------------------------
-- 1NF (First Normal Form)
-- ----------------------------------------------------------------------------
-- Rules:
--   * Every cell holds ONE atomic value (no lists)
--   * No repeating groups
--   * Every row is unique (there is a primary key)
-- Fix: one row per product of an order. Key = (order_id, product_name).
CREATE TABLE norm_1nf_orders (
    order_id       INT NOT NULL,
    order_date     DATE NOT NULL,
    customer_name  VARCHAR(100) NOT NULL,
    customer_city  VARCHAR(60),
    customer_state VARCHAR(60),
    product_name   VARCHAR(100) NOT NULL,
    category_name  VARCHAR(60) NOT NULL,
    unit_price     NUMERIC(10, 2) NOT NULL,
    quantity       INT NOT NULL,
    PRIMARY KEY (order_id, product_name)
);

INSERT INTO norm_1nf_orders VALUES
    (1,  '2025-05-02', 'Aditi Sharma', 'Delhi', 'Delhi',         'Wireless Mouse',       'Electronics', 799.00,  1),
    (1,  '2025-05-02', 'Aditi Sharma', 'Delhi', 'Delhi',         'Learning SQL',         'Books',       599.00,  1),
    (2,  '2025-05-04', 'Rahul Verma',  'Noida', 'Uttar Pradesh', 'Mechanical Keyboard',  'Electronics', 2499.00, 1),
    (2,  '2025-05-04', 'Rahul Verma',  'Noida', 'Uttar Pradesh', 'Cotton T-shirt',       'Clothing',    599.00,  2),
    (16, '2025-06-02', 'Aditi Sharma', 'Delhi', 'Delhi',         'Bluetooth Headphones', 'Electronics', 3299.00, 1),
    (16, '2025-06-02', 'Aditi Sharma', 'Delhi', 'Delhi',         'Mechanical Keyboard',  'Electronics', 2499.00, 1);

SELECT * FROM norm_1nf_orders ORDER BY order_id, product_name;

-- Problems that remain:
--   * Update anomaly : the keyboard price is stored twice; changing one row leaves the other wrong
--   * Insert anomaly : a new product cannot be saved until somebody orders it
--   * Delete anomaly : deleting order 1 also erases the Learning SQL product details
--   * Customer details repeat on every item row
-- Reason: some columns depend on only PART of the key (see 2NF).


-- ----------------------------------------------------------------------------
-- 2NF (Second Normal Form)
-- ----------------------------------------------------------------------------
-- Rules:
--   * Must already be in 1NF
--   * No partial dependency: every non-key column depends on the WHOLE key
-- Here:
--   order_date, customer_*      depend only on order_id
--   category_name, unit_price   depend only on product_name
--   quantity                    depends on both (order_id, product_name)
-- Fix: split into three tables.
CREATE TABLE norm_2nf_orders (
    order_id       INT PRIMARY KEY,
    order_date     DATE NOT NULL,
    customer_name  VARCHAR(100) NOT NULL,
    customer_city  VARCHAR(60),
    customer_state VARCHAR(60)
);

CREATE TABLE norm_2nf_products (
    product_name  VARCHAR(100) PRIMARY KEY,
    category_name VARCHAR(60) NOT NULL,
    unit_price    NUMERIC(10, 2) NOT NULL
);

CREATE TABLE norm_2nf_order_items (
    order_id     INT NOT NULL REFERENCES norm_2nf_orders(order_id),
    product_name VARCHAR(100) NOT NULL REFERENCES norm_2nf_products(product_name),
    quantity     INT NOT NULL,
    PRIMARY KEY (order_id, product_name)
);

INSERT INTO norm_2nf_orders
SELECT DISTINCT order_id, order_date, customer_name, customer_city, customer_state
FROM norm_1nf_orders;

INSERT INTO norm_2nf_products
SELECT DISTINCT product_name, category_name, unit_price
FROM norm_1nf_orders;

INSERT INTO norm_2nf_order_items
SELECT order_id, product_name, quantity
FROM norm_1nf_orders;

SELECT * FROM norm_2nf_orders ORDER BY order_id;
SELECT * FROM norm_2nf_products ORDER BY product_name;
SELECT * FROM norm_2nf_order_items ORDER BY order_id, product_name;

-- Problems that remain (transitive dependencies):
--   * customer_name -> customer_city -> customer_state  (state is repeated for every Delhi order)
--   * product_name  -> category_name                    (category details repeat per product)


-- ----------------------------------------------------------------------------
-- 3NF (Third Normal Form)
-- ----------------------------------------------------------------------------
-- Rules:
--   * Must already be in 2NF
--   * No transitive dependency: non-key columns must not depend on other non-key columns
-- Fix: city -> state, customer details and category details get their own tables.
CREATE TABLE norm_3nf_cities (
    city_id    SERIAL PRIMARY KEY,
    city_name  VARCHAR(60) NOT NULL UNIQUE,
    state_name VARCHAR(60) NOT NULL
);

CREATE TABLE norm_3nf_customers (
    customer_id   SERIAL PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    city_id       INT NOT NULL REFERENCES norm_3nf_cities(city_id)
);

CREATE TABLE norm_3nf_categories (
    category_id   SERIAL PRIMARY KEY,
    category_name VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE norm_3nf_products (
    product_id   SERIAL PRIMARY KEY,
    product_name VARCHAR(100) NOT NULL UNIQUE,
    category_id  INT NOT NULL REFERENCES norm_3nf_categories(category_id),
    unit_price   NUMERIC(10, 2) NOT NULL
);

CREATE TABLE norm_3nf_orders (
    order_id    INT PRIMARY KEY,
    order_date  DATE NOT NULL,
    customer_id INT NOT NULL REFERENCES norm_3nf_customers(customer_id)
);

CREATE TABLE norm_3nf_order_items (
    order_id   INT NOT NULL REFERENCES norm_3nf_orders(order_id),
    product_id INT NOT NULL REFERENCES norm_3nf_products(product_id),
    quantity   INT NOT NULL,
    PRIMARY KEY (order_id, product_id)
);

-- Move the data across (parents first, children later)
INSERT INTO norm_3nf_cities (city_name, state_name)
SELECT DISTINCT customer_city, customer_state
FROM norm_2nf_orders;

INSERT INTO norm_3nf_customers (customer_name, city_id)
SELECT DISTINCT o.customer_name, ci.city_id
FROM norm_2nf_orders o
JOIN norm_3nf_cities ci ON ci.city_name = o.customer_city;

INSERT INTO norm_3nf_categories (category_name)
SELECT DISTINCT category_name
FROM norm_2nf_products;

INSERT INTO norm_3nf_products (product_name, category_id, unit_price)
SELECT p.product_name, c.category_id, p.unit_price
FROM norm_2nf_products p
JOIN norm_3nf_categories c ON c.category_name = p.category_name;

INSERT INTO norm_3nf_orders (order_id, order_date, customer_id)
SELECT o.order_id, o.order_date, c.customer_id
FROM norm_2nf_orders o
JOIN norm_3nf_customers c ON c.customer_name = o.customer_name;

INSERT INTO norm_3nf_order_items (order_id, product_id, quantity)
SELECT oi.order_id, p.product_id, oi.quantity
FROM norm_2nf_order_items oi
JOIN norm_3nf_products p ON p.product_name = oi.product_name;

-- Joins rebuild the original flat view of the data
SELECT
    o.order_id,
    o.order_date,
    cu.customer_name,
    ci.city_name,
    ci.state_name,
    p.product_name,
    cat.category_name,
    p.unit_price,
    oi.quantity
FROM norm_3nf_orders o
JOIN norm_3nf_customers cu   ON cu.customer_id = o.customer_id
JOIN norm_3nf_cities ci      ON ci.city_id = cu.city_id
JOIN norm_3nf_order_items oi ON oi.order_id = o.order_id
JOIN norm_3nf_products p     ON p.product_id = oi.product_id
JOIN norm_3nf_categories cat ON cat.category_id = p.category_id
ORDER BY o.order_id, p.product_name;

-- Update anomaly solved: ONE update fixes the keyboard price everywhere
BEGIN;
UPDATE norm_3nf_products SET unit_price = 2599.00 WHERE product_name = 'Mechanical Keyboard';
SELECT product_name, unit_price FROM norm_3nf_products WHERE product_name = 'Mechanical Keyboard';
ROLLBACK;

-- Insert anomaly solved: a product can exist before anybody orders it
BEGIN;
INSERT INTO norm_3nf_products (product_name, category_id, unit_price)
SELECT 'Gaming Mouse', category_id, 1999.00
FROM norm_3nf_categories
WHERE category_name = 'Electronics';
SELECT product_name, unit_price FROM norm_3nf_products ORDER BY product_id;
ROLLBACK;


-- ----------------------------------------------------------------------------
-- NORMALIZATION IN THE sql_mastery DATABASE
-- ----------------------------------------------------------------------------
-- The real tables are already designed in 3NF:
--   departments -> employees      : department name is stored once
--   categories  -> products       : category name is stored once
--   orders / order_items          : an order and its items are separate tables
--                                   (order_items is the junction table)
--   payments                      : separate table, one order can have many payments
--
-- Deliberate choices:
--   * order_items.unit_price repeats products.price on purpose. It records the
--     price at the time of sale, so later price changes do not alter old orders.
--   * customers.city and customers.state sit in the same table (not 3NF for a
--     strict design). It is a small, common trade-off for simplicity.
--
-- Beyond 3NF:
--   * BCNF   : every determinant must be a candidate key (a stricter 3NF)
--   * Denormalization: adding controlled duplicate data to make reports faster


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS norm_3nf_order_items, norm_3nf_orders, norm_3nf_products,
                     norm_3nf_categories, norm_3nf_customers, norm_3nf_cities,
                     norm_2nf_order_items, norm_2nf_products, norm_2nf_orders,
                     norm_1nf_orders, norm_unnormalized_orders CASCADE;

-- NORMALIZATION END
