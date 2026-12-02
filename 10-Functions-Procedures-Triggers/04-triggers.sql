-- ----------------------------------------------------------------------------
-- TRIGGERS
-- ----------------------------------------------------------------------------
-- A trigger runs a function automatically when INSERT / UPDATE / DELETE happens.
-- Creating a trigger always takes two steps:
--   1. CREATE FUNCTION ... RETURNS TRIGGER   (the logic)
--   2. CREATE TRIGGER ... EXECUTE FUNCTION   (when to run it)
--
--   BEFORE  : runs before the change; can modify NEW or cancel the change
--   AFTER   : runs after the change; good for audit logs
--   INSTEAD OF : replaces the action on a view
--   FOR EACH ROW       : once per affected row (has OLD and NEW)
--   FOR EACH STATEMENT : once per statement
--
--   Special variables: NEW (new row), OLD (old row), TG_OP (INSERT/UPDATE/DELETE),
--                      TG_TABLE_NAME, TG_WHEN, TG_LEVEL
--   Triggers on the same event run in alphabetical order of their names.

-- ----------------------------------------------------------------------------
-- PRACTICE TABLES (copies, so the real products table is never touched)
-- ----------------------------------------------------------------------------
DROP VIEW  IF EXISTS practice_v_products;
DROP TABLE IF EXISTS practice_price_audit;
DROP TABLE IF EXISTS practice_deleted_products;
DROP TABLE IF EXISTS practice_products CASCADE;

CREATE TABLE practice_products AS
SELECT product_id, product_name, price, stock_quantity
FROM products
WHERE product_id <= 6;

ALTER TABLE practice_products ADD PRIMARY KEY (product_id);
ALTER TABLE practice_products ADD COLUMN updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP;

CREATE TABLE practice_price_audit (
    audit_id   SERIAL PRIMARY KEY,
    product_id INT NOT NULL,
    old_price  NUMERIC(10, 2),
    new_price  NUMERIC(10, 2),
    changed_by TEXT NOT NULL DEFAULT CURRENT_USER,
    changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE practice_deleted_products (
    product_id   INT,
    product_name VARCHAR(100),
    price        NUMERIC(10, 2),
    deleted_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

SELECT * FROM practice_products ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- 1. AFTER UPDATE trigger: audit log of price changes
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_fn_log_price_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO practice_price_audit (product_id, old_price, new_price)
    VALUES (OLD.product_id, OLD.price, NEW.price);

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_products_price_audit ON practice_products;

CREATE TRIGGER trg_products_price_audit
AFTER UPDATE OF price ON practice_products
FOR EACH ROW
WHEN (OLD.price IS DISTINCT FROM NEW.price)               -- fire only when the price really changed
EXECUTE FUNCTION trg_fn_log_price_change();

-- Test it
UPDATE practice_products SET price = ROUND(price * 1.10, 2) WHERE product_id IN (1, 2);
UPDATE practice_products SET stock_quantity = stock_quantity + 5 WHERE product_id = 3;    -- no audit row

SELECT * FROM practice_price_audit ORDER BY audit_id;     -- two rows (products 1 and 2)


-- ----------------------------------------------------------------------------
-- 2. BEFORE UPDATE trigger: validate data and set updated_at
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_fn_before_product_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.price <= 0 THEN
        RAISE EXCEPTION 'Price must be greater than zero (got %)', NEW.price;
    END IF;

    IF NEW.stock_quantity < 0 THEN
        RAISE EXCEPTION 'Stock cannot be negative (got %)', NEW.stock_quantity;
    END IF;

    NEW.updated_at := CURRENT_TIMESTAMP;                  -- change the row before it is saved

    RETURN NEW;                                           -- returning NULL would cancel the update
END;
$$;

DROP TRIGGER IF EXISTS trg_products_before_update ON practice_products;

CREATE TRIGGER trg_products_before_update
BEFORE UPDATE ON practice_products
FOR EACH ROW
EXECUTE FUNCTION trg_fn_before_product_update();

-- Valid update: updated_at changes automatically
UPDATE practice_products SET stock_quantity = stock_quantity + 10 WHERE product_id = 4;
SELECT product_id, stock_quantity, updated_at FROM practice_products WHERE product_id = 4;

-- Invalid update: the trigger blocks it
DO $$
BEGIN
    UPDATE practice_products SET price = -50 WHERE product_id = 1;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Blocked: %', SQLERRM;
END;
$$;


-- ----------------------------------------------------------------------------
-- 3. BEFORE INSERT trigger: clean the data automatically
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_fn_clean_product_name()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.product_name := INITCAP(TRIM(NEW.product_name));
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_products_clean_name ON practice_products;

CREATE TRIGGER trg_products_clean_name
BEFORE INSERT ON practice_products
FOR EACH ROW
EXECUTE FUNCTION trg_fn_clean_product_name();

INSERT INTO practice_products (product_id, product_name, price, stock_quantity)
VALUES (100, '   smart watch  ', 2999.00, 15);

SELECT product_id, product_name FROM practice_products WHERE product_id = 100;   -- 'Smart Watch'


-- ----------------------------------------------------------------------------
-- 4. AFTER DELETE trigger: archive deleted rows (uses OLD)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_fn_archive_deleted_product()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO practice_deleted_products (product_id, product_name, price)
    VALUES (OLD.product_id, OLD.product_name, OLD.price);

    RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS trg_products_archive_delete ON practice_products;

CREATE TRIGGER trg_products_archive_delete
AFTER DELETE ON practice_products
FOR EACH ROW
EXECUTE FUNCTION trg_fn_archive_deleted_product();

DELETE FROM practice_products WHERE product_id = 100;

SELECT * FROM practice_deleted_products;


-- ----------------------------------------------------------------------------
-- 5. STATEMENT-LEVEL trigger: runs once per statement, not per row
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_fn_statement_notice()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE NOTICE '% statement ran on table % (% trigger)', TG_OP, TG_TABLE_NAME, TG_LEVEL;
    RETURN NULL;                                          -- the return value is ignored for statement triggers
END;
$$;

DROP TRIGGER IF EXISTS trg_products_statement ON practice_products;

CREATE TRIGGER trg_products_statement
AFTER INSERT OR UPDATE OR DELETE ON practice_products
FOR EACH STATEMENT
EXECUTE FUNCTION trg_fn_statement_notice();

UPDATE practice_products SET stock_quantity = stock_quantity + 1;      -- ONE notice, although 6 rows change


-- ----------------------------------------------------------------------------
-- 6. INSTEAD OF trigger: make a view updatable
-- ----------------------------------------------------------------------------
CREATE VIEW practice_v_products AS
SELECT product_id, product_name, price
FROM practice_products;

CREATE OR REPLACE FUNCTION trg_fn_view_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE practice_products
    SET price = NEW.price                                 -- only the price may be changed through the view
    WHERE product_id = OLD.product_id;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_view_instead_update
INSTEAD OF UPDATE ON practice_v_products
FOR EACH ROW
EXECUTE FUNCTION trg_fn_view_update();

UPDATE practice_v_products SET price = 899.00, product_name = 'Ignored Name' WHERE product_id = 1;

SELECT product_id, product_name, price FROM practice_products WHERE product_id = 1;   -- price changed, name did not


-- ----------------------------------------------------------------------------
-- MANAGE TRIGGERS
-- ----------------------------------------------------------------------------

-- List the triggers on a table
SELECT tgname AS trigger_name, tgenabled AS enabled
FROM pg_trigger
WHERE tgrelid = 'practice_products'::regclass
  AND NOT tgisinternal
ORDER BY tgname;

-- Disable and enable one trigger (or ALL)
ALTER TABLE practice_products DISABLE TRIGGER trg_products_price_audit;
UPDATE practice_products SET price = price + 1 WHERE product_id = 2;       -- no audit row is written
ALTER TABLE practice_products ENABLE TRIGGER trg_products_price_audit;

-- ALTER TABLE practice_products DISABLE TRIGGER ALL;      -- useful during bulk loads
-- DROP TRIGGER trg_products_statement ON practice_products;

-- When to avoid triggers:
--   * Heavy logic that slows every write
--   * Hidden business rules that surprise other developers
--   * Anything a constraint, default value or generated column can do


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP VIEW  IF EXISTS practice_v_products;
DROP TABLE IF EXISTS practice_products CASCADE;           -- also removes its triggers
DROP TABLE IF EXISTS practice_price_audit;
DROP TABLE IF EXISTS practice_deleted_products;

DROP FUNCTION IF EXISTS trg_fn_log_price_change();
DROP FUNCTION IF EXISTS trg_fn_before_product_update();
DROP FUNCTION IF EXISTS trg_fn_clean_product_name();
DROP FUNCTION IF EXISTS trg_fn_archive_deleted_product();
DROP FUNCTION IF EXISTS trg_fn_statement_notice();
DROP FUNCTION IF EXISTS trg_fn_view_update();

-- FUNCTIONS, PROCEDURES AND TRIGGERS END
