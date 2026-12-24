# External validation data

## `van_den_hoek_2024.csv`

van den Hoek DJ, Beaumont PL, van den Hoek AK, Owen PJ, Garrett JM, Buhmann R, Latella C. *Normative data for the
squat, bench press and deadlift exercises in powerlifting: Data from 809,986 competition entries.*
J Sci Med Sport. 2024;27(10):734–742. doi:10.1016/j.jsams.2024.07.005. PMID 39060209.

The file holds 90th percentile values of relative strength (weight lifted divided by body weight). They were taken from the PubMed abstract,
read through NCBI E-utilities on 13 November 2026. The abstract gives the 90th percentile only for ages 18–35 ("young adults") and over 80.
Body weight classes and the other percentiles are in the tables of the article; they are not included because the full text was not available.

Sample: drug-tested, unequipped competition entries (571,650 men and 238,336 women), all body weight classes together.

Used by `src/gymml/eval/external.py` for the criterion in [`docs/03-ML-MODEL.md`](../../../docs/03-ML-MODEL.md) §4.3: within ±3% of the 90th
percentile for ages 18–35. The rows for over 80 are only reported.
