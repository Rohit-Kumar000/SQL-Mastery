/*
===============================================================================
SQL MASTERY | 11 - JSONB, ARRAYS AND ENUM
Database: PostgreSQL

Purpose: JSONB | ARRAY | ENUM | DOMAIN | COMPOSITE TYPES
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- JSONB
-- ----------------------------------------------------------------------------
-- JSONB stores JSON in a binary format. Use it for flexible data whose shape
-- differs from row to row (for example, product specifications).
--
--   Feature          | JSON            | JSONB
--   -----------------+-----------------+-----------------------------------
--   Storage          | Exact text      | Binary (parsed once)
--   Key order, spaces| Kept            | Not kept; duplicate keys removed
--   Speed to query   | Slower          | Faster
--   Indexing (GIN)   | No              | Yes
--   Recommended      | Rarely          | Almost always

-- Practice table
DROP TABLE IF EXISTS practice_product_specs;

CREATE TABLE practice_product_specs (
    product_id INT PRIMARY KEY REFERENCES products(product_id),
    specs      JSONB NOT NULL
);

INSERT INTO practice_product_specs (product_id, specs) VALUES
    (1,  '{"brand": "TechNova", "connectivity": "wireless", "dpi": 1600, "colors": ["black", "blue"], "warranty": {"years": 1, "type": "carry-in"}}'),
    (2,  '{"brand": "TechNova", "connectivity": "wired", "switch": "blue", "backlight": true, "colors": ["black"], "warranty": {"years": 2, "type": "carry-in"}}'),
    (5,  '{"brand": "SoundWave", "connectivity": "bluetooth", "battery_hours": 30, "colors": ["black", "red", "white"], "warranty": {"years": 1, "type": "replacement"}}'),
    (6,  '{"brand": "HomeEase", "capacity_litres": 1.5, "power_watts": 1500, "colors": ["silver"], "warranty": {"years": 1, "type": "onsite"}}'),
    (9,  '{"brand": "HomeEase", "capacity_litres": 4.2, "power_watts": 1400, "colors": ["black", "grey"], "warranty": {"years": 2, "type": "onsite"}}'),
    (16, '{"brand": "UrbanWear", "material": "denim", "sizes": ["S", "M", "L", "XL"], "colors": ["blue"], "care": {"machine_wash": true}}');

SELECT * FROM practice_product_specs ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- READING VALUES
-- ----------------------------------------------------------------------------
--   ->   get a JSON value by key / index (result is JSONB)
--   ->>  get a value by key / index as TEXT
--   #>   get a value by path (JSONB)
--   #>>  get a value by path as TEXT
SELECT
    product_id,
    specs -> 'brand'                    AS brand_jsonb,           -- "TechNova" (with quotes)
    specs ->> 'brand'                   AS brand_text,            -- TechNova
    specs -> 'warranty' ->> 'years'     AS warranty_years,        -- nested key
    specs #>> '{warranty,type}'         AS warranty_type,         -- same, using a path
    specs -> 'colors' ->> 0             AS first_color            -- array index starts at 0 in JSON
FROM practice_product_specs
ORDER BY product_id;

-- Join with the products table
SELECT p.product_name, p.price, ps.specs ->> 'brand' AS brand
FROM products p
JOIN practice_product_specs ps ON ps.product_id = p.product_id
ORDER BY p.product_name;


-- ----------------------------------------------------------------------------
-- FILTERING
-- ----------------------------------------------------------------------------

-- Text comparison
SELECT product_id, specs ->> 'brand' AS brand
FROM practice_product_specs
WHERE specs ->> 'brand' = 'HomeEase';

-- Numeric comparison: cast the text value first
SELECT product_id, specs ->> 'power_watts' AS power_watts
FROM practice_product_specs
WHERE (specs ->> 'power_watts')::INT >= 1450;

SELECT product_id
FROM practice_product_specs
WHERE (specs -> 'warranty' ->> 'years')::INT >= 2;

-- Containment (@>): does the JSON contain this piece?
SELECT product_id FROM practice_product_specs WHERE specs @> '{"connectivity": "wireless"}';
SELECT product_id FROM practice_product_specs WHERE specs @> '{"colors": ["black"]}';
SELECT product_id FROM practice_product_specs WHERE specs @> '{"warranty": {"type": "onsite"}}';

-- Key existence: ? (one key), ?| (any of the keys), ?& (all of the keys)
-- Note: some tools (for example JDBC based clients) treat "?" as a parameter placeholder.
-- If that happens, use the function form: jsonb_exists(specs, 'key'),
-- jsonb_exists_any(specs, ARRAY[...]) and jsonb_exists_all(specs, ARRAY[...]).
SELECT product_id FROM practice_product_specs WHERE specs ? 'battery_hours';
SELECT product_id FROM practice_product_specs WHERE specs ?| ARRAY['dpi', 'battery_hours'];
SELECT product_id FROM practice_product_specs WHERE specs ?& ARRAY['brand', 'sizes'];


-- ----------------------------------------------------------------------------
-- CHANGING JSONB
-- ----------------------------------------------------------------------------
SELECT
    product_id,
    jsonb_set(specs, '{warranty,years}', '3')       AS warranty_extended,   -- change a nested value
    specs || '{"discount_percent": 10}'             AS with_discount,       -- add or overwrite keys
    specs - 'colors'                                AS without_colors,      -- remove a key
    specs #- '{warranty,type}'                      AS without_warranty_type -- remove by path
FROM practice_product_specs
WHERE product_id = 1;

-- Save a change
UPDATE practice_product_specs
SET specs = jsonb_set(specs, '{warranty,years}', '3')
WHERE product_id = 1;

SELECT specs -> 'warranty' AS warranty FROM practice_product_specs WHERE product_id = 1;


-- ----------------------------------------------------------------------------
-- TURNING JSONB INTO ROWS
-- ----------------------------------------------------------------------------

-- Keys and values of one object
SELECT key, value
FROM practice_product_specs, jsonb_each(specs)
WHERE product_id = 6;

SELECT jsonb_object_keys(specs) AS spec_key
FROM practice_product_specs
WHERE product_id = 1;

-- One row per array element: how many products come in each color?
SELECT color, COUNT(*) AS products
FROM practice_product_specs, jsonb_array_elements_text(specs -> 'colors') AS color
GROUP BY color
ORDER BY products DESC, color;

-- Type and size helpers
SELECT
    product_id,
    jsonb_typeof(specs -> 'colors')        AS colors_type,       -- array
    jsonb_array_length(specs -> 'colors')  AS number_of_colors
FROM practice_product_specs
ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- BUILDING JSONB FROM TABLE DATA
-- ----------------------------------------------------------------------------

-- One JSON object per row
SELECT jsonb_build_object('product', product_name, 'price', price, 'in_stock', stock_quantity > 0) AS product_json
FROM products
WHERE category_id = 3;

-- A whole row as JSON
SELECT to_jsonb(c) AS customer_json
FROM customers c
LIMIT 2;

-- Aggregate rows into a JSON array: products of every category
SELECT c.category_name, jsonb_agg(p.product_name ORDER BY p.product_name) AS products
FROM categories c
JOIN products p ON p.category_id = c.category_id
GROUP BY c.category_name
ORDER BY c.category_name;

-- Nested JSON: an order with its items (typical API response shape)
SELECT
    o.order_id,
    o.status,
    jsonb_agg(
        jsonb_build_object('product', p.product_name, 'quantity', oi.quantity, 'price', oi.unit_price)
    ) AS items
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p     ON p.product_id = oi.product_id
WHERE o.order_id IN (1, 2)
GROUP BY o.order_id, o.status
ORDER BY o.order_id;


-- ----------------------------------------------------------------------------
-- JSON PATH (PostgreSQL 12+)
-- ----------------------------------------------------------------------------
SELECT product_id
FROM practice_product_specs
WHERE jsonb_path_exists(specs, '$.warranty ? (@.years >= 2)');

SELECT product_id, jsonb_path_query(specs, '$.colors[*]') AS color
FROM practice_product_specs
WHERE product_id = 5;


-- ----------------------------------------------------------------------------
-- INDEXING JSONB
-- ----------------------------------------------------------------------------

-- GIN index: speeds up @>, ?, ?| and ?&
CREATE INDEX idx_specs_gin ON practice_product_specs USING GIN (specs);

-- Smaller and faster index that supports only @> (and not the ? operators)
CREATE INDEX idx_specs_gin_path_ops ON practice_product_specs USING GIN (specs jsonb_path_ops);

-- B-tree index on one extracted value
CREATE INDEX idx_specs_brand ON practice_product_specs ((specs ->> 'brand'));

-- The tables are tiny, so sequential scans are switched off only to show the index plan
SET enable_seqscan = OFF;

EXPLAIN SELECT * FROM practice_product_specs WHERE specs @> '{"connectivity": "wireless"}';
EXPLAIN SELECT * FROM practice_product_specs WHERE specs ->> 'brand' = 'TechNova';

RESET enable_seqscan;


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_product_specs;              -- also removes its indexes
