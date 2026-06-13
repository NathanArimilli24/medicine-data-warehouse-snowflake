-- ============================================================================
-- 04_ai_sql.sql
-- AI SQL functions on the Bronze descriptive columns.
--
-- Adds two AI-generated columns to the raw table using Snowflake Cortex:
--   AI_RECOMMENDATION : a short prescribing recommendation (LLM completion)
--   AI_SUMMARY        : a one-line summary of the medicine record
--
-- The UPDATEs are scoped to the first 10 medicines to keep credit usage low;
-- widen the WHERE clause to process more rows.
--
-- Dialect: Snowflake SQL (Cortex).
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE DATABASE DB_TEAM_HNP;
USE SCHEMA BRONZE;
USE WAREHOUSE ANIMAL_TASK_WH;

-- ----------------------------------------------------------------------------
-- STEP 1: Add the AI output columns (one-time)
-- ----------------------------------------------------------------------------
ALTER TABLE DRUGDATABASE_RAW ADD COLUMN AI_RECOMMENDATION VARCHAR(5000);
ALTER TABLE DRUGDATABASE_RAW ADD COLUMN AI_SUMMARY         VARCHAR(5000);

-- ----------------------------------------------------------------------------
-- STEP 2a: AI_RECOMMENDATION via CORTEX.COMPLETE (llama3-8b)
-- ----------------------------------------------------------------------------
UPDATE DRUGDATABASE_RAW
SET AI_RECOMMENDATION = SNOWFLAKE.CORTEX.COMPLETE(
    'llama3-8b',
    CONCAT(
        'Based on this medicine:\n',
        'Name: ', MEDICINE_NAME, '\n',
        'Ingredients: ', COMPOSITION, '\n',
        'Uses: ', USES, '\n',
        'Side Effects: ', SIDE_EFFECTS, '\n',
        'Rating: ', EXCELLENT_REVIEW_PERCENTAGE, '%\n\n',
        'Give a 2-sentence recommendation for doctors.'
    )
)
WHERE MEDICINE_NAME IN (
    SELECT MEDICINE_NAME FROM DRUGDATABASE_RAW LIMIT 10
);

-- ----------------------------------------------------------------------------
-- STEP 2b: AI_SUMMARY via CORTEX.SUMMARIZE
-- ----------------------------------------------------------------------------
UPDATE DRUGDATABASE_RAW
SET AI_SUMMARY = SNOWFLAKE.CORTEX.SUMMARIZE(
    CONCAT(
        'Medicine: ', MEDICINE_NAME, '. ',
        'Manufacturer: ', MANUFACTURER, '. ',
        'Ingredients: ', COMPOSITION, '. ',
        'Uses: ', USES, '. ',
        'Side Effects: ', SIDE_EFFECTS, '. ',
        'Rating: ', EXCELLENT_REVIEW_PERCENTAGE, '% excellent reviews.'
    )
)
WHERE MEDICINE_NAME IN (
    SELECT MEDICINE_NAME FROM DRUGDATABASE_RAW LIMIT 10
);

-- ----------------------------------------------------------------------------
-- STEP 3: Inspect the generated columns
-- ----------------------------------------------------------------------------
SELECT
    MEDICINE_NAME,
    AI_RECOMMENDATION,
    AI_SUMMARY
FROM DRUGDATABASE_RAW
WHERE AI_RECOMMENDATION IS NOT NULL
LIMIT 10;
