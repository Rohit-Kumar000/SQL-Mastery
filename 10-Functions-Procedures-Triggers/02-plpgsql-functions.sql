-- ----------------------------------------------------------------------------
-- PL/pgSQL FUNCTIONS
-- ----------------------------------------------------------------------------
-- PL/pgSQL is PostgreSQL's procedural language. It adds variables, IF,
-- loops, error handling and messages on top of SQL.
--
-- Structure:
--   DECLARE   -- variables (optional)
--   BEGIN     -- the logic
--   EXCEPTION -- error handling (optional)
--   END;

-- 1. Variables, SELECT ... INTO and IF
CREATE OR REPLACE FUNCTION fn_order_total(p_order_id INT)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    SELECT SUM(quantity * unit_price)
    INTO v_total
    FROM order_items
    WHERE order_id = p_order_id;

    IF v_total IS NULL THEN
        RAISE NOTICE 'Order % has no items or does not exist', p_order_id;
        RETURN 0;
    END IF;

    RETURN v_total;
END;
$$;

SELECT fn_order_total(1);
SELECT fn_order_total(9999);                              -- prints a NOTICE and returns 0


-- 2. IF / ELSIF / ELSE: shipping charge by order value
CREATE OR REPLACE FUNCTION fn_shipping_charge(p_order_total NUMERIC)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_order_total >= 2000 THEN
        RETURN 0;
    ELSIF p_order_total >= 1000 THEN
        RETURN 40;
    ELSE
        RETURN 80;
    END IF;
END;
$$;

SELECT
    order_id,
    fn_order_total(order_id)                                   AS order_total,
    fn_shipping_charge(fn_order_total(order_id))               AS shipping_charge
FROM orders
ORDER BY order_id
LIMIT 8;


-- 3. Loops: FOR, WHILE and EXIT
CREATE OR REPLACE FUNCTION fn_factorial(p_n INT)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_result NUMERIC := 1;
BEGIN
    FOR i IN 1..p_n LOOP                                  -- FOR loop over a range
        v_result := v_result * i;
    END LOOP;
    RETURN v_result;
END;
$$;

SELECT fn_factorial(5);                                   -- 120

CREATE OR REPLACE FUNCTION fn_count_digits(p_number BIGINT)
RETURNS INT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_number BIGINT := ABS(p_number);
    v_count  INT := 1;
BEGIN
    WHILE v_number >= 10 LOOP                             -- WHILE loop
        v_number := v_number / 10;
        v_count  := v_count + 1;
    END LOOP;
    RETURN v_count;
END;
$$;

SELECT fn_count_digits(98765);                            -- 5


-- 4. Looping over query results (RECORD) and RAISE NOTICE
CREATE OR REPLACE FUNCTION fn_report_low_stock(p_threshold INT DEFAULT 20)
RETURNS INT
LANGUAGE plpgsql
AS $$
DECLARE
    rec     RECORD;
    v_count INT := 0;
BEGIN
    FOR rec IN
        SELECT product_name, stock_quantity
        FROM products
        WHERE stock_quantity < p_threshold
        ORDER BY stock_quantity
    LOOP
        RAISE NOTICE 'Low stock: % (% left)', rec.product_name, rec.stock_quantity;
        v_count := v_count + 1;
    END LOOP;

    RETURN v_count;
END;
$$;

SELECT fn_report_low_stock(20) AS low_stock_products;


-- 5. Returning many rows: RETURN QUERY
-- Output column names are different from table columns on purpose, because
-- in PL/pgSQL a name that matches an output column can cause "ambiguous" errors.
CREATE OR REPLACE FUNCTION fn_orders_by_status(p_status TEXT)
RETURNS TABLE (o_id INT, o_date DATE, customer_name TEXT, total NUMERIC)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    SELECT
        o.order_id,
        o.order_date,
        c.first_name || ' ' || c.last_name,
        SUM(oi.quantity * oi.unit_price)
    FROM orders o
    JOIN customers c    ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status = p_status
    GROUP BY o.order_id, o.order_date, c.first_name, c.last_name
    ORDER BY o.order_id;
END;
$$;

SELECT * FROM fn_orders_by_status('pending');
SELECT * FROM fn_orders_by_status('completed') WHERE total > 5000;


-- 6. OUT parameters: return more than one value
CREATE OR REPLACE FUNCTION fn_customer_summary(
    p_customer_id INT,
    OUT total_orders INT,
    OUT total_spent  NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    SELECT COUNT(DISTINCT o.order_id), COALESCE(SUM(oi.quantity * oi.unit_price), 0)
    INTO total_orders, total_spent
    FROM orders o
    LEFT JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.customer_id = p_customer_id;
END;
$$;

SELECT * FROM fn_customer_summary(1);


-- 7. Raising errors and using %TYPE
CREATE OR REPLACE FUNCTION fn_get_product_price(p_product_id INT)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_price products.price%TYPE;                          -- same data type as the column
BEGIN
    SELECT price INTO v_price
    FROM products
    WHERE product_id = p_product_id;

    IF NOT FOUND THEN                                     -- FOUND is true if the last query returned a row
        RAISE EXCEPTION 'Product % does not exist', p_product_id;
    END IF;

    RETURN v_price;
END;
$$;

SELECT fn_get_product_price(1);                           -- 799.00
-- SELECT fn_get_product_price(9999);                     -- ERROR: Product 9999 does not exist


-- 8. Handling errors with EXCEPTION
CREATE OR REPLACE FUNCTION fn_safe_divide(p_a NUMERIC, p_b NUMERIC)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    RETURN p_a / p_b;
EXCEPTION
    WHEN division_by_zero THEN
        RAISE NOTICE 'Cannot divide % by zero, returning NULL', p_a;
        RETURN NULL;
END;
$$;

SELECT fn_safe_divide(10, 4);                             -- 2.5000000000000000
SELECT fn_safe_divide(10, 0);                             -- NULL (with a NOTICE)


-- 9. Anonymous block (DO): run PL/pgSQL once, without creating a function
DO $$
DECLARE
    v_products  INT;
    v_customers INT;
BEGIN
    SELECT COUNT(*) INTO v_products  FROM products;
    SELECT COUNT(*) INTO v_customers FROM customers;
    RAISE NOTICE 'The store has % products and % customers', v_products, v_customers;
END;
$$;

-- Catching an error inside a DO block
DO $$
BEGIN
    PERFORM fn_get_product_price(9999);                   -- PERFORM runs a query and ignores the result
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Caught error: %', SQLERRM;
END;
$$;
