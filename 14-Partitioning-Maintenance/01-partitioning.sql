/*
===============================================================================
SQL MASTERY | 14 - PARTITIONING AND MAINTENANCE
Database: PostgreSQL

Purpose: PARTITION BY RANGE / LIST / HASH | VACUUM | ANALYZE | CLUSTER
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- PARTITIONING
-- ----------------------------------------------------------------------------
-- Partitioning splits ONE big table into smaller physical tables (partitions),
-- while queries still use the single parent table.
--
-- Benefits:
--   * Partition pruning: queries read only the partitions they need
--   * Old data can be removed instantly (DROP / DETACH a partition)
--   * Maintenance (VACUUM, indexes) works on smaller pieces
--
--   Method | Splits rows by                  | Example
--   -------+---------------------------------+---------------------------
--   RANGE  | a range of values               | orders by month
--   LIST   | a list of exact values          | customers by region
--   HASH   | a hash of the value (even split)| payments by payment_id
--
-- Rules: the partition key must be part of the PRIMARY KEY / UNIQUE constraints,
-- and a unique constraint is only enforced inside each partition.

-- Clean start (dropping a parent table also drops its partitions)
DROP TABLE IF EXISTS practice_orders_part CASCADE;
DROP TABLE IF EXISTS practice_customers_part CASCADE;
DROP TABLE IF EXISTS practice_payments_part CASCADE;


-- ----------------------------------------------------------------------------
-- 1. RANGE PARTITIONING: orders by month
-- ----------------------------------------------------------------------------
CREATE TABLE practice_orders_part (
    order_id    INT NOT NULL,
    customer_id INT NOT NULL,
    order_date  DATE NOT NULL,
    status      VARCHAR(20) NOT NULL,
    order_total NUMERIC(12, 2) NOT NULL,
    PRIMARY KEY (order_id, order_date)                      -- must include the partition key
) PARTITION BY RANGE (order_date);

-- FROM is inclusive, TO is exclusive
CREATE TABLE practice_orders_2025_05 PARTITION OF practice_orders_part
    FOR VALUES FROM ('2025-05-01') TO ('2025-06-01');

CREATE TABLE practice_orders_2025_06 PARTITION OF practice_orders_part
    FOR VALUES FROM ('2025-06-01') TO ('2025-07-01');

-- Catch-all partition for dates that match no other partition
CREATE TABLE practice_orders_default PARTITION OF practice_orders_part DEFAULT;

-- Load the real orders (rows are routed to the right partition automatically)
INSERT INTO practice_orders_part (order_id, customer_id, order_date, status, order_total)
SELECT o.order_id, o.customer_id, o.order_date, o.status, SUM(oi.quantity * oi.unit_price)
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.customer_id, o.order_date, o.status;

-- How many rows are in each partition? (tableoid tells which partition a row is stored in)
SELECT
    tableoid::regclass AS partition_name,
    COUNT(*)           AS total_orders,
    MIN(order_date)    AS first_date,
    MAX(order_date)    AS last_date
FROM practice_orders_part
GROUP BY tableoid
ORDER BY partition_name;

-- Query the parent like a normal table
SELECT status, COUNT(*) AS total_orders, SUM(order_total) AS total_value
FROM practice_orders_part
GROUP BY status
ORDER BY status;


-- ----------------------------------------------------------------------------
-- PARTITION PRUNING: only the needed partition is read
-- ----------------------------------------------------------------------------
EXPLAIN
SELECT *
FROM practice_orders_part
WHERE order_date >= DATE '2025-06-01'
  AND order_date <  DATE '2025-07-01';
-- The plan scans only practice_orders_2025_06

EXPLAIN
SELECT * FROM practice_orders_part WHERE order_date = DATE '2025-05-10';
-- The plan scans only practice_orders_2025_05


-- ----------------------------------------------------------------------------
-- ADDING A NEW PARTITION
-- ----------------------------------------------------------------------------
CREATE TABLE practice_orders_2025_07 PARTITION OF practice_orders_part
    FOR VALUES FROM ('2025-07-01') TO ('2025-08-01');

INSERT INTO practice_orders_part (order_id, customer_id, order_date, status, order_total)
VALUES (101, 1, '2025-07-15', 'pending', 1500.00),          -- goes to the July partition
       (102, 2, '2025-09-20', 'pending',  800.00);          -- no partition for September: goes to default

SELECT tableoid::regclass AS partition_name, order_id, order_date
FROM practice_orders_part
WHERE order_id IN (101, 102)
ORDER BY order_id;

-- Without a DEFAULT partition, the second insert would fail with
-- "no partition of relation found for row".


-- ----------------------------------------------------------------------------
-- DETACH AND ATTACH: move old data out without deleting row by row
-- ----------------------------------------------------------------------------
ALTER TABLE practice_orders_part DETACH PARTITION practice_orders_2025_05;

SELECT COUNT(*) AS rows_in_parent FROM practice_orders_part;          -- May orders are gone from the parent
SELECT COUNT(*) AS rows_in_detached FROM practice_orders_2025_05;     -- but still exist as a normal table

ALTER TABLE practice_orders_part ATTACH PARTITION practice_orders_2025_05
    FOR VALUES FROM ('2025-05-01') TO ('2025-06-01');

SELECT COUNT(*) AS rows_in_parent_again FROM practice_orders_part;

-- To remove old data permanently, detach it and then DROP the table (examples, not executed):
--   ALTER TABLE practice_orders_part DETACH PARTITION practice_orders_2025_05;
--   DROP TABLE practice_orders_2025_05;


-- ----------------------------------------------------------------------------
-- INDEXES ON A PARTITIONED TABLE
-- ----------------------------------------------------------------------------
-- An index created on the parent is created on every partition automatically
CREATE INDEX idx_orders_part_customer ON practice_orders_part (customer_id);

SELECT tablename, indexname
FROM pg_indexes
WHERE tablename LIKE 'practice_orders%'
ORDER BY tablename, indexname;


-- ----------------------------------------------------------------------------
-- LIST THE PARTITIONS AND THEIR BOUNDS
-- ----------------------------------------------------------------------------
SELECT
    c.oid::regclass                     AS partition_name,
    pg_get_expr(c.relpartbound, c.oid)  AS bounds
FROM pg_inherits i
JOIN pg_class c ON c.oid = i.inhrelid
WHERE i.inhparent = 'practice_orders_part'::regclass
ORDER BY partition_name;


-- ----------------------------------------------------------------------------
-- 2. LIST PARTITIONING: customers by region
-- ----------------------------------------------------------------------------
CREATE TABLE practice_customers_part (
    customer_id INT NOT NULL,
    first_name  VARCHAR(50) NOT NULL,
    state       VARCHAR(50),
    region      TEXT NOT NULL,
    PRIMARY KEY (customer_id, region)
) PARTITION BY LIST (region);

CREATE TABLE practice_customers_north PARTITION OF practice_customers_part FOR VALUES IN ('North');
CREATE TABLE practice_customers_south PARTITION OF practice_customers_part FOR VALUES IN ('South');
CREATE TABLE practice_customers_west  PARTITION OF practice_customers_part FOR VALUES IN ('West');
CREATE TABLE practice_customers_east  PARTITION OF practice_customers_part FOR VALUES IN ('East');

INSERT INTO practice_customers_part (customer_id, first_name, state, region)
SELECT
    customer_id,
    first_name,
    state,
    CASE
        WHEN state IN ('Delhi', 'Haryana', 'Punjab', 'Chandigarh', 'Uttar Pradesh', 'Rajasthan') THEN 'North'
        WHEN state IN ('Tamil Nadu', 'Kerala', 'Telangana')                                      THEN 'South'
        WHEN state IN ('Maharashtra', 'Gujarat')                                                  THEN 'West'
        ELSE 'East'
    END
FROM customers;

SELECT tableoid::regclass AS partition_name, COUNT(*) AS customers
FROM practice_customers_part
GROUP BY tableoid
ORDER BY partition_name;

-- Pruning: only the south partition is scanned
EXPLAIN SELECT * FROM practice_customers_part WHERE region = 'South';


-- ----------------------------------------------------------------------------
-- 3. HASH PARTITIONING: payments spread evenly over 3 partitions
-- ----------------------------------------------------------------------------
CREATE TABLE practice_payments_part (
    payment_id     INT PRIMARY KEY,
    order_id       INT NOT NULL,
    amount         NUMERIC(12, 2) NOT NULL,
    payment_method VARCHAR(20) NOT NULL
) PARTITION BY HASH (payment_id);

CREATE TABLE practice_payments_p0 PARTITION OF practice_payments_part FOR VALUES WITH (MODULUS 3, REMAINDER 0);
CREATE TABLE practice_payments_p1 PARTITION OF practice_payments_part FOR VALUES WITH (MODULUS 3, REMAINDER 1);
CREATE TABLE practice_payments_p2 PARTITION OF practice_payments_part FOR VALUES WITH (MODULUS 3, REMAINDER 2);

INSERT INTO practice_payments_part (payment_id, order_id, amount, payment_method)
SELECT payment_id, order_id, amount, payment_method
FROM payments;

SELECT tableoid::regclass AS partition_name, COUNT(*) AS payments
FROM practice_payments_part
GROUP BY tableoid
ORDER BY partition_name;

-- Other options (examples, not executed):
--   * Sub-partitioning: a partition can itself be partitioned
--   * ALTER TABLE ... DETACH PARTITION ... CONCURRENTLY   (PostgreSQL 14+, no long lock)
--   * Partitioning is useful for tables with millions of rows; our tiny tables are only for practice


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_orders_part CASCADE;
DROP TABLE IF EXISTS practice_customers_part CASCADE;
DROP TABLE IF EXISTS practice_payments_part CASCADE;
