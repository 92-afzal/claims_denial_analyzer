# Claims Denial Root Cause Analyzer

## Overview
This project is an end-to-end analytics case study built using **CMS SynPUF (Synthetic Public Use File)** claims data.
The objective is to analyze healthcare claim denials to understand their scale, identify root causes,
determine operational drivers, and assess patient risk and equity considerations.

The project mirrors a real-world analytics workflow, from raw data preparation to executive-facing dashboards.

---

## Business Questions
1. What is the overall scale and trend of claim denials?
2. Why are claims being denied, and which reasons drive the greatest financial impact?
3. Where should operational teams intervene to reduce denials?
4. Are denial patterns influenced by patient risk or demographics?

---

## Data
**Source:** CMS SynPUF (Synthetic Public Use File)

**Raw Files**
- beneficiary_summary.csv
- inpatient_claims.csv
- outpatient_claims.csv

The dataset represents an older, clinically complex population, which informed modeling and risk segmentation decisions.

---

## Data Architecture

### Tools Used
- **Python** – data cleaning and standardization
- **PostgreSQL** – analytics warehouse and modeling
- **Power BI** – visualization and reporting

### Warehouse Schema
A star schema was implemented for analytics and BI performance.

**Dimensions**
- dim_date  
- dim_patient  
- dim_provider  
- dim_denial_reason  

**Fact Table**
- fact_claims  

---

## Dashboards

### Page 1: Executive Overview
High-level summary of claim volume, denial rates, financial impact, and trends over time.

![Executive Overview](images/page1_executive_overview.png)

---

### Page 2: Denial Root Cause Analysis
Separates denial **frequency** from **financial impact** and highlights preventable vs non-preventable drivers.

![Denial Root Cause Analysis](images/page2_root_cause.png)

---

### Page 3: Provider & Operational Performance
Identifies providers and operational patterns associated with higher denial rates and longer processing times.

![Provider & Operational Performance](images/page3_provider_operations.png)

---

### Page 4: Patient Risk & Equity Analysis
Evaluates denial patterns by clinical complexity, age, gender, and race with careful interpretation.

![Patient Risk & Equity Analysis](images/page4_patient_risk_equity.png)

---

## Key Insights
- Denial rates peaked during 2008–2009 and declined steadily thereafter.
- Administrative denials (coding errors, missing prior authorization) are the most frequent and most preventable.
- Medical necessity denials are less frequent but drive the largest denied dollar amounts.
- A small subset of providers accounts for a disproportionate share of denied dollars.
- Denial rates increase modestly with clinical complexity, while demographic differences remain relatively small.

---

## Limitations
- Denial reasons were simulated due to data constraints.
- Data is synthetic and does not represent real patient outcomes.
- Demographic differences are descriptive and not causal.

---

## How to Use
1. Review the Power BI dashboards.
2. Use slicers to explore denial patterns by region, year, claim type, and patient risk.
3. Focus remediation efforts on preventable, high-impact denial categories.

---

## Author
Portfolio project demonstrating skills in:
- Data Analytics
- Analytics Engineering
- Healthcare Data Analysis
