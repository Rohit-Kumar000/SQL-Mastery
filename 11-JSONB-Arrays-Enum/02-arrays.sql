-- ----------------------------------------------------------------------------
-- ARRAYS
-- ----------------------------------------------------------------------------
-- Any data type can be used as an array: INT[], TEXT[], DATE[] ...
-- Array positions start at 1 (not 0).
-- Use arrays for small, simple lists (tags, phone numbers). For data that grows
-- or needs its own details, use a separate table instead.

DROP TABLE IF EXISTS practice_product_tags;

CREATE TABLE practice_product_tags (
    product_id INT PRIMARY KEY REFERENCES products(product_id),
    tags       TEXT[] NOT NULL DEFAULT '{}'
);

INSERT INTO practice_product_tags (product_id, tags) VALUES
    (1,  ARRAY['office', 'wireless', 'accessory']),
    (2,  '{office,gaming,accessory}'),                    -- text form of an array
    (5,  ARRAY['audio', 'wireless', 'travel']),
    (9,  ARRAY['kitchen', 'healthy-cooking', 'appliance']),
    (19, ARRAY['fitness', 'home-workout', 'yoga']),
    (20, ARRAY['fitness', 'strength', 'home-workout']);

SELECT * FROM practice_product_tags ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- ACCESSING ELEMENTS
-- ----------------------------------------------------------------------------
SELECT
    product_id,
    tags,
    tags[1]              AS first_tag,
    tags[1:2]            AS first_two_tags,               -- slice
    ARRAY_LENGTH(tags, 1) AS tag_count,
    CARDINALITY(tags)    AS tag_count_total               -- works for any number of dimensions
FROM practice_product_tags
ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- SEARCHING ARRAYS
-- ----------------------------------------------------------------------------

-- ANY: one value against the array
SELECT product_id, tags FROM practice_product_tags WHERE 'wireless' = ANY(tags);

-- @> contains all of these values
SELECT product_id, tags FROM practice_product_tags WHERE tags @> ARRAY['fitness'];
SELECT product_id, tags FROM practice_product_tags WHERE tags @> ARRAY['fitness', 'home-workout'];

-- && overlap: has at least one of these values
SELECT product_id, tags FROM practice_product_tags WHERE tags && ARRAY['gaming', 'yoga'];

-- <@ is contained by: every tag is in this list
SELECT product_id, tags FROM practice_product_tags WHERE tags <@ ARRAY['office', 'accessory', 'wireless', 'gaming'];

-- Arrays as a list of values in a filter (similar to IN)
SELECT product_id, product_name
FROM products
WHERE product_id = ANY (ARRAY[1, 5, 9]);

-- Build an array from a query
SELECT ARRAY(SELECT product_id FROM products WHERE price > 5000 ORDER BY product_id) AS expensive_product_ids;


-- ----------------------------------------------------------------------------
-- ARRAY FUNCTIONS
-- ----------------------------------------------------------------------------
SELECT
    tags,
    ARRAY_APPEND(tags, 'bestseller')       AS appended,
    ARRAY_PREPEND('new', tags)             AS prepended,
    ARRAY_REMOVE(tags, 'accessory')        AS removed,
    ARRAY_POSITION(tags, 'wireless')       AS wireless_position,  -- NULL if missing
    ARRAY_CAT(tags, ARRAY['sale'])         AS combined,
    tags || ARRAY['clearance']             AS combined_operator
FROM practice_product_tags
WHERE product_id = 1;

-- Text <-> array
SELECT
    STRING_TO_ARRAY('red,green,blue', ',')           AS color_array,
    ARRAY_TO_STRING(ARRAY['red', 'green', 'blue'], ' / ') AS color_text;

SELECT product_id, ARRAY_TO_STRING(tags, ', ') AS tag_list FROM practice_product_tags ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- CHANGING ARRAYS
-- ----------------------------------------------------------------------------
UPDATE practice_product_tags SET tags = ARRAY_APPEND(tags, 'bestseller') WHERE product_id = 1;
UPDATE practice_product_tags SET tags = ARRAY_REMOVE(tags, 'accessory')  WHERE product_id = 2;
UPDATE practice_product_tags SET tags[1] = 'workspace' WHERE product_id = 1;                -- change one element

SELECT product_id, tags FROM practice_product_tags WHERE product_id IN (1, 2) ORDER BY product_id;


-- ----------------------------------------------------------------------------
-- UNNEST: turn an array into rows
-- ----------------------------------------------------------------------------

-- How many products use each tag?
SELECT tag, COUNT(*) AS products
FROM practice_product_tags, UNNEST(tags) AS tag
GROUP BY tag
ORDER BY products DESC, tag;

-- Keep the position of every element
SELECT product_id, tag, tag_position
FROM practice_product_tags, UNNEST(tags) WITH ORDINALITY AS t(tag, tag_position)
WHERE product_id = 5
ORDER BY tag_position;


-- ----------------------------------------------------------------------------
-- ARRAY_AGG: turn rows into an array
-- ----------------------------------------------------------------------------
SELECT c.category_name, ARRAY_AGG(p.product_name ORDER BY p.product_name) AS products
FROM categories c
JOIN products p ON p.category_id = c.category_id
GROUP BY c.category_name
ORDER BY c.category_name;


-- ----------------------------------------------------------------------------
-- INDEXING ARRAYS
-- ----------------------------------------------------------------------------
-- A GIN index speeds up @>, && and <@
CREATE INDEX idx_tags_gin ON practice_product_tags USING GIN (tags);

SET enable_seqscan = OFF;
EXPLAIN SELECT * FROM practice_product_tags WHERE tags @> ARRAY['fitness'];
RESET enable_seqscan;


-- ----------------------------------------------------------------------------
-- MULTI-DIMENSIONAL ARRAYS (example, not stored)
-- ----------------------------------------------------------------------------
SELECT ARRAY[[1, 2, 3], [4, 5, 6]] AS matrix, (ARRAY[[1, 2, 3], [4, 5, 6]])[2][3] AS element_2_3;   -- 6


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_product_tags;
