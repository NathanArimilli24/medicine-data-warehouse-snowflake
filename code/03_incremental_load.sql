-- ============================================================================
-- 03_incremental_load.sql
-- Incremental load: simulate new incoming data and propagate it through the
-- Bronze -> Silver -> Gold layers.
--
-- A small CSV in the same 9-column format as the source (3 hand-built rows,
-- one manufactured by GSK) is staged and appended to Bronze. Re-running the
-- Silver script rebuilds the dimension/child tables, and the Gold dynamic
-- tables refresh automatically, so the new GSK medicine appears downstream.
--
-- Sample file: data/sample_incremental_load.csv
-- Dialect: Snowflake SQL.
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE DATABASE DB_TEAM_HNP;
USE SCHEMA BRONZE;
USE WAREHOUSE ANIMAL_TASK_WH;

-- ----------------------------------------------------------------------------
-- Row count before the load (baseline for the before/after comparison)
-- ----------------------------------------------------------------------------
SELECT COUNT(*) AS rows_before_load
FROM Bronze.DrugDatabase_Raw;

-- ----------------------------------------------------------------------------
-- STEP 1: Staging table matching the source format
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TABLE Bronze.DrugDatabase_Staging (
    Medicine_Name               VARCHAR,
    Composition                 VARCHAR,
    Uses                        VARCHAR,
    Side_Effects                VARCHAR,
    Image_URL                   VARCHAR,
    Manufacturer                VARCHAR,
    Excellent_Review_Percentage NUMBER,
    Average_Review_Percentage   NUMBER,
    Poor_Review_Percentage      NUMBER
);

-- ----------------------------------------------------------------------------
-- STEP 2: Load the sample CSV into staging
-- ----------------------------------------------------------------------------
COPY INTO Bronze.DrugDatabase_Staging
FROM @IncrementalLoad/sample_incremental_load.csv
FILE_FORMAT = (TYPE = 'CSV' FIELD_OPTIONALLY_ENCLOSED_BY = '"' SKIP_HEADER = 1);

-- ----------------------------------------------------------------------------
-- STEP 3: Append staging rows to Bronze.
-- Columns are listed explicitly so this still works after 04_ai_sql.sql adds
-- the AI_RECOMMENDATION / AI_SUMMARY columns to DrugDatabase_Raw (a bare
-- SELECT * would otherwise hit a column-count mismatch).
-- ----------------------------------------------------------------------------
INSERT INTO Bronze.DrugDatabase_Raw (
    Medicine_Name,
    Composition,
    Uses,
    Side_Effects,
    Image_URL,
    Manufacturer,
    Excellent_Review_Percentage,
    Average_Review_Percentage,
    Poor_Review_Percentage
)
SELECT
    Medicine_Name,
    Composition,
    Uses,
    Side_Effects,
    Image_URL,
    Manufacturer,
    Excellent_Review_Percentage,
    Average_Review_Percentage,
    Poor_Review_Percentage
FROM Bronze.DrugDatabase_Staging;

-- ----------------------------------------------------------------------------
-- STEP 4: Row count after the load (expected: before + 3)
-- ----------------------------------------------------------------------------
SELECT COUNT(*) AS rows_after_load
FROM Bronze.DrugDatabase_Raw;

-- ----------------------------------------------------------------------------
-- STEP 5: Cleanup staging
-- ----------------------------------------------------------------------------
TRUNCATE TABLE Bronze.DrugDatabase_Staging;

-- ----------------------------------------------------------------------------
-- STEP 6: Rebuild Silver so the new rows flow into the dimensional model.
-- Re-run 01_silver_layer.sql, then verify the medicine count grew by 3:
--   SELECT COUNT(*) AS rows_after_load FROM Silver.DrugDatabase_Medicine_Ref;
--
-- Gold dynamic tables refresh on their TARGET_LAG. To see the new GSK medicine
-- immediately, force a refresh, then query:
--   ALTER DYNAMIC TABLE Gold.DM_MANUFACTURER_PERFORMANCE REFRESH;
--   SELECT TOTAL_MEDICINES
--   FROM Gold.DM_MANUFACTURER_PERFORMANCE
--   WHERE Manufacturer = 'GlaxoSmithKline Pharmaceuticals Ltd';
-- ----------------------------------------------------------------------------
