# Smart Meter Analytics – dbt Project

## Overview

This project models raw smart meter readings into analytics-ready datasets to support billing classification, data quality monitoring, and operational reporting.

The input data consists of 15-minute electricity consumption readings collected from residential smart meters. The transformations focus on making real-world data usable and auditable by explicitly identifying data quality issues rather than silently removing or correcting them.

The project is implemented using **dbt** with **DuckDB** as the execution engine.

## Project Structure

The project follows a layered dbt modeling approach:

### Staging (`models/staging`)
- Basic type casting and normalization
- Row-level flags for known data conditions:
  - estimated readings
  - missing consumption (data holes)
  - negative consumption
  - out-of-range timestamps

Staging models are intentionally lightweight and do not apply business logic.

### Intermediate (`models/intermediate`)
- Detection of data quality issues that require window logic:
  - gaps between consecutive readings
  - exact duplicates (same meter, timestamp, consumption)
  - conflicting duplicates (same meter and timestamp, different values)
  - extreme consumption spikes using meter-specific thresholds (identified using 99th percentile approach - explained in later stages )
- Consolidation of row-level quality indicators and issue counts

These models make data quality issues explicit and auditable.

### Mart (`models/mart`)
- **Billing-ready fact models**
- **Reporting-ready aggregations**

Primary marts:
- `fct_smart_meter_billing`
- `mart_daily_meter_consumption`
- `mart_meter_quality_summary`

---

## Setup & Execution

### Requirements
- Python 3.9+
- DuckDB
- dbt

### Installation and Run

```bash
python3 -m venv venv
source venv/bin/activate

pip install dbt-core dbt-duckdb
dbt deps
dbt build
```
All models and tests can be executed locally using DuckDB. No external database or credentials are required.

## Data Quality Rules

The following data quality conditions are identified and surfaced:

- Estimated readings are flagged and excluded from billing
- Gaps in readings are detected using time differences between consecutive records
- Exact duplicates are identified when meter, timestamp, and consumption match
- Conflicting duplicates are identified when meter and timestamp match but values differ
- Missing consumption values are treated as data holes
- Negative consumption values are flagged
- Extreme spikes are detected using a meter-specific 99th-percentile-based threshold 
    - Logic:  A reading is flagged if consumption > (99th percentile consumption of that meter × 1.5) 
    - Reason: For typical households, high-consumption appliances like washing machines and dishwashers may only run for a few hours per week (e.g., ~2 hours out of 168 hours = ~1.2% of readings). Using the 99th percentile ensures we account for legitimate high-usage periods while still catching anomalous spikes that exceed 1.5× this threshold

Data quality issues are modeled explicitly and preserved for downstream analysis rather than removed.

## Billing Logic

### Billing Classification
Billing classification is applied as follows:

- Peak hours: 06:00–09:00 && 17:00–20:00 (weekdays only)
- Off-peak hours: All other times in weekdays and entire weekends

Note: Time boundaries are interpreted as inclusive of the start time and exclusive of the endtime (e.g. 09:00 is off-peak and 20:00 is off-peak) Assuming that reading timestamps represent the start of each 15-minute interval (e.g. a 09:00 reading covers 09:00–09:15 and is therefore off-peak).

### Billability criteria
A smart meter reading is excluded from billing if it meets any of the following conditions:

- if reading is a estimated value (defined by business)
- if reading is missing consumption value (as we cannot assume any values) --assumed
- if reading is negative (which shows that there is some issue with reading so should be avoided)-- assumed
- if reading is a extreme spike (which shows that there is some anamoly with reading so should be avoided)-- assumed
- if the reading is out of expected date range (as in our case if the reading is between Nov 1 to Nov 7, it is accepted)-- assumed
- if reading is a duplicate which means same meter and timestamp either with same values or different values are ignored from billing. But in future in case of exact values, one row can be removed and billed -- assumed


## Reporting Models

### mart_daily_meter_consumption
Daily per-meter summaries including:

- total number of intervals
- billable vs non-billable interval counts
- peak and off-peak consumption (total and billable)
- total billable consumption

This model provides a transparent view of how billing quantities are derived.

### mart_meter_quality_summary
Meter-level quality metrics including:
- counts of specific issue types
- total quality issue counts
- meter health score, defined as the proportion of readings without detected issues

The health score provides an intuitive indicator of overall meter reliability.

## Assumptions
1. **Public holidays** The analysis timeframe (November 1–7, 2024) did not fall on any public holidays, so holiday-specific billing rates were not considered. In future implementations, public holidays can be incorporated when a comprehensive holiday calendar is available.
2. **Time boundary interpretation**: Time boundaries are inclusive of the start time and exclusive of the end time. For example, 09:00 and 20:00 are both considered off-peak hours.
3. **Customer profile**: For this exercise, all residential customers are assumed to be standard households without energy assets such as heat pumps, solar panels, electric vehicles (EVs), or battery storage systems. This assumption justifies treating extreme spikes as anomalies and negative consumption as errors, which might not be valid for customers with these assets.
4. **Billing exclusion criteria**: The following conditions for excluding readings from billing were assumed based on data quality best practices:
    - Missing consumption values: Excluded because no value can be reasonably assumed
    - Negative consumption: Excluded as it indicates a potential sensor or data collection issue
    - Extreme spikes: Excluded as they suggest anomalous readings (see Data Quality Rules for detection methodology)
    - Out of expected date range: Only readings between November 1–7, 2024 are included in the analysis
    - Duplicate readings: Same meter and timestamp combinations (whether with identical or conflicting values) are excluded from billing. Future enhancement: For exact duplicates, one instance could be retained for billing after proper deduplication



### Questions for Operations

1. Should exact duplicate readings be billed once or excluded entirely?
2. Is there an official public holiday calendar used for tariff classification and also does it vary by region as we have 5 regions?
3. There are cases where data gap is more than 15 mins. In those cases how billing is done?
4. Are voltage deviations used operationally to identify grid issues?
5. How should duplicate interval readings be resolved if values differ (prefer latest, prefer actual, average, etc.)?
6. Is there an expected maximum residential load that should be enforced as a hard limit (as of now just for test I have considered 100 kwh)?
7. What actions are taken when meter is flagged with multiple data issue? How do we try to solve it? (impact oriented)
8. Are there SLAs or thresholds that trigger customer communication or technician visits? (impact oriented)

Note: Beyond these questions, I'm interested in understanding the root causes of these data quality issues and exploring preventive measures to reduce their occurrence over time.

### Trade-offs & Design Decisions

- DuckDB was chosen for simplicity and reproducibility in a take-home context
- Warning-level tests are preferred for known data quality issues so that it does not affect the pipeline
- Conservative anomaly thresholds prioritize false positives over missed issues
- Models favor transparency and auditability over aggressive data correction
- Billing exclusion criteria: The following conditions for excluding readings from billing were assumed based on data quality best practices:
    - Missing consumption values: Excluded because no value can be reasonably assumed
    - Negative consumption: Excluded as it indicates a potential sensor or data collection issue
    - Extreme spikes: Excluded as they suggest anomalous readings (see Data Quality Rules for detection methodology)
    - Out of expected date range: Only readings between November 1–7, 2024 are included in the analysis
    - Duplicate readings: Same meter and timestamp combinations (whether with identical or conflicting values) are excluded from billing. Future enhancement: For exact duplicates, one instance could be retained for billing after proper deduplication
- Extreme spikes are detected using a meter-specific 99th-percentile-based threshold 
    - Logic:  A reading is flagged if consumption > (99th percentile consumption of that meter × 1.5) 
    - Reason: For typical households, high-consumption appliances like washing machines and dishwashers may only run for a few hours per week (e.g., ~2 hours out of 168 hours = ~1.2% of readings). Using the 99th percentile ensures we account for legitimate high-usage periods while still catching anomalous spikes that exceed 1.5× this threshold

## Brief Analysis

### Meters with data quality issues
Meters exhibiting the highest number and variety of data quality issues are identified using the **mart_meter_quality_summary** model. This model aggregates meter-level quality indicators and exposes a meter health score alongside counts of specific issue types (e.g. gaps, duplicates, missing values, and spikes), enabling quick identification of meters requiring operational review.

### Anomaly detection approach
A simple, meter-specific anomaly detection approach is implemented in the **int_smart_meter_readings_quality** model. Extreme consumption spikes are flagged using a dynamic threshold derived from each meter’s historical consumption distribution, ensuring that anomalies are detected relative to typical household behavior rather than relying on a global fixed threshold (Logic explained in previous sections)

## Bonus

## Additional Design Considerations (Bonus)

### Edge Case Handling

The following table documents key edge cases encountered in smart meter data and how they are handled in the models:

| Scenario | Decision | Reason |
|--------|---------|-----------|
| Reading at exactly 09:00 or 20:00 | Classified as off-peak | Peak periods are inclusive of the start time and exclusive of the end time assuming that reading timestamps represent the start of each 15-minute interval (e.g. a 09:00 reading covers 09:00–09:15 and is therefore off-peak) |
| Reading spans peak and off-peak periods | Entire interval classified based on start timestamp | Simplifies billing logic and aligns with interval-based metering practices |
| Gap between readings > 60 minutes | Flagged for review but still billable | A gap indicates a data continuity issue, not necessarily invalid consumption |
| Estimated readings | Excluded from billing | Explicit business requirement |
| Exact duplicate readings | Not counted for billing (but should be counted in future), duplicates flagged | Prevents double billing while preserving auditability |
| Conflicting duplicate readings | Excluded from billing | Consumption value is ambiguous |
| Extreme consumption spikes | Excluded from billing | Value likely unreliable and not representative of actual usage |
| Negative consumption | Excluded from billing | Value likely unreliable and not representative of actual usage |

### Auditability and Extended Models

The solution is designed to preserve auditability across all transformation layers.  
Row-level quality flags are retained through intermediate models, enabling full traceability from raw readings to billing-ready outputs.

Key models supporting auditability include:
- `int_smart_meter_readings_quality`, which acts as a quality audit layer
- `mart_daily_meter_consumption`, which enables reconciliation between raw intervals and billed consumption
- `mart_meter_quality_summary`, which provides meter-level quality metrics and a health score

A **meter health score** is introduced to summarize overall data reliability as the proportion of readings without detected quality issues.

### Testing Strategy

The testing approach is designed to validate data quality and business logic at multiple levels:

- **Schema tests**: Enforce structural contracts such as primary keys, uniqueness constraints, and required fields to ensure data integrity
- **Warning-level tests**: Surface expected data quality issues (e.g., data gaps, missing readings) without causing pipeline failures, allowing the pipeline to continue while flagging issues for investigation
- **Custom generic tests**: Enforce cross-column business rules and invariants, including:
    - Comparison tests: Verify that one column is greater than or less than another (e.g., total readings ≥ billable intervals)
    - Sum validation tests: Ensure that the sum of two columns equals a third column (e.g., total consumption = peak consumption + off-peak consumption)

**Philosophy**: Tests are designed to validate business logic and data integrity rather than mask known imperfections in the source data. This approach ensures transparency and helps identify systemic issues early.


## Future Opportunities

1. **Customer asset and product insights**  
   Household consumption patterns across different time periods can be used to assess the potential value of solar panels, batteries, or other flexible assets. Identifying customers with suitable load profiles would enable targeted product recommendations and support informed upsell strategies that also contribute to grid flexibility.

2. **Grid stress and voltage analytics**  
   Voltage measurements provide an opportunity to detect local grid stress or stability issues. Over time, this information could be leveraged to identify areas where distributed energy resources or demand-side flexibility deliver the greatest value for both customers and the broader energy system.

3. **Richer meter and customer dimensions**  
   The current dataset contains limited descriptive attributes (e.g. region only), so a dedicated `dim_meter` model was intentionally kept minimal. With additional customer or household metadata, this dimension could support segmentation, persona analysis, and more granular behavioral insights.

4. **Incorporation of customer energy assets**  
   The current logic assumes that households do not own assets such as EVs, PV systems, batteries, or heat pumps. Integrating asset-level information would allow reinterpretation of consumption spikes or negative consumption as expected behavior rather than anomalies.

5. **Public holiday integration**  
   No public holiday calendar was available for the analyzed period. Incorporating region-specific holiday data would allow more accurate tariff classification and billing logic in future iterations.

6. **Enhanced handling of initial readings**  
   The first reading per meter naturally lacks a preceding interval for gap detection. While this is currently handled implicitly, the logic could be extended to explicitly treat initial readings as a special case to further improve robustness and clarity.
