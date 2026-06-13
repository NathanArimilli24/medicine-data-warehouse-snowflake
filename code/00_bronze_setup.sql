-- ============================================================================
-- 00_bronze_setup.sql
-- Bronze layer: create the data warehouse schemas and load the raw dataset.
--
-- This is the foundation of the medallion architecture. The Bronze layer holds
-- the raw Kaggle "11000 Medicine details" data exactly as imported, with no
-- transformations. Silver and Gold are built from it in later scripts.
--
-- Dialect: Snowflake SQL.
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE DATABASE DB_TEAM_HNP;
USE WAREHOUSE ANIMAL_TASK_WH;

-- ----------------------------------------------------------------------------
-- STEP 1: Create the three medallion schemas
-- ----------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS BRONZE;
CREATE SCHEMA IF NOT EXISTS SILVER;
CREATE SCHEMA IF NOT EXISTS GOLD;

USE SCHEMA BRONZE;

-- ----------------------------------------------------------------------------
-- STEP 2: Create the raw table matching the source CSV (9 columns)
-- Source: https://www.kaggle.com/datasets/singhnavjot2062001/11000-medicine-details
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TABLE Bronze.DrugDatabase_Raw (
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
-- STEP 3: Load the CSV into the raw table
--
-- The full dataset is staged in an internal stage (here named @DrugLoad).
-- Create the stage and PUT the file, or upload it through the Snowsight UI,
-- then run the COPY INTO below.
-- ----------------------------------------------------------------------------
CREATE STAGE IF NOT EXISTS Bronze.DrugLoad;

-- From SnowSQL, stage the local file first:
--   PUT file:///path/to/Medicine_Details.csv @Bronze.DrugLoad;

COPY INTO Bronze.DrugDatabase_Raw
FROM @Bronze.DrugLoad/Medicine_Details.csv
FILE_FORMAT = (TYPE = 'CSV' FIELD_OPTIONALLY_ENCLOSED_BY = '"' SKIP_HEADER = 1);

-- ----------------------------------------------------------------------------
-- STEP 4: Sanity check the load (expected ~11,825 rows)
-- ----------------------------------------------------------------------------
SELECT COUNT(*) AS rows_loaded FROM Bronze.DrugDatabase_Raw;
