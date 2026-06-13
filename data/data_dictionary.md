# Data Dictionary

The warehouse follows a **medallion architecture**: raw data lands in **Bronze**, is
cleaned and dimensionally modeled in **Silver**, and is rolled up into business-ready
tables in **Gold**.

---

## Bronze layer (raw)

### `BRONZE.DRUGDATABASE_RAW`
The source CSV loaded verbatim (one row per medicine), plus two AI columns added later.

| Column | Type | Description |
|---|---|---|
| `MEDICINE_NAME` | VARCHAR | Brand/product name of the medicine |
| `COMPOSITION` | VARCHAR | Active ingredient(s) with dosage, e.g. `Azithromycin (500mg)` |
| `USES` | VARCHAR | Free-text list of therapeutic uses |
| `SIDE_EFFECTS` | VARCHAR | Free-text list of side effects |
| `IMAGE_URL` | VARCHAR | Product image URL |
| `MANUFACTURER` | VARCHAR | Pharmaceutical company |
| `EXCELLENT_REVIEW_PERCENTAGE` | NUMBER | % of reviews rated excellent |
| `AVERAGE_REVIEW_PERCENTAGE` | NUMBER | % of reviews rated average |
| `POOR_REVIEW_PERCENTAGE` | NUMBER | % of reviews rated poor |
| `AI_RECOMMENDATION` | VARCHAR | LLM-generated prescribing note (Cortex `COMPLETE`, first 10 rows) |
| `AI_SUMMARY` | VARCHAR | LLM-generated one-line summary (Cortex `SUMMARIZE`, first 10 rows) |

---

## Silver layer (cleaned & modeled)

### Reference / dimension tables
| Table | Key | Columns | Notes |
|---|---|---|---|
| `SILVER.DRUGDATABASE_MEDICINE_REF` | `MEDICINE_ID` | `MEDICINE_ID`, `MEDICINE_NAME` | One row per distinct medicine; surrogate key via `ROW_NUMBER()` |
| `SILVER.DRUGDATABASE_MANUFACTURER_REF` | `MANUFACTURER_ID` | `MANUFACTURER_ID`, `MANUFACTURER` | One row per distinct manufacturer |

### Child / bridge tables (keyed by `MEDICINE_ID`)
| Table | Columns | Description |
|---|---|---|
| `SILVER.DRUGDATABASE_MANUFACTURER` | `MEDICINE_ID`, `MANUFACTURER_ID` | Links each medicine to its manufacturer |
| `SILVER.DRUGDATABASE_IMAGEURL` | `MEDICINE_ID`, `IMAGE_URL` | Product image per medicine |
| `SILVER.DRUGDATABASE_REVIEWS` | `MEDICINE_ID`, `EXCELLENT_REVIEW_PERCENTAGE`, `AVERAGE_REVIEW_PERCENTAGE`, `POOR_REVIEW_PERCENTAGE` | Review metrics per medicine |
| `SILVER.DRUGDATABASE_COMPOSITION` | `MEDICINE_ID`, `INGREDIENT_NAME`, `DOSAGE` | One row per ingredient (split from `COMPOSITION`) |
| `SILVER.DRUGDATABASE_USES` | `MEDICINE_ID`, `USES` | One row per parsed use |
| `SILVER.DRUGDATABASE_SIDEEFFECTS` | `MEDICINE_ID`, `SIDE_EFFECTS` | One row per parsed side effect |

The `COMPOSITION`, `USES`, and `SIDE_EFFECTS` tables are produced by multi-step SQL text
cleaning: fixing missing spaces, removing parentheticals, splitting run-together
capitalized phrases, and dropping fragments (see
[`code/01_silver_layer.sql`](../code/01_silver_layer.sql)).

---

## Gold layer (business-ready dynamic tables)

Each is a Snowflake **dynamic table** (`TARGET_LAG = '1 HOUR'`) that auto-refreshes from
Silver.

### `GOLD.DM_MANUFACTURER_PERFORMANCE` — Use Case 1
One row per manufacturer. Key fields: `TOTAL_MEDICINES`, `AVG_EXCELLENT_REVIEW_PCT`,
`AVG_AVERAGE_REVIEW_PCT`, `AVG_POOR_REVIEW_PCT`, `OVERALL_QUALITY_SCORE`,
`HIGH_PERFORMING_MEDICINE_COUNT`, `LOW_PERFORMING_MEDICINE_COUNT`.

### `GOLD.DM_TOP_MEDICINES` — Use Case 2
One row per medicine. Key fields: `EXCELLENT_REVIEW_PERCENTAGE`, `OVERALL_QUALITY_SCORE`,
`SATISFACTION_SCORE`, `INGREDIENT_COUNT`, `USE_CASE_COUNT`, `SIDE_EFFECT_COUNT`,
`PERFORMANCE_CATEGORY`, `OVERALL_RANK`.

### `GOLD.DM_INGREDIENT_ANALYSIS` — Use Case 3
One row per (ingredient, dosage). Key fields: `MEDICINE_COUNT`, `AVG_EXCELLENT_REVIEW_PCT`,
`INGREDIENT_QUALITY_SCORE`, `BEST_MEDICINE`, `HIGH_PERFORMING_COUNT`,
`MOST_COMMON_MANUFACTURER`, `POPULARITY_RANK`.

**Quality score convention (0–1 scale):**
`(avg_excellent × 1.0 + avg_average × 0.5 + avg_poor × 0.0) / 100`
