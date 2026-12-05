-- ----------------------------------------------------------------------------
-- ENUM TYPES
-- ----------------------------------------------------------------------------
-- An ENUM is a fixed, ordered list of allowed text values.
-- It is stored compactly, sorts in the order the values were created,
-- and rejects any value that is not in the list.
--
--   Option               | When to choose it
--   ---------------------+-----------------------------------------------------
--   ENUM                 | Small list that almost never changes (status, priority)
--   CHECK (col IN (...)) | Simple rule, easy to change with ALTER TABLE
--   Lookup table + FK    | List changes often, or needs extra columns (label, color)

-- Clean start (the table must be dropped before its types)
DROP TABLE IF EXISTS practice_support_tickets;
DROP TYPE  IF EXISTS ticket_status;
DROP TYPE  IF EXISTS ticket_priority;

CREATE TYPE ticket_priority AS ENUM ('low', 'medium', 'high', 'urgent');
CREATE TYPE ticket_status   AS ENUM ('open', 'in_progress', 'resolved', 'closed');

CREATE TABLE practice_support_tickets (
    ticket_id   SERIAL PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES customers(customer_id),
    subject     VARCHAR(120) NOT NULL,
    priority    ticket_priority NOT NULL DEFAULT 'medium',
    status      ticket_status   NOT NULL DEFAULT 'open',
    created_on  DATE NOT NULL DEFAULT CURRENT_DATE
);

INSERT INTO practice_support_tickets (customer_id, subject, priority, status) VALUES
    (1,  'Wireless mouse stopped connecting',   'high',   'in_progress'),
    (3,  'Refund not received',                 'urgent', 'open'),
    (5,  'Wrong size delivered',                'medium', 'resolved'),
    (8,  'Invoice needs GST number',            'low',    'closed'),
    (10, 'Order delayed by a week',             'high',   'open'),
    (12, 'Change delivery address',             'low',    'open');

SELECT * FROM practice_support_tickets ORDER BY ticket_id;


-- ----------------------------------------------------------------------------
-- USING ENUMS
-- ----------------------------------------------------------------------------

-- Sorting follows the order of creation, not the alphabet
SELECT ticket_id, subject, priority
FROM practice_support_tickets
ORDER BY priority DESC, ticket_id;

-- Comparison operators work too
SELECT ticket_id, subject, priority
FROM practice_support_tickets
WHERE priority >= 'high'
ORDER BY priority DESC;

-- Group and count
SELECT status, COUNT(*) AS tickets
FROM practice_support_tickets
GROUP BY status
ORDER BY status;

-- Enum helper functions
SELECT
    ENUM_FIRST(NULL::ticket_priority)                      AS lowest,
    ENUM_LAST(NULL::ticket_priority)                       AS highest,
    ENUM_RANGE(NULL::ticket_priority)                      AS all_values,
    ENUM_RANGE('medium'::ticket_priority, 'urgent')        AS medium_to_urgent;

-- Casting text to an enum
SELECT 'high'::ticket_priority AS priority;
-- SELECT 'critical'::ticket_priority;                    -- ERROR: invalid input value for enum

-- Change a status
UPDATE practice_support_tickets SET status = 'resolved' WHERE ticket_id = 2;


-- ----------------------------------------------------------------------------
-- CHANGING AN ENUM
-- ----------------------------------------------------------------------------
-- New values can be added in a chosen position
ALTER TYPE ticket_status ADD VALUE IF NOT EXISTS 'reopened' AFTER 'resolved';

-- A value can be renamed
ALTER TYPE ticket_status RENAME VALUE 'in_progress' TO 'working';

-- Values CANNOT be removed or reordered. To do that, create a new type and
-- convert the column (ALTER TABLE ... ALTER COLUMN ... TYPE new_type USING ...).

-- See the values of the types
SELECT t.typname AS enum_type, e.enumlabel AS value, e.enumsortorder AS sort_order
FROM pg_type t
JOIN pg_enum e ON e.enumtypid = t.oid
WHERE t.typname IN ('ticket_priority', 'ticket_status')
ORDER BY t.typname, e.enumsortorder;


-- ----------------------------------------------------------------------------
-- DOMAIN: a data type with a built-in rule
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_addresses;
DROP DOMAIN IF EXISTS pincode_domain;

-- Indian PIN code: exactly 6 digits, first digit not zero
CREATE DOMAIN pincode_domain AS CHAR(6)
    CHECK (VALUE ~ '^[1-9][0-9]{5}$');

CREATE TABLE practice_addresses (
    address_id SERIAL PRIMARY KEY,
    line1      VARCHAR(100) NOT NULL,
    city       VARCHAR(50)  NOT NULL,
    pincode    pincode_domain NOT NULL
);

INSERT INTO practice_addresses (line1, city, pincode) VALUES
    ('12 MG Road',       'Pune',   '411001'),
    ('45 Park Street',   'Kolkata','700016');

-- INSERT INTO practice_addresses (line1, city, pincode) VALUES ('Sector 5', 'Noida', '012345');
-- ERROR: value for domain pincode_domain violates check constraint

SELECT * FROM practice_addresses;


-- ----------------------------------------------------------------------------
-- COMPOSITE TYPE: several fields grouped into one value
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_warehouses;
DROP TYPE  IF EXISTS address_type;

CREATE TYPE address_type AS (
    line1   TEXT,
    city    TEXT,
    pincode CHAR(6)
);

CREATE TABLE practice_warehouses (
    warehouse_id SERIAL PRIMARY KEY,
    name         VARCHAR(60) NOT NULL,
    location     address_type
);

INSERT INTO practice_warehouses (name, location) VALUES
    ('North Hub', ROW('Plot 7, Sector 18', 'Gurugram', '122015')),
    ('West Hub',  ROW('Unit 3, MIDC Area', 'Pune',     '411019'));

-- Brackets are needed to read a field from a composite column
SELECT name, (location).city AS city, (location).pincode AS pincode
FROM practice_warehouses;

UPDATE practice_warehouses SET location.city = 'Mumbai' WHERE name = 'West Hub';

SELECT name, location FROM practice_warehouses ORDER BY warehouse_id;


-- ----------------------------------------------------------------------------
-- CLEANUP
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS practice_warehouses;
DROP TABLE IF EXISTS practice_addresses;
DROP TABLE IF EXISTS practice_support_tickets;
DROP TYPE  IF EXISTS address_type;
DROP DOMAIN IF EXISTS pincode_domain;
DROP TYPE  IF EXISTS ticket_status;
DROP TYPE  IF EXISTS ticket_priority;

-- JSONB, ARRAYS AND ENUM END
