# Medicine Data Warehouse — Snowflake Medallion Architecture

A cloud data-warehouse project that turns a raw catalog of ~11,800 medicines into
business-ready analytics. Built end to end in **Snowflake** using a **Bronze → Silver →
Gold medallion architecture**, with a Streamlit dashboard, incremental loading, and
Snowflake Cortex AI features (LLM completions, summarization, sentiment, semantic search).

> MIS 381N — Information Management · M.S. Business Analytics, McCombs School of Business,
> The University of Texas at Austin · Team HNP: Nathan Arimilli, Humphrey Hui, Pranit Yadav

![Medallion architecture](output/medallion_architecture.png)

---

## The problem

The source data is a single flat table of medicines where the most useful fields —
composition, uses, and side effects — are crammed into messy free-text strings (missing
spaces, parenthetical dosages, run-together capitalized phrases). In that shape you can't
reliably answer questions like *"which manufacturers are best?"* or *"which active
ingredients are most common and how do they perform?"*

The goal: model this into a clean warehouse and deliver three business reports on top of it.

## The approach

| Layer | What it holds | Built by |
|---|---|---|
| **Bronze** | Raw CSV loaded verbatim (~11,825 rows), plus two AI columns | [`00_bronze_setup.sql`](code/00_bronze_setup.sql), [`04_ai_sql.sql`](code/04_ai_sql.sql) |
| **Silver** | Dimension + child tables; free text parsed into tidy one-value-per-row tables | [`01_silver_layer.sql`](code/01_silver_layer.sql) |
| **Gold** | 3 auto-refreshing dynamic tables, one per business question | [`02_gold_layer.sql`](code/02_gold_layer.sql) |

The Silver layer is the core of the work: multi-step SQL (regex, `LATERAL FLATTEN`, array
aggregation) splits `Composition`, `Uses`, and `Side_Effects` into normalized tables keyed
by a surrogate `Medicine_ID`. See [`data/data_dictionary.md`](data/data_dictionary.md) for
the full schema.

On top of the warehouse:
- **Streamlit dashboard** ([`streamlit_app.py`](code/streamlit_app.py)) — 3 interactive
  visualizations reading the Gold dynamic tables.
- **Incremental load** ([`03_incremental_load.sql`](code/03_incremental_load.sql)) —
  simulates new incoming data and propagates it through all three layers.
- **Cortex AI** — AI SQL columns ([`04_ai_sql.sql`](code/04_ai_sql.sql)), a Cortex Search
  service ([`05_cortex_search.sql`](code/05_cortex_search.sql)), and natural-language
  analytical queries ([`06_cortex_analyst.sql`](code/06_cortex_analyst.sql)).

## Results

The three Gold tables answer the three business questions:

| Business question | Gold table | Headline finding |
|---|---|---|
| Which manufacturers produce the highest-quality medicines? | `DM_MANUFACTURER_PERFORMANCE` | Among manufacturers with ≥5 medicines, **Tidal Laboratories Pvt Ltd** ranks highest (overall quality score **0.712**) |
| Which medicines deliver the best customer satisfaction? | `DM_TOP_MEDICINES` | A leaderboard of medicines with the highest excellent-review share; the top tier reaches **100% excellent reviews** (quality score 1.0000) |
| Which active ingredients are most common, and how do they perform? | `DM_INGREDIENT_ANALYSIS` | **Metformin** is the most-used active ingredient; ingredients in the top 30 appear in **~142 medicines** on average |

**Incremental load — before → after** (loading 3 simulated new rows, one from a new
manufacturer, `GlaxoSmithKline Pharmaceuticals Ltd`):

| Check | Before | After |
|---|---|---|
| Bronze raw rows | 11,825 | 11,828 |
| Silver distinct medicines | 11,498 | 11,501 |
| Gold medicines for the new GSK manufacturer | 0 | 1 |

The full slide deck with dashboard screenshots is in
[`report/`](report/Information%20Management%20Group%20Project.pdf).

## Repository structure

```
.
├── code/
│   ├── 00_bronze_setup.sql        # schemas + raw table + CSV load
│   ├── 01_silver_layer.sql        # dimensional model + text cleaning
│   ├── 02_gold_layer.sql          # 3 business dynamic tables
│   ├── 03_incremental_load.sql    # simulate + propagate new data
│   ├── 04_ai_sql.sql              # Cortex COMPLETE / SUMMARIZE columns
│   ├── 05_cortex_search.sql       # Cortex Search service + 3 searches
│   ├── 06_cortex_analyst.sql      # 3 natural-language business queries
│   ├── streamlit_app.py           # 3-visualization Gold dashboard
│   └── Final Code Compilation.ipynb   # original combined worksheet
├── data/
│   ├── sample_incremental_load.csv    # 3 simulated new rows
│   ├── data_dictionary.md             # full Bronze/Silver/Gold schema
│   └── README.md                      # source dataset + how to get full data
├── output/
│   └── medallion_architecture.png     # warehouse schema diagram
├── report/
│   ├── Information Management Group Project.pdf   # presentation = report
│   └── Group Project Guidelines.pdf              # assignment prompt
└── README.md
```

## How to reproduce

This project runs entirely inside **Snowflake** (it uses Snowflake-specific features —
dynamic tables, `LATERAL FLATTEN`, and the Cortex AI functions — so the SQL cannot run on a
local database).

1. **Get the data.** Download `Medicine_Details.csv` from the Kaggle
   [11000 Medicine details](https://www.kaggle.com/datasets/singhnavjot2062001/11000-medicine-details)
   dataset.
2. **Set up Snowflake.** Use a role, database, and warehouse you own, and update the
   `USE ROLE / DATABASE / WAREHOUSE` headers at the top of each script (they currently
   reference the class environment `ROLE_TEAM_HNP` / `DB_TEAM_HNP` / `ANIMAL_TASK_WH`).
3. **Run the scripts in order:** `00_bronze_setup` → `01_silver_layer` → `02_gold_layer` →
   `03_incremental_load` → `04_ai_sql` → `05_cortex_search` → `06_cortex_analyst`.
4. **Dashboard.** Deploy `streamlit_app.py` as a Streamlit-in-Snowflake app
   (requires `streamlit`, `pandas`, `plotly`, `snowflake-snowpark-python`, all available in
   the Snowsight Streamlit environment).

## Honest caveats

- **The quality scores are unweighted by review volume.** A medicine with 100% excellent
  reviews scores the same whether it has thousands of reviews or only a handful, which is
  why several entries tie at a perfect score. The rankings are best read as a starting
  point, not a definitive verdict — a production version would weight by review count or
  apply a minimum-review threshold.
- **The AI columns and Cortex outputs are illustrative**, generated by an 8B-parameter LLM
  on a small sample (first 10 medicines), and are not clinically validated.
- **The source data is product/marketing information** (Indian OTC and prescription
  listings), not clinical trial data, so findings describe customer-review patterns rather
  than medical efficacy.
