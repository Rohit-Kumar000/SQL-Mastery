/*
===============================================================================
SQL MASTERY | 15 - EXTENSIONS
Database: PostgreSQL

Purpose: CREATE EXTENSION | pg_trgm | pgcrypto | citext | unaccent | uuid-ossp
Extensions add new data types, functions and index types to PostgreSQL.
Most of them ship with the "contrib" package of the PostgreSQL installation.
Run this file as a superuser (or a user allowed to install trusted extensions).
===============================================================================
*/


-- ----------------------------------------------------------------------------
-- DISCOVER EXTENSIONS
-- ----------------------------------------------------------------------------

-- Extensions that can be installed on this server
SELECT name, default_version, installed_version, comment
FROM pg_available_extensions
WHERE name IN ('pg_trgm', 'pgcrypto', 'citext', 'unaccent', 'uuid-ossp', 'hstore', 'pg_stat_statements')
ORDER BY name;

-- Extensions already installed in this database (in psql: \dx)
SELECT extname, extversion FROM pg_extension ORDER BY extname;

-- Install (IF NOT EXISTS makes it safe to run again)
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";


-- ----------------------------------------------------------------------------
-- 1. pg_trgm: fuzzy text search and fast LIKE '%text%'
-- ----------------------------------------------------------------------------
-- A trigram is a group of 3 characters. Two texts are similar when they share
-- many trigrams. This finds results even when the user makes spelling mistakes.

SELECT show_trgm('mouse');
SELECT similarity('Wireless Mouse', 'Wireles Mous') AS similarity_score;     -- between 0 and 1

-- % operator: "is similar to" (default threshold 0.3)
SELECT product_name, ROUND(similarity(product_name, 'wireles mouse')::NUMERIC, 3) AS similarity_score
FROM products
WHERE product_name % 'wireles mouse'
ORDER BY similarity_score DESC;

SELECT product_name, ROUND(similarity(product_name, 'blutooth headfone')::NUMERIC, 3) AS similarity_score
FROM products
WHERE product_name % 'blutooth headfone'
ORDER BY similarity_score DESC;

-- Change the threshold for the current session
SET pg_trgm.similarity_threshold = 0.2;
SELECT product_name FROM products WHERE product_name % 'tawa';
RESET pg_trgm.similarity_threshold;

-- A trigram GIN index also speeds up LIKE '%text%' and ILIKE '%text%'
CREATE INDEX idx_products_name_trgm ON products USING GIN (product_name gin_trgm_ops);

SET enable_seqscan = OFF;
EXPLAIN SELECT * FROM products WHERE product_name ILIKE '%mixer%';
RESET enable_seqscan;

SELECT product_name FROM products WHERE product_name ILIKE '%mixer%';


-- ----------------------------------------------------------------------------
-- 2. pgcrypto: hashing and password storage
-- ----------------------------------------------------------------------------

-- Hash functions (the result is bytea, encode() makes it readable)
SELECT encode(digest('SQL Mastery', 'sha256'), 'hex') AS sha256_hash;

-- Random values
SELECT gen_random_uuid() AS random_uuid;                     -- built in since PostgreSQL 13
SELECT encode(gen_random_bytes(8), 'hex') AS random_token;

-- Store passwords as salted bcrypt hashes. Never store plain text passwords.
DROP TABLE IF EXISTS practice_users;

CREATE TABLE practice_users (
    user_id       SERIAL PRIMARY KEY,
    username      VARCHAR(50) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL
);

INSERT INTO practice_users (username, password_hash) VALUES
    ('aarav', crypt('Str0ng@Pass', gen_salt('bf'))),
    ('priya', crypt('Another#Pass1', gen_salt('bf')));

SELECT username, password_hash FROM practice_users;          -- looks different even for equal passwords (random salt)

-- Check a login attempt: hash the typed password with the stored hash as the salt
SELECT username, (password_hash = crypt('Str0ng@Pass', password_hash)) AS password_ok
FROM practice_users
WHERE username = 'aarav';

SELECT username, (password_hash = crypt('wrong-password', password_hash)) AS password_ok
FROM practice_users
WHERE username = 'aarav';


-- ----------------------------------------------------------------------------
-- 3. citext: case-insensitive text
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_subscribers;

CREATE TABLE practice_subscribers (
    subscriber_id SERIAL PRIMARY KEY,
    email         CITEXT NOT NULL UNIQUE
);

INSERT INTO practice_subscribers (email) VALUES ('Aditi.Sharma@Example.in');

-- Matches in any letter case
SELECT * FROM practice_subscribers WHERE email = 'aditi.sharma@example.in';

-- UNIQUE also ignores case, so this fails:
-- INSERT INTO practice_subscribers (email) VALUES ('ADITI.SHARMA@EXAMPLE.IN');


-- ----------------------------------------------------------------------------
-- 4. unaccent: remove accents and diacritics
-- ----------------------------------------------------------------------------
SELECT unaccent('Café Crème') AS cleaned_text;               -- Cafe Creme
SELECT unaccent('Śrīnivāsan') AS cleaned_name;               -- Srinivasan

-- Accent-insensitive search
SELECT 'Śrīnivāsan' ILIKE '%' || 'srinivasan' || '%'                    AS plain_match,       -- false
       unaccent('Śrīnivāsan') ILIKE '%' || unaccent('srinivasan') || '%' AS unaccented_match;  -- true


-- ----------------------------------------------------------------------------
-- 5. uuid-ossp: UUID generation
-- ----------------------------------------------------------------------------
SELECT uuid_generate_v4() AS uuid_v4;
SELECT uuid_generate_v5(uuid_ns_url(), 'https://example.in/products/1') AS stable_uuid;   -- same input, same UUID

-- Tip: on PostgreSQL 13+, gen_random_uuid() does the same as v4 without any extension.
DROP TABLE IF EXISTS practice_sessions;

CREATE TABLE practice_sessions (
    session_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_name  TEXT NOT NULL,
    started_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO practice_sessions (user_name) VALUES ('aarav'), ('priya') RETURNING session_id, user_name;


-- ----------------------------------------------------------------------------
-- 6. pg_stat_statements: find the slowest queries (example, not executed)
-- ----------------------------------------------------------------------------
-- This extension must be loaded when the server starts. In postgresql.conf set:
--     shared_preload_libraries = 'pg_stat_statements'
-- then restart PostgreSQL and run:
--     CREATE EXTENSION pg_stat_statements;
--
-- Then see which queries use the most time (PostgreSQL 13+ column names):
--     SELECT
--         LEFT(query, 60)                          AS query_start,
--         calls,
--         ROUND(total_exec_time::NUMERIC, 2)       AS total_ms,
--         ROUND(mean_exec_time::NUMERIC, 2)        AS mean_ms,
--         rows
--     FROM pg_stat_statements
--     ORDER BY total_exec_time DESC
--     LIMIT 5;


-- ----------------------------------------------------------------------------
-- MANAGE EXTENSIONS
-- ----------------------------------------------------------------------------
-- ALTER EXTENSION pg_trgm UPDATE;                  -- upgrade to the newest installed version
-- DROP EXTENSION IF EXISTS hstore;                 -- remove (fails if objects still use it)
-- DROP EXTENSION IF EXISTS pg_trgm CASCADE;        -- also drops objects that depend on it

-- Other popular extensions: hstore (key-value type), tablefunc (crosstab), postgis (maps),
-- pg_cron (scheduled jobs), pgvector (AI embeddings), timescaledb (time series)


-- ----------------------------------------------------------------------------
-- CLEANUP (the extensions stay installed; only our practice objects are removed)
-- ----------------------------------------------------------------------------
DROP INDEX IF EXISTS idx_products_name_trgm;
DROP TABLE IF EXISTS practice_users;
DROP TABLE IF EXISTS practice_subscribers;
DROP TABLE IF EXISTS practice_sessions;

-- EXTENSIONS END
