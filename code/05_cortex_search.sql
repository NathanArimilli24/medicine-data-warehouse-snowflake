-- ============================================================================
-- 05_cortex_search.sql
-- Cortex Search service over the Bronze descriptive data.
--
-- Builds a semantic search service on MEDICINE_NAME (with the surrounding
-- descriptive columns as searchable attributes), then runs three example
-- natural-language searches.
--
-- Dialect: Snowflake SQL (Cortex Search).
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE DATABASE DB_TEAM_HNP;
USE SCHEMA BRONZE;
USE WAREHOUSE ANIMAL_TASK_WH;

-- ----------------------------------------------------------------------------
-- Create the search service
-- ----------------------------------------------------------------------------
CREATE OR REPLACE CORTEX SEARCH SERVICE BRONZE_SEARCH
ON MEDICINE_NAME
WAREHOUSE = ANIMAL_TASK_WH
TARGET_LAG = '1 minute'
AS (
    SELECT
        MEDICINE_NAME,
        COMPOSITION,
        USES,
        SIDE_EFFECTS,
        MANUFACTURER,
        EXCELLENT_REVIEW_PERCENTAGE,
        AVERAGE_REVIEW_PERCENTAGE,
        POOR_REVIEW_PERCENTAGE,
        IMAGE_URL,
        AI_RECOMMENDATION,
        AI_SUMMARY
    FROM DRUGDATABASE_RAW
);

-- ----------------------------------------------------------------------------
-- Search 1: antibiotics for bacterial infections
-- ----------------------------------------------------------------------------
WITH search_results AS (
    SELECT PARSE_JSON(
        SYSTEM$CORTEX_SEARCH_QUERY(
            'DB_TEAM_HNP.BRONZE.BRONZE_SEARCH',
            '{"query": "antibiotics for bacterial infections", "limit": 10}'
        )
    ) AS result
)
SELECT
    f.value:MEDICINE_NAME::STRING AS medicine_name,
    f.value:"@scores":cosine_similarity::FLOAT AS relevance_score
FROM search_results,
LATERAL FLATTEN(input => result:results) f
ORDER BY relevance_score DESC;

-- ----------------------------------------------------------------------------
-- Search 2: pain relief for headache and fever
-- ----------------------------------------------------------------------------
WITH search_results AS (
    SELECT PARSE_JSON(
        SYSTEM$CORTEX_SEARCH_QUERY(
            'DB_TEAM_HNP.BRONZE.BRONZE_SEARCH',
            '{"query": "pain relief headache fever", "limit": 10}'
        )
    ) AS result
)
SELECT
    f.value:MEDICINE_NAME::STRING AS medicine_name,
    f.value:"@scores":cosine_similarity::FLOAT AS relevance_score
FROM search_results,
LATERAL FLATTEN(input => result:results) f
ORDER BY relevance_score DESC;

-- ----------------------------------------------------------------------------
-- Search 3: diabetes treatment medication
-- ----------------------------------------------------------------------------
WITH search_results AS (
    SELECT PARSE_JSON(
        SYSTEM$CORTEX_SEARCH_QUERY(
            'DB_TEAM_HNP.BRONZE.BRONZE_SEARCH',
            '{"query": "diabetes treatment medication", "limit": 10}'
        )
    ) AS result
)
SELECT
    f.value:MEDICINE_NAME::STRING AS medicine_name,
    f.value:"@scores":cosine_similarity::FLOAT AS relevance_score
FROM search_results,
LATERAL FLATTEN(input => result:results) f
ORDER BY relevance_score DESC;
