-- ----------------------------------------------------------------------------
-- STORED PROCEDURES (PostgreSQL 11+)
-- ----------------------------------------------------------------------------
-- Function vs procedure:
--
--   Feature              | Function                     | Procedure
--   ---------------------+------------------------------+--------------------------
--   Called with          | SELECT fn_name(...)          | CALL sp_name(...)
--   Returns a value      | Yes (required)               | No (only via INOUT)
--   COMMIT / ROLLBACK    | Not allowed inside           | Allowed inside
--   Use inside a query   | Yes                          | No

-- Practice table (bank accounts)
DROP TABLE IF EXISTS practice_accounts;

CREATE TABLE practice_accounts (
    account_id  SERIAL PRIMARY KEY,
    holder_name VARCHAR(60) NOT NULL,
    balance     NUMERIC(12, 2) NOT NULL CHECK (balance >= 0)
);

INSERT INTO practice_accounts (holder_name, balance) VALUES
    ('Aarav Sharma', 50000),
    ('Priya Verma',  30000),
    ('Rohan Mehta',  20000);


-- 1. A procedure with validation: transfer money between accounts
CREATE OR REPLACE PROCEDURE sp_transfer_money(
    p_from_account INT,
    p_to_account   INT,
    p_amount       NUMERIC
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_amount <= 0 THEN
        RAISE EXCEPTION 'Transfer amount must be greater than zero';
    END IF;

    UPDATE practice_accounts
    SET balance = balance - p_amount
    WHERE account_id = p_from_account;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sender account % not found', p_from_account;
    END IF;

    UPDATE practice_accounts
    SET balance = balance + p_amount
    WHERE account_id = p_to_account;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Receiver account % not found', p_to_account;
    END IF;

    RAISE NOTICE 'Transferred Rs. % from account % to account %', p_amount, p_from_account, p_to_account;
END;
$$;

CALL sp_transfer_money(1, 2, 5000);

SELECT * FROM practice_accounts ORDER BY account_id;      -- Aarav 45000, Priya 35000

-- A failed call rolls back everything the procedure did
-- (the CHECK constraint stops the balance from going below zero)
DO $$
BEGIN
    CALL sp_transfer_money(3, 1, 999999);
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Transfer failed: %', SQLERRM;
END;
$$;

SELECT * FROM practice_accounts ORDER BY account_id;      -- balances are unchanged


-- 2. INOUT parameter: a procedure that hands a value back
CREATE OR REPLACE PROCEDURE sp_get_balance(p_account_id INT, INOUT p_balance NUMERIC)
LANGUAGE plpgsql
AS $$
BEGIN
    SELECT balance INTO p_balance
    FROM practice_accounts
    WHERE account_id = p_account_id;
END;
$$;

CALL sp_get_balance(1, NULL);                             -- returns one row with the balance


-- 3. Procedures on the real tables (rolled back, so the seed data is unchanged)
CREATE OR REPLACE PROCEDURE sp_restock_product(p_product_id INT, p_quantity INT)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Quantity must be greater than zero';
    END IF;

    UPDATE products
    SET stock_quantity = stock_quantity + p_quantity
    WHERE product_id = p_product_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product % does not exist', p_product_id;
    END IF;
END;
$$;

BEGIN;

CALL sp_restock_product(3, 50);                           -- USB-C Hub was out of stock

SELECT product_id, product_name, stock_quantity FROM products WHERE product_id = 3;

ROLLBACK;


-- 4. Transaction control inside a procedure: COMMIT every few rows
-- (CALL must be run on its own, not inside BEGIN ... COMMIT)
DROP TABLE IF EXISTS practice_log;

CREATE TABLE practice_log (
    log_id     SERIAL PRIMARY KEY,
    message    TEXT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE PROCEDURE sp_bulk_insert_logs(p_total INT, p_batch_size INT DEFAULT 100)
LANGUAGE plpgsql
AS $$
BEGIN
    FOR i IN 1..p_total LOOP
        INSERT INTO practice_log (message) VALUES ('Log entry ' || i);

        IF i % p_batch_size = 0 THEN
            COMMIT;                                       -- saves the batch so far
        END IF;
    END LOOP;

    COMMIT;
END;
$$;

CALL sp_bulk_insert_logs(500, 100);

SELECT COUNT(*) AS total_logs FROM practice_log;          -- 500


-- ----------------------------------------------------------------------------
-- MANAGE PROCEDURES
-- ----------------------------------------------------------------------------

-- List procedures (prokind = 'p')
SELECT p.proname AS procedure_name, pg_get_function_arguments(p.oid) AS arguments
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prokind = 'p'
ORDER BY p.proname;

-- Cleanup
DROP PROCEDURE IF EXISTS sp_transfer_money(INT, INT, NUMERIC);
DROP PROCEDURE IF EXISTS sp_get_balance(INT, NUMERIC);
DROP PROCEDURE IF EXISTS sp_restock_product(INT, INT);
DROP PROCEDURE IF EXISTS sp_bulk_insert_logs(INT, INT);
DROP TABLE IF EXISTS practice_log;
DROP TABLE IF EXISTS practice_accounts;
