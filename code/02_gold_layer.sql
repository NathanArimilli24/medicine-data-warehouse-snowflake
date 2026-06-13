-- ============================================================================
-- 02_gold_layer.sql
-- Gold layer: business-ready dynamic tables answering three reporting use cases.
--
-- Each table is a Snowflake DYNAMIC TABLE that auto-refreshes (TARGET_LAG = 1h)
-- from the Silver layer, so downstream dashboards always read current data.
--
--   Use Case 1  -> DM_MANUFACTURER_PERFORMANCE : which manufacturers produce
--                  the highest-quality medicines based on customer reviews?
--   Use Case 2  -> DM_TOP_MEDICINES            : which specific medicines deliver
--                  the best customer satisfaction and should be promoted?
--   Use Case 3  -> DM_INGREDIENT_ANALYSIS      : which active ingredients are most
--                  common, and how do medicines with them perform?
--
-- Quality score convention (0-1 scale):
--   (avg_excellent * 1.0 + avg_average * 0.5 + avg_poor * 0.0) / 100
--
-- Dialect: Snowflake SQL.
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE WAREHOUSE ANIMAL_TASK_WH;
USE DATABASE DB_TEAM_HNP;
USE SCHEMA GOLD;

-- ============================================================================
-- USE CASE 1: Manufacturer Performance Summary
-- ============================================================================
CREATE OR REPLACE DYNAMIC TABLE GOLD.DM_MANUFACTURER_PERFORMANCE
TARGET_LAG = '1 HOUR'
WAREHOUSE = ANIMAL_TASK_WH
AS
SELECT
    mfr.MANUFACTURER,
    COUNT(DISTINCT m.MEDICINE_ID) AS TOTAL_MEDICINES,
    ROUND(AVG(r.EXCELLENT_REVIEW_PERCENTAGE), 2) AS AVG_EXCELLENT_REVIEW_PCT,
    ROUND(AVG(r.AVERAGE_REVIEW_PERCENTAGE), 2)   AS AVG_AVERAGE_REVIEW_PCT,
    ROUND(AVG(r.POOR_REVIEW_PERCENTAGE), 2)      AS AVG_POOR_REVIEW_PCT,
    ROUND(MAX(r.EXCELLENT_REVIEW_PERCENTAGE), 2) AS MAX_EXCELLENT_REVIEW_PCT,
    ROUND(MIN(r.EXCELLENT_REVIEW_PERCENTAGE), 2) AS MIN_EXCELLENT_REVIEW_PCT,
    -- Overall weighted quality score (Excellent=1, Average=0.5, Poor=0)
    ROUND(
        (AVG(r.EXCELLENT_REVIEW_PERCENTAGE) * 1.0 +
         AVG(r.AVERAGE_REVIEW_PERCENTAGE)   * 0.5 +
         AVG(r.POOR_REVIEW_PERCENTAGE)      * 0.0) / 100,
        4
    ) AS OVERALL_QUALITY_SCORE,
    -- Medicines with a strong excellent-review share
    COUNT_IF(r.EXCELLENT_REVIEW_PERCENTAGE > 40) AS HIGH_PERFORMING_MEDICINE_COUNT,
    -- Medicines with a concerning poor-review share
    COUNT_IF(r.POOR_REVIEW_PERCENTAGE > 30)      AS LOW_PERFORMING_MEDICINE_COUNT
FROM SILVER.DRUGDATABASE_MANUFACTURER m
JOIN SILVER.DRUGDATABASE_MANUFACTURER_REF mfr
    ON m.MANUFACTURER_ID = mfr.MANUFACTURER_ID
JOIN SILVER.DRUGDATABASE_REVIEWS r
    ON m.MEDICINE_ID = r.MEDICINE_ID
GROUP BY mfr.MANUFACTURER
ORDER BY AVG_EXCELLENT_REVIEW_PCT DESC;

-- ============================================================================
-- USE CASE 2: Top-Performing Medicines
-- ============================================================================
CREATE OR REPLACE DYNAMIC TABLE GOLD.DM_TOP_MEDICINES
TARGET_LAG = '1 HOUR'
WAREHOUSE = ANIMAL_TASK_WH
AS
SELECT
    med.MEDICINE_NAME,
    mfr.MANUFACTURER,
    r.EXCELLENT_REVIEW_PERCENTAGE,
    r.AVERAGE_REVIEW_PERCENTAGE,
    r.POOR_REVIEW_PERCENTAGE,
    -- Overall weighted quality score
    ROUND(
        (r.EXCELLENT_REVIEW_PERCENTAGE * 1.0 +
         r.AVERAGE_REVIEW_PERCENTAGE   * 0.5) / 100,
        4
    ) AS OVERALL_QUALITY_SCORE,
    -- Simple satisfaction score (Excellent minus Poor)
    (r.EXCELLENT_REVIEW_PERCENTAGE - r.POOR_REVIEW_PERCENTAGE) AS SATISFACTION_SCORE,
    -- Number of distinct active ingredients
    (SELECT COUNT(DISTINCT INGREDIENT_NAME)
     FROM SILVER.DRUGDATABASE_COMPOSITION c
     WHERE c.MEDICINE_ID = med.MEDICINE_ID) AS INGREDIENT_COUNT,
    -- Number of listed uses
    (SELECT COUNT(*)
     FROM SILVER.DRUGDATABASE_USES u
     WHERE u.MEDICINE_ID = med.MEDICINE_ID) AS USE_CASE_COUNT,
    -- Number of listed side effects
    (SELECT COUNT(*)
     FROM SILVER.DRUGDATABASE_SIDEEFFECTS s
     WHERE s.MEDICINE_ID = med.MEDICINE_ID) AS SIDE_EFFECT_COUNT,
    img.IMAGE_URL,
    -- Performance category for at-a-glance grouping
    CASE
        WHEN r.EXCELLENT_REVIEW_PERCENTAGE >= 50 THEN 'Excellent Performer'
        WHEN r.EXCELLENT_REVIEW_PERCENTAGE >= 35 THEN 'Good Performer'
        WHEN r.EXCELLENT_REVIEW_PERCENTAGE >= 20 THEN 'Average Performer'
        ELSE 'Below Average'
    END AS PERFORMANCE_CATEGORY,
    -- Rank across all medicines by excellent-review share
    RANK() OVER (ORDER BY r.EXCELLENT_REVIEW_PERCENTAGE DESC) AS OVERALL_RANK
FROM SILVER.DRUGDATABASE_MEDICINE_REF med
JOIN SILVER.DRUGDATABASE_REVIEWS r
    ON med.MEDICINE_ID = r.MEDICINE_ID
JOIN SILVER.DRUGDATABASE_MANUFACTURER m
    ON med.MEDICINE_ID = m.MEDICINE_ID
JOIN SILVER.DRUGDATABASE_MANUFACTURER_REF mfr
    ON m.MANUFACTURER_ID = mfr.MANUFACTURER_ID
LEFT JOIN SILVER.DRUGDATABASE_IMAGEURL img
    ON med.MEDICINE_ID = img.MEDICINE_ID
ORDER BY OVERALL_QUALITY_SCORE DESC;

-- ============================================================================
-- USE CASE 3: Ingredient Performance Analysis
-- ============================================================================
CREATE OR REPLACE DYNAMIC TABLE GOLD.DM_INGREDIENT_ANALYSIS
TARGET_LAG = '1 HOUR'
WAREHOUSE = ANIMAL_TASK_WH
AS
SELECT
    c.INGREDIENT_NAME,
    c.DOSAGE,
    COUNT(DISTINCT c.MEDICINE_ID) AS MEDICINE_COUNT,
    -- Average reviews across medicines containing this ingredient
    ROUND(AVG(r.EXCELLENT_REVIEW_PERCENTAGE), 2) AS AVG_EXCELLENT_REVIEW_PCT,
    ROUND(AVG(r.AVERAGE_REVIEW_PERCENTAGE), 2)   AS AVG_AVERAGE_REVIEW_PCT,
    ROUND(AVG(r.POOR_REVIEW_PERCENTAGE), 2)      AS AVG_POOR_REVIEW_PCT,
    -- Weighted quality score for this ingredient
    ROUND(
        (AVG(r.EXCELLENT_REVIEW_PERCENTAGE) * 1.0 +
         AVG(r.AVERAGE_REVIEW_PERCENTAGE)   * 0.5) / 100,
        4
    ) AS INGREDIENT_QUALITY_SCORE,
    -- Best-performing medicine that contains this ingredient
    MAX_BY(med.MEDICINE_NAME, r.EXCELLENT_REVIEW_PERCENTAGE) AS BEST_MEDICINE,
    MAX(r.EXCELLENT_REVIEW_PERCENTAGE) AS BEST_MEDICINE_REVIEW_PCT,
    -- High-performing medicines containing this ingredient
    COUNT_IF(r.EXCELLENT_REVIEW_PERCENTAGE > 40) AS HIGH_PERFORMING_COUNT,
    -- Most common manufacturer using this ingredient
    MODE(mfr.MANUFACTURER) AS MOST_COMMON_MANUFACTURER,
    -- Popularity rank by number of medicines
    RANK() OVER (ORDER BY COUNT(DISTINCT c.MEDICINE_ID) DESC) AS POPULARITY_RANK
FROM SILVER.DRUGDATABASE_COMPOSITION c
JOIN SILVER.DRUGDATABASE_REVIEWS r
    ON c.MEDICINE_ID = r.MEDICINE_ID
JOIN SILVER.DRUGDATABASE_MANUFACTURER m
    ON c.MEDICINE_ID = m.MEDICINE_ID
JOIN SILVER.DRUGDATABASE_MANUFACTURER_REF mfr
    ON m.MANUFACTURER_ID = mfr.MANUFACTURER_ID
JOIN SILVER.DRUGDATABASE_MEDICINE_REF med
    ON c.MEDICINE_ID = med.MEDICINE_ID
GROUP BY c.INGREDIENT_NAME, c.DOSAGE
ORDER BY MEDICINE_COUNT DESC;
