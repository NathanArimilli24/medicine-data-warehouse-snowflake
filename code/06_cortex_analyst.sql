-- ============================================================================
-- 06_cortex_analyst.sql
-- Natural-language business questions answered with Cortex AI functions.
--
-- Three example business questions, each answered by combining structured
-- review data with an LLM (CORTEX.COMPLETE) or sentiment scoring
-- (CORTEX.SENTIMENT) over the descriptive columns:
--
--   Q1: Which medicines should we recommend for bacterial infections?
--   Q2: How do patients perceive different treatment purposes (sentiment)?
--   Q3: What are the safest medicines in our database (risk assessment)?
--
-- Dialect: Snowflake SQL (Cortex).
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE DATABASE DB_TEAM_HNP;
USE SCHEMA SILVER;
USE WAREHOUSE ANIMAL_TASK_WH;

-- ----------------------------------------------------------------------------
-- Q1: Recommend medicines for bacterial infections
-- Business value: clinical decision support, patient safety
-- ----------------------------------------------------------------------------
SELECT
    MEDICINE_NAME,
    MANUFACTURER,
    EXCELLENT_REVIEW_PERCENTAGE,
    SNOWFLAKE.CORTEX.COMPLETE(
        'llama3-8b',
        CONCAT(
            'Based on this data, should doctors prescribe this for bacterial infections?\n',
            'Medicine: ', MEDICINE_NAME, '\n',
            'Uses: ', USES, '\n',
            'Side Effects: ', SIDE_EFFECTS, '\n',
            'Patient Rating: ', EXCELLENT_REVIEW_PERCENTAGE, '%\n\n',
            'Answer: YES or NO, then give 1 sentence explaining why.'
        )
    ) AS prescription_recommendation
FROM BRONZE.DRUGDATABASE_RAW
WHERE LOWER(USES) LIKE '%bacterial%'
ORDER BY EXCELLENT_REVIEW_PERCENTAGE DESC
LIMIT 10;

-- ----------------------------------------------------------------------------
-- Q2: Patient sentiment toward treatment purposes
-- Business value: marketing insight, brand positioning
-- ----------------------------------------------------------------------------
SELECT
    MEDICINE_NAME,
    USES,
    SNOWFLAKE.CORTEX.SENTIMENT(USES) AS use_sentiment_score,
    CASE
        WHEN SNOWFLAKE.CORTEX.SENTIMENT(USES) >  0.5 THEN 'Positive'
        WHEN SNOWFLAKE.CORTEX.SENTIMENT(USES) > -0.5 THEN 'Neutral'
        ELSE 'Negative'
    END AS sentiment_rating,
    EXCELLENT_REVIEW_PERCENTAGE
FROM BRONZE.DRUGDATABASE_RAW
ORDER BY use_sentiment_score DESC
LIMIT 20;

-- ----------------------------------------------------------------------------
-- Q3: Safest medicines (risk assessment)
-- Business value: risk management, insurance optimization, patient safety
-- ----------------------------------------------------------------------------
SELECT
    MEDICINE_NAME,
    MANUFACTURER,
    SIDE_EFFECTS,
    EXCELLENT_REVIEW_PERCENTAGE,
    POOR_REVIEW_PERCENTAGE,
    SNOWFLAKE.CORTEX.COMPLETE(
        'llama3-8b',
        CONCAT(
            'Assess the safety profile:\n',
            'Medicine: ', MEDICINE_NAME, '\n',
            'Side Effects: ', SIDE_EFFECTS, '\n',
            'Excellent Reviews: ', EXCELLENT_REVIEW_PERCENTAGE, '%\n',
            'Poor Reviews: ', POOR_REVIEW_PERCENTAGE, '%\n\n',
            'Rate safety as: VERY SAFE, SAFE, MODERATE RISK, or HIGH RISK. ',
            'Explain in 1 sentence.'
        )
    ) AS safety_rating
FROM BRONZE.DRUGDATABASE_RAW
WHERE EXCELLENT_REVIEW_PERCENTAGE >= 50
ORDER BY POOR_REVIEW_PERCENTAGE ASC
LIMIT 15;
