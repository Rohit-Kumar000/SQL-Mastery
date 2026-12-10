-- ----------------------------------------------------------------------------
-- VACUUM AND TABLE MAINTENANCE
-- ----------------------------------------------------------------------------
-- PostgreSQL uses MVCC: an UPDATE or DELETE does not overwrite a row, it leaves
-- the old version behind as a "dead tuple". Dead tuples waste space and slow
-- queries down until they are cleaned.
--
--   VACUUM            : marks dead space reusable (does not lock reads or writes)
--   VACUUM FULL       : rewrites the whole table and returns space to the OS
--                       (takes an exclusive lock: use rarely)
--   ANALYZE           : refreshes the statistics the query planner uses
--   VACUUM ANALYZE    : both together
--   AUTOVACUUM        : a background process that does all of this automatically
--
-- NOTE: VACUUM cannot run inside a transaction block. Run each VACUUM statement
-- on its own, in auto-commit mode.

DROP TABLE IF EXISTS practice_vacuum_demo;

CREATE TABLE practice_vacuum_demo (
    id      INT PRIMARY KEY,
    payload TEXT NOT NULL
);

-- 50,000 rows made with generate_series
INSERT INTO practice_vacuum_demo (id, payload)
SELECT n, md5(CAST(n AS TEXT))
FROM generate_series(1, 50000) AS g(n);

ANALYZE practice_vacuum_demo;


-- ----------------------------------------------------------------------------
-- 1. TABLE SIZE
-- ----------------------------------------------------------------------------
SELECT
    pg_size_pretty(pg_relation_size('practice_vacuum_demo'))       AS table_size,
    pg_size_pretty(pg_indexes_size('practice_vacuum_demo'))        AS indexes_size,
    pg_size_pretty(pg_total_relation_size('practice_vacuum_demo')) AS total_size;


-- ----------------------------------------------------------------------------
-- 2. CREATE DEAD ROWS
-- ----------------------------------------------------------------------------
UPDATE practice_vacuum_demo SET payload = payload || '-updated' WHERE id <= 25000;
DELETE FROM practice_vacuum_demo WHERE id > 40000;

-- The table grew because the old row versions are still stored
SELECT pg_size_pretty(pg_relation_size('practice_vacuum_demo')) AS table_size_after_changes;

-- Live and dead rows (statistics are updated in the background, so wait a moment and run again)
SELECT relname, n_live_tup, n_dead_tup, last_vacuum, last_autovacuum
FROM pg_stat_user_tables
WHERE relname = 'practice_vacuum_demo';


-- ----------------------------------------------------------------------------
-- 3. VACUUM
-- ----------------------------------------------------------------------------
VACUUM (VERBOSE) practice_vacuum_demo;                        -- prints what it cleaned

SELECT relname, n_live_tup, n_dead_tup, last_vacuum
FROM pg_stat_user_tables
WHERE relname = 'practice_vacuum_demo';

-- The file size usually stays the same: the space is reused by new rows, not given back
SELECT pg_size_pretty(pg_relation_size('practice_vacuum_demo')) AS table_size_after_vacuum;


-- ----------------------------------------------------------------------------
-- 4. VACUUM FULL: shrink the file (locks the table while it runs)
-- ----------------------------------------------------------------------------
VACUUM FULL practice_vacuum_demo;

SELECT pg_size_pretty(pg_relation_size('practice_vacuum_demo')) AS table_size_after_vacuum_full;


-- ----------------------------------------------------------------------------
-- 5. ANALYZE and VACUUM ANALYZE
-- ----------------------------------------------------------------------------
ANALYZE practice_vacuum_demo;
VACUUM ANALYZE practice_vacuum_demo;
VACUUM (ANALYZE, VERBOSE) practice_vacuum_demo;

-- Whole database (examples, not executed):
--   VACUUM;
--   ANALYZE;


-- ----------------------------------------------------------------------------
-- 6. AUTOVACUUM
-- ----------------------------------------------------------------------------
SHOW autovacuum;                                              -- on

SELECT name, setting
FROM pg_settings
WHERE name LIKE 'autovacuum%'
ORDER BY name;

-- A table is vacuumed when dead rows exceed:
--   autovacuum_vacuum_threshold + autovacuum_vacuum_scale_factor * number_of_rows
-- (defaults: 50 + 20% of the table). Busy tables can get stricter settings:
ALTER TABLE practice_vacuum_demo SET (autovacuum_vacuum_scale_factor = 0.05);
ALTER TABLE practice_vacuum_demo RESET (autovacuum_vacuum_scale_factor);


-- ----------------------------------------------------------------------------
-- 7. OTHER MAINTENANCE COMMANDS
-- ----------------------------------------------------------------------------

-- Rebuild the indexes of a table
REINDEX TABLE practice_vacuum_demo;

-- Physically reorder the table by an index (one time, locks the table)
CLUSTER practice_vacuum_demo USING practice_vacuum_demo_pkey;

-- DELETE vs TRUNCATE: DELETE leaves dead rows, TRUNCATE removes everything instantly
--   DELETE FROM practice_vacuum_demo;       -- slow on big tables and needs VACUUM afterwards
--   TRUNCATE TABLE practice_vacuum_demo;    -- fast, no dead rows


-- ----------------------------------------------------------------------------
-- 8. MONITORING
-- ----------------------------------------------------------------------------

-- Tables with the most dead rows
SELECT
    relname,
    n_live_tup,
    n_dead_tup,
    ROUND(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2) AS dead_percent
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC
LIMIT 5;

-- Biggest tables
SELECT relname, pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 5;

-- Database size
SELECT pg_size_pretty(pg_database_size(current_database())) AS database_size;

-- Sessions that are connected right now
SELECT pid, usename, state, LEFT(query, 60) AS query_start
FROM pg_stat_activity
WHERE datname = current_database()
ORDER BY pid;

-- Stop a stuck query (examples, not executed; use the pid from the query above):
--   SELECT pg_cancel_backend(12345);       -- cancel the running query
--   SELECT pg_terminate_backend(12345);    -- close the whole connection


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_vacuum_demo;

-- PARTITIONING AND MAINTENANCE END
