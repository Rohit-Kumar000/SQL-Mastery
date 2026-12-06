/*
===============================================================================
SQL MASTERY | 12 - FULL-TEXT SEARCH
Database: PostgreSQL

Purpose: tsvector | tsquery | ranking | highlighting | GIN index
Full-text search finds documents by meaning-bearing words, not by exact text.
"running" matches "run", and common words like "the" are ignored.
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- HOW IT WORKS
-- ----------------------------------------------------------------------------
--   tsvector : a document turned into searchable words (lowercase, stemmed, no stop words)
--   tsquery  : the search condition (words combined with & | ! and <->)
--   @@       : the match operator ("does this tsvector match this tsquery?")

SELECT to_tsvector('english', 'The quick brown foxes are jumping over lazy dogs');
-- Result: words are lowercased and stemmed ('foxes' -> 'fox', 'jumping' -> 'jump'),
-- stop words such as 'the' and 'are' are removed, and word positions are stored.

SELECT to_tsvector('english', 'running runs ran');          -- 'run' and 'ran' are different words

SELECT to_tsquery('english', 'jumping & fox');              -- 'jump' & 'fox'

SELECT to_tsvector('english', 'The quick brown foxes are jumping') @@ to_tsquery('english', 'jump & fox') AS matches;


-- ----------------------------------------------------------------------------
-- WAYS TO WRITE A QUERY
-- ----------------------------------------------------------------------------
SELECT to_tsquery('english', 'air & fryer');                -- strict syntax: you write the operators
SELECT to_tsquery('english', 'mouse | helmet');             -- OR
SELECT to_tsquery('english', 'cook & !fryer');              -- NOT
SELECT to_tsquery('english', 'cook:*');                     -- prefix match (cook, cooking, cooker ...)
SELECT to_tsquery('english', 'wireless <-> mouse');         -- words next to each other, in order

SELECT plainto_tsquery('english', 'air fryer');             -- plain words, joined with AND
SELECT phraseto_tsquery('english', 'air fryer');            -- exact phrase
SELECT websearch_to_tsquery('english', '"air fryer" -mouse');   -- Google-like syntax (best for user input)


-- ----------------------------------------------------------------------------
-- PRACTICE TABLE: store blog articles
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_articles;

CREATE TABLE practice_articles (
    article_id   SERIAL PRIMARY KEY,
    title        VARCHAR(150) NOT NULL,
    body         TEXT NOT NULL,
    published_on DATE NOT NULL DEFAULT CURRENT_DATE
);

INSERT INTO practice_articles (title, body, published_on) VALUES
    ('How to Choose a Wireless Mouse for Office Work',
     'A good wireless mouse should feel comfortable during long office hours. Look for adjustable DPI, a reliable battery and quiet clicks. Wired options are cheaper, but wireless gives you a clean desk.',
     '2025-05-03'),
    ('Air Fryer or Mixer Grinder: Which Kitchen Appliance Should You Buy First?',
     'Both appliances save time in a busy kitchen. A mixer grinder is essential for chutneys and masalas, while an air fryer helps you cook crispy snacks with very little oil.',
     '2025-05-10'),
    ('Learning SQL: Practice Queries That Build Real Skill',
     'Reading about SQL is not enough. Run queries every day, break things on purpose and learn from each error message. Small projects teach more than long tutorials.',
     '2025-05-17'),
    ('Home Workout Essentials: A Yoga Mat and Dumbbells',
     'You do not need a gym to stay fit. A yoga mat, a pair of dumbbells and a skipping rope are enough for a complete home workout routine.',
     '2025-05-24'),
    ('Cycling to Work: Helmets, Shoes and Safety Tips',
     'Cycling to work saves fuel and keeps you active. Always wear a helmet, use lights after sunset and pick shoes with a firm grip for wet roads.',
     '2025-06-02'),
    ('Healthy Cooking in a Busy Week with an Air Fryer',
     'Cooking healthy meals on weekdays is easier when you plan ahead. Cut vegetables on Sunday, then use the air fryer for quick, low oil dinners.',
     '2025-06-09');


-- ----------------------------------------------------------------------------
-- SEARCHING A TABLE
-- ----------------------------------------------------------------------------

-- Search title and body together
SELECT article_id, title
FROM practice_articles
WHERE to_tsvector('english', title || ' ' || body) @@ websearch_to_tsquery('english', 'air fryer')
ORDER BY article_id;

-- OR, NOT and phrase searches
SELECT article_id, title FROM practice_articles
WHERE to_tsvector('english', title || ' ' || body) @@ websearch_to_tsquery('english', 'helmet or yoga');

SELECT article_id, title FROM practice_articles
WHERE to_tsvector('english', title || ' ' || body) @@ websearch_to_tsquery('english', 'cooking -appliance');

-- Prefix search: everything starting with "cook"
SELECT article_id, title FROM practice_articles
WHERE to_tsvector('english', title || ' ' || body) @@ to_tsquery('english', 'cook:*');

-- Stemming at work: "queries" finds "query" and "queries"
SELECT article_id, title FROM practice_articles
WHERE to_tsvector('english', body) @@ plainto_tsquery('english', 'queries');


-- ----------------------------------------------------------------------------
-- RANKING: best matches first
-- ----------------------------------------------------------------------------
-- setweight: words in the title (A) count more than words in the body (B)
SELECT
    article_id,
    title,
    ROUND(
        CAST(
            ts_rank(
                setweight(to_tsvector('english', title), 'A') || setweight(to_tsvector('english', body), 'B'),
                websearch_to_tsquery('english', 'air fryer')
            ) AS NUMERIC
        ), 4
    ) AS search_rank
FROM practice_articles
WHERE (setweight(to_tsvector('english', title), 'A') || setweight(to_tsvector('english', body), 'B'))
      @@ websearch_to_tsquery('english', 'air fryer')
ORDER BY search_rank DESC;


-- ----------------------------------------------------------------------------
-- HIGHLIGHTING THE MATCH
-- ----------------------------------------------------------------------------
SELECT
    article_id,
    ts_headline(
        'english',
        body,
        websearch_to_tsquery('english', 'wireless mouse'),
        'StartSel=<mark>, StopSel=</mark>, MaxWords=20, MinWords=8'
    ) AS snippet
FROM practice_articles
WHERE to_tsvector('english', body) @@ websearch_to_tsquery('english', 'wireless mouse');


-- ----------------------------------------------------------------------------
-- MAKING IT FAST: stored tsvector column + GIN index
-- ----------------------------------------------------------------------------
-- Calling to_tsvector on every row for every search is slow on big tables.
-- A generated column (PostgreSQL 12+) stores the vector and keeps it up to date.
ALTER TABLE practice_articles
ADD COLUMN search_vector tsvector
GENERATED ALWAYS AS (
    setweight(to_tsvector('english', title), 'A') ||
    setweight(to_tsvector('english', body),  'B')
) STORED;

-- GIN index on the vector
CREATE INDEX idx_articles_search ON practice_articles USING GIN (search_vector);

-- Search the stored column
SELECT article_id, title, ts_rank(search_vector, q) AS search_rank
FROM practice_articles, websearch_to_tsquery('english', 'cooking oil') AS q
WHERE search_vector @@ q
ORDER BY search_rank DESC;

-- See the index in the plan (sequential scans are off only because the table is tiny)
SET enable_seqscan = OFF;
EXPLAIN SELECT article_id FROM practice_articles WHERE search_vector @@ websearch_to_tsquery('english', 'air fryer');
RESET enable_seqscan;


-- ----------------------------------------------------------------------------
-- CONFIGURATION AND LIMITS
-- ----------------------------------------------------------------------------
SHOW default_text_search_config;                            -- often pg_catalog.english

-- 'simple' keeps every word as it is (no stemming, no stop words): good for names and codes
SELECT to_tsvector('simple', 'The Running Dogs');

-- List the available text search configurations
SELECT cfgname FROM pg_ts_config ORDER BY cfgname;

-- Full-text search matches whole words. For spelling mistakes ("wireles mouse")
-- or LIKE '%part%' searches, use the pg_trgm extension (see 15-Extensions).


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_articles;                     -- also removes its index

-- FULL-TEXT SEARCH END
