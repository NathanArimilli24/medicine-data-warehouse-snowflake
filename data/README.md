# Data

## Source dataset (full data — not committed)

The project is built on the public **"11000 Medicine details"** dataset from Kaggle:
https://www.kaggle.com/datasets/singhnavjot2062001/11000-medicine-details

- **~11,825 rows, 9 columns** of Indian over-the-counter and prescription medicines.
- Compiled from publicly listed product pages (1mg). It contains product/marketing
  information only — no patient data or personally identifiable information.

The raw CSV (~3.2 MB) is **not committed** to keep the repo light and avoid
redistributing the dataset. To reproduce the project, download `Medicine_Details.csv`
from the Kaggle link above and load it into the Bronze layer with
[`code/00_bronze_setup.sql`](../code/00_bronze_setup.sql).

See [`data_dictionary.md`](data_dictionary.md) for the column definitions and the full
warehouse schema (Bronze / Silver / Gold tables).

## `sample_incremental_load.csv`

A small, hand-built file in the **same 9-column format** as the source, used to
demonstrate the incremental-load pipeline (assignment task: "simulate new incoming
data"). It contains **3 simulated new medicines**, one manufactured by
`GlaxoSmithKline Pharmaceuticals Ltd`.

> Note: this manufacturer string is intentionally spelled `GlaxoSmithKline` (no space),
> which is distinct from the existing `Glaxo SmithKline Pharmaceuticals Ltd` in the source
> data. That is what makes the new GSK medicine appear as a brand-new manufacturer row in
> the Gold layer after the load (count goes from 0 to 1).

Loaded by [`code/03_incremental_load.sql`](../code/03_incremental_load.sql).
