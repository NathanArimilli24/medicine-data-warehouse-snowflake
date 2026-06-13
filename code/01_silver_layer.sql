-- ============================================================================
-- 01_silver_layer.sql
-- Silver layer: clean, normalize, and dimensionally model the raw Bronze data.
--
-- The Bronze table stores several free-text columns (Composition, Uses,
-- Side_Effects) that pack multiple values into one string with inconsistent
-- formatting (missing spaces, parenthetical notes, run-together capitalized
-- phrases). This script:
--   1. Builds dimension/reference tables for Medicine and Manufacturer.
--   2. Builds child tables keyed by Medicine_ID (Image URL, Manufacturer link,
--      Reviews).
--   3. Parses and normalizes Composition, Uses, and Side_Effects into tidy,
--      one-value-per-row tables.
--
-- Dialect: Snowflake SQL.
-- ============================================================================

USE ROLE ROLE_TEAM_HNP;
USE DATABASE DB_TEAM_HNP;
USE SCHEMA BRONZE;
USE WAREHOUSE ANIMAL_TASK_WH;

-- ============================================================================
-- REFERENCE / DIMENSION TABLES
-- ============================================================================

-- Medicine reference table with an auto-incrementing surrogate key.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Medicine_Ref AS
SELECT
    ROW_NUMBER() OVER (ORDER BY Medicine_Name) AS Medicine_ID,
    Medicine_Name
FROM (
    SELECT DISTINCT Medicine_Name
    FROM Bronze.DrugDatabase_Raw
)
ORDER BY Medicine_ID;

-- Manufacturer reference table with an auto-incrementing surrogate key.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Manufacturer_Ref AS
SELECT
    ROW_NUMBER() OVER (ORDER BY Manufacturer) AS Manufacturer_ID,
    Manufacturer
FROM (
    SELECT DISTINCT Manufacturer
    FROM Bronze.DrugDatabase_Raw
    WHERE Manufacturer IS NOT NULL
)
ORDER BY Manufacturer_ID;

-- ============================================================================
-- CHILD TABLES (keyed by Medicine_ID)
-- ============================================================================

-- Image URL per medicine.
CREATE OR REPLACE TABLE Silver.DrugDatabase_ImageURL AS
SELECT
    m.Medicine_ID,
    r.Image_URL
FROM Bronze.DrugDatabase_Raw r
JOIN Silver.DrugDatabase_Medicine_Ref m ON r.Medicine_Name = m.Medicine_Name
ORDER BY m.Medicine_ID;

-- Bridge table linking each medicine to its manufacturer.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Manufacturer AS
SELECT
    m.Medicine_ID,
    mf.Manufacturer_ID
FROM Bronze.DrugDatabase_Raw r
JOIN Silver.DrugDatabase_Medicine_Ref m      ON r.Medicine_Name = m.Medicine_Name
JOIN Silver.DrugDatabase_Manufacturer_Ref mf ON r.Manufacturer = mf.Manufacturer
ORDER BY m.Medicine_ID;

-- Review percentages per medicine (the fact-style metrics).
CREATE OR REPLACE TABLE Silver.DrugDatabase_Reviews AS
SELECT
    m.Medicine_ID,
    r.Excellent_Review_Percentage,
    r.Average_Review_Percentage,
    r.Poor_Review_Percentage
FROM Bronze.DrugDatabase_Raw r
JOIN Silver.DrugDatabase_Medicine_Ref m ON r.Medicine_Name = m.Medicine_Name
ORDER BY m.Medicine_ID;

-- ============================================================================
-- COMPOSITION: split "Ingredient (Dosage) + Ingredient (Dosage)" into rows
-- ============================================================================

-- Step 1: one row per medicine, raw composition string.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Composition AS
SELECT
    m.Medicine_ID,
    r.Composition
FROM Bronze.DrugDatabase_Raw r
JOIN Silver.DrugDatabase_Medicine_Ref m ON r.Medicine_Name = m.Medicine_Name
ORDER BY m.Medicine_ID;

-- Step 2: split on "+", then separate ingredient name from its parenthetical dosage.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Composition AS
WITH cleaned_composition AS (
    SELECT
        Medicine_ID,
        TRIM(Composition) AS composition_trimmed
    FROM Silver.DrugDatabase_Composition
),
split_ingredients AS (
    SELECT
        Medicine_ID,
        TRIM(value) AS ingredient_with_dosage
    FROM cleaned_composition,
    LATERAL FLATTEN(input => SPLIT(composition_trimmed, '+'))
),
parsed_ingredients AS (
    SELECT
        Medicine_ID,
        TRIM(REGEXP_SUBSTR(ingredient_with_dosage, '^[^(]+')) AS Ingredient_Name,
        TRIM(REGEXP_REPLACE(REGEXP_SUBSTR(ingredient_with_dosage, '\\([^)]+\\)'), '[()]', '')) AS Dosage
    FROM split_ingredients
    WHERE ingredient_with_dosage IS NOT NULL
        AND TRIM(ingredient_with_dosage) != ''
)
SELECT
    Medicine_ID,
    Ingredient_Name,
    Dosage
FROM parsed_ingredients
WHERE Ingredient_Name IS NOT NULL
    AND Ingredient_Name != ''
ORDER BY Medicine_ID, Ingredient_Name;

-- ============================================================================
-- USES: parse free text into one use per row
-- Strategy: fix missing spaces, pull out structured "<Action> of ..." phrases,
-- split the remainder on capital-letter boundaries, then clean up fragments.
-- ============================================================================

-- Step 1: one row per medicine, raw uses string.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Uses AS
SELECT
    m.Medicine_ID,
    r.Uses
FROM Bronze.DrugDatabase_Raw r
JOIN Silver.DrugDatabase_Medicine_Ref m ON r.Medicine_Name = m.Medicine_Name
ORDER BY m.Medicine_ID;

-- Step 2: normalize in place.
CREATE OR REPLACE TABLE Silver.DrugDatabase_Uses AS
WITH cleaned_uses AS (
    SELECT
        Medicine_ID,
        TRIM(Uses) AS uses_trimmed
    FROM Silver.DrugDatabase_Uses
),
parentheses_removed AS (
    SELECT
        Medicine_ID,
        REGEXP_REPLACE(uses_trimmed, '\\([^)]*\\)', ' ') AS uses_no_parens
    FROM cleaned_uses
),
spacing_fixed AS (
    SELECT
        Medicine_ID,
        REGEXP_REPLACE(uses_no_parens, '([a-z])([A-Z])', '\\1 \\2') AS uses_with_spaces
    FROM parentheses_removed
),
structured_extracted AS (
    SELECT
        Medicine_ID,
        uses_with_spaces,
        REGEXP_SUBSTR_ALL(
            uses_with_spaces,
            '(Treatment|Prevention|Management|Relief|Control|Reduction|Cure) of [^A-Z]*'
        ) AS structured_phrases,
        REGEXP_REPLACE(
            uses_with_spaces,
            '(Treatment|Prevention|Management|Relief|Control|Reduction|Cure) of [^A-Z]*',
            ''
        ) AS remaining_text
    FROM spacing_fixed
),
remaining_split AS (
    SELECT
        Medicine_ID,
        structured_phrases,
        SPLIT(TRIM(remaining_text), ' ') AS remaining_words
    FROM structured_extracted
),
grouped_words AS (
    SELECT
        Medicine_ID,
        structured_phrases,
        ARRAY_AGG(
            CASE
                WHEN value RLIKE '^[A-Z].*' THEN '|||' || value
                ELSE value
            END
        ) WITHIN GROUP (ORDER BY index) AS word_markers
    FROM remaining_split,
    LATERAL FLATTEN(input => remaining_words)
    GROUP BY Medicine_ID, structured_phrases
),
rejoined AS (
    SELECT
        Medicine_ID,
        structured_phrases,
        SPLIT(ARRAY_TO_STRING(word_markers, ' '), '|||') AS split_phrases
    FROM grouped_words
),
all_phrases AS (
    SELECT
        Medicine_ID,
        ARRAY_CAT(
            COALESCE(structured_phrases, ARRAY_CONSTRUCT()),
            COALESCE(split_phrases, ARRAY_CONSTRUCT())
        ) AS use_array
    FROM rejoined
),
flattened AS (
    SELECT
        Medicine_ID,
        TRIM(value) AS use_item
    FROM all_phrases,
    LATERAL FLATTEN(input => use_array)
    WHERE value IS NOT NULL
),
cleaned AS (
    SELECT
        Medicine_ID,
        use_item
    FROM flattened
    WHERE LENGTH(use_item) > 3
        AND use_item NOT RLIKE '^(Treatment|Prevention|Management|Relief|Control|Reduction|Cure) of$'
        AND use_item != ''
        AND TRIM(use_item) != ''
)
SELECT DISTINCT
    Medicine_ID,
    use_item AS Uses
FROM cleaned
ORDER BY Medicine_ID, Uses;

-- ============================================================================
-- SIDE_EFFECTS: parse free text into one side effect per row
-- Strategy: fix missing spaces, split on capital-letter boundaries, clean up.
-- ============================================================================

-- Step 1: one row per medicine, raw side-effects string.
CREATE OR REPLACE TABLE Silver.DrugDatabase_SideEffects AS
SELECT
    m.Medicine_ID,
    r.Side_Effects
FROM Bronze.DrugDatabase_Raw r
JOIN Silver.DrugDatabase_Medicine_Ref m ON r.Medicine_Name = m.Medicine_Name
ORDER BY m.Medicine_ID;

-- Step 2: normalize in place.
CREATE OR REPLACE TABLE Silver.DrugDatabase_SideEffects AS
WITH cleaned_side_effects AS (
    SELECT
        Medicine_ID,
        TRIM(Side_Effects) AS side_effects_trimmed
    FROM Silver.DrugDatabase_SideEffects
),
parentheses_removed AS (
    SELECT
        Medicine_ID,
        REGEXP_REPLACE(side_effects_trimmed, '\\([^)]*\\)', ' ') AS side_effects_no_parens
    FROM cleaned_side_effects
),
spacing_fixed AS (
    SELECT
        Medicine_ID,
        REGEXP_REPLACE(side_effects_no_parens, '([a-z])([A-Z])', '\\1 \\2') AS side_effects_with_spaces
    FROM parentheses_removed
),
words_split AS (
    SELECT
        Medicine_ID,
        SPLIT(side_effects_with_spaces, ' ') AS words
    FROM spacing_fixed
),
grouped_words AS (
    SELECT
        Medicine_ID,
        ARRAY_AGG(
            CASE
                WHEN value RLIKE '^[A-Z].*' THEN '|||' || value
                ELSE value
            END
        ) WITHIN GROUP (ORDER BY index) AS word_markers
    FROM words_split,
    LATERAL FLATTEN(input => words)
    GROUP BY Medicine_ID
),
rejoined AS (
    SELECT
        Medicine_ID,
        SPLIT(ARRAY_TO_STRING(word_markers, ' '), '|||') AS side_effect_phrases
    FROM grouped_words
),
flattened AS (
    SELECT
        Medicine_ID,
        TRIM(value) AS side_effect_item
    FROM rejoined,
    LATERAL FLATTEN(input => side_effect_phrases)
    WHERE value IS NOT NULL
),
cleaned AS (
    SELECT
        Medicine_ID,
        side_effect_item
    FROM flattened
    WHERE LENGTH(side_effect_item) > 2
        AND side_effect_item != ''
        AND TRIM(side_effect_item) != ''
)
SELECT DISTINCT
    Medicine_ID,
    side_effect_item AS Side_Effects
FROM cleaned
ORDER BY Medicine_ID, Side_Effects;
