SELECT count(*) FROM public.beneficiary_summary;

SELECT COUNT(DISTINCT desynpuf_id) FROM public.beneficiary_summary;

SELECT COUNT(DISTINCT clm_id) FROM public.inpatient_claims;

SELECT COUNT(DISTINCT clm_id) FROM public.outpatient_claims;


-- Dimensions
CREATE TABLE public.dim_date (
    date_key INTEGER PRIMARY KEY,
    full_date DATE,
    year INTEGER,
    month INTEGER,
    quarter INTEGER,
    month_name VARCHAR(10)
);

CREATE TABLE public.dim_patient (
    patient_key SERIAL PRIMARY KEY,
    desynpuf_id VARCHAR(20),
    age INTEGER,
    gender VARCHAR(10),
    race VARCHAR(20),
    risk_tier VARCHAR(10),
    chronic_conditions INTEGER
);

CREATE TABLE public.dim_provider (
    provider_key SERIAL PRIMARY KEY,
    provider_id VARCHAR(20),
    provider_name VARCHAR(100),
    specialty VARCHAR(50),
    region VARCHAR(50)
);

CREATE TABLE public.dim_denial_reason (
    denial_key SERIAL PRIMARY KEY,
    denial_reason VARCHAR(100),
    denial_category VARCHAR(50),
    is_preventable BOOLEAN
);

-- Fact Table
CREATE TABLE public.fact_claims (
    claim_key SERIAL PRIMARY KEY,
    claim_id VARCHAR(30) UNIQUE,
    patient_key INTEGER REFERENCES dim_patient(patient_key),
    date_key INTEGER REFERENCES dim_date(date_key),
    provider_key INTEGER REFERENCES dim_provider(provider_key),
    denial_key INTEGER REFERENCES dim_denial_reason(denial_key),
    claim_type VARCHAR(20),
    billed_amount DECIMAL(10,2),
    paid_amount DECIMAL(10,2),
    denial_amount DECIMAL(10,2),
    claim_status VARCHAR(20),
    days_to_process INTEGER
);


-- columns names
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'beneficiary_summary' 
ORDER BY column_name;

-- Dimensions
-- Step 1: Create Date Dimension from claims date range
-- Step 1: Create Date Dimension (FIXED with explicit casting)
CREATE TABLE public.dim_date AS
WITH date_range AS (
    SELECT 
        MIN(clm_from_dt::date) as min_date,
        MAX(clm_from_dt::date) as max_date
    FROM (
        SELECT clm_from_dt::date FROM public.inpatient_claims
        UNION ALL
        SELECT clm_from_dt::date FROM public.outpatient_claims
    ) all_dates
),
date_series AS (
    SELECT generate_series(
        (SELECT min_date FROM date_range),
        (SELECT max_date FROM date_range),
        '1 day'::interval
    )::date as full_date
)
SELECT 
    TO_CHAR(full_date, 'YYYYMMDD')::int as date_key,
    full_date,
    EXTRACT(YEAR FROM full_date)::int as year,
    EXTRACT(MONTH FROM full_date)::int as month,
    EXTRACT(QUARTER FROM full_date)::int as quarter,
    TO_CHAR(full_date, 'Month') as month_name,
    EXTRACT(DOW FROM full_date) IN (0,6) as is_weekend
FROM date_series;

ALTER TABLE public.dim_date ADD PRIMARY KEY (date_key);
CREATE INDEX idx_dim_date_full_date ON public.dim_date(full_date);

-- Step 2: Create Patient Dimension from Beneficiary Summary
CREATE TABLE public.dim_patient AS
SELECT 
    ROW_NUMBER() OVER (ORDER BY desynpuf_id) as patient_key,
    desynpuf_id as patient_id,
    (2008 - LEFT(bene_birth_dt::text, 4)::int) as age,
    CASE bene_sex_ident_cd
        WHEN '1' THEN 'Male'
        WHEN '2' THEN 'Female'
        ELSE 'Unknown'
    END as gender,
    CASE bene_race_cd
        WHEN '1' THEN 'White'
        WHEN '2' THEN 'Black'
        WHEN '3' THEN 'Other'
        WHEN '4' THEN 'Asian'
        WHEN '5' THEN 'Hispanic'
        ELSE 'Unknown'
    END as race,
    CASE 
        WHEN (COALESCE(sp_alzhdmta,0) + COALESCE(sp_chf,0) + COALESCE(sp_chrnkidn,0) + 
              COALESCE(sp_cncr,0) + COALESCE(sp_copd,0) + COALESCE(sp_depressn,0) + 
              COALESCE(sp_diabetes,0) + COALESCE(sp_ischmcht,0) + COALESCE(sp_osteoprs,0) + 
              COALESCE(sp_ra_oa,0) + COALESCE(sp_strketia,0)) <= 1 THEN 'Low'
        WHEN (COALESCE(sp_alzhdmta,0) + COALESCE(sp_chf,0) + COALESCE(sp_chrnkidn,0) + 
              COALESCE(sp_cncr,0) + COALESCE(sp_copd,0) + COALESCE(sp_depressn,0) + 
              COALESCE(sp_diabetes,0) + COALESCE(sp_ischmcht,0) + COALESCE(sp_osteoprs,0) + 
              COALESCE(sp_ra_oa,0) + COALESCE(sp_strketia,0)) <= 3 THEN 'Medium'
        ELSE 'High'
    END as risk_tier,
    (COALESCE(sp_alzhdmta,0) + COALESCE(sp_chf,0) + COALESCE(sp_chrnkidn,0) + 
     COALESCE(sp_cncr,0) + COALESCE(sp_copd,0) + COALESCE(sp_depressn,0) + 
     COALESCE(sp_diabetes,0) + COALESCE(sp_ischmcht,0) + COALESCE(sp_osteoprs,0) + 
     COALESCE(sp_ra_oa,0) + COALESCE(sp_strketia,0)) as chronic_conditions
FROM public.beneficiary_summary;

ALTER TABLE public.dim_patient ADD PRIMARY KEY (patient_key);
CREATE INDEX idx_dim_patient_id ON public.dim_patient(patient_id);

UPDATE public.dim_patient
SET risk_tier =
  CASE
    WHEN chronic_conditions BETWEEN 11 AND 15 THEN 'Lower'
    WHEN chronic_conditions BETWEEN 16 AND 18 THEN 'Medium'
    ELSE 'Higher'
  END;

-- Step 3: Create Provider Dimension from both claims tables
CREATE TABLE public.dim_provider AS
WITH all_providers AS (
    SELECT DISTINCT prvdr_num as provider_id 
    FROM public.inpatient_claims 
    WHERE prvdr_num IS NOT NULL
    UNION
    SELECT DISTINCT prvdr_num as provider_id 
    FROM public.outpatient_claims 
    WHERE prvdr_num IS NOT NULL
)
SELECT 
    ROW_NUMBER() OVER (ORDER BY provider_id) as provider_key,
    provider_id,
    'Provider_' || provider_id as provider_name,
    CASE (abs(hashtext(provider_id)) % 7)
        WHEN 0 THEN 'Internal Medicine'
        WHEN 1 THEN 'Cardiology'
        WHEN 2 THEN 'Orthopedics'
        WHEN 3 THEN 'Emergency Medicine'
        WHEN 4 THEN 'General Surgery'
        WHEN 5 THEN 'Radiology'
        ELSE 'Family Practice'
    END as specialty,
    CASE (abs(hashtext(provider_id)) % 5)
        WHEN 0 THEN 'Northeast'
        WHEN 1 THEN 'Southeast'
        WHEN 2 THEN 'Midwest'
        WHEN 3 THEN 'Southwest'
        ELSE 'West'
    END as region
FROM all_providers;

ALTER TABLE public.dim_provider ADD PRIMARY KEY (provider_key);
CREATE INDEX idx_dim_provider_id ON public.dim_provider(provider_id);

-- Step 4: Create Denial Reason Dimension (Static)
CREATE TABLE public.dim_denial_reason (
    denial_key SERIAL PRIMARY KEY,
    denial_reason VARCHAR(100),
    denial_category VARCHAR(50),
    is_preventable BOOLEAN
);

INSERT INTO public.dim_denial_reason (denial_reason, denial_category, is_preventable) VALUES
('None', 'Clean', false),
('Medical Necessity', 'Clinical', false),
('Missing Prior Authorization', 'Administrative', true),
('Out of Network', 'Network', false),
('Coding Error', 'Technical', true),
('Timely Filing', 'Administrative', true);

UPDATE dim_denial_reason
SET denial_reason = 'No Denial'
WHERE denial_reason = 'None';

-- Step 5: Create Fact Table (combining inpatient and outpatient with denial logic)
CREATE TABLE public.fact_claims AS
WITH combined_claims AS (
    -- Inpatient Claims (have clm_drg_cd)
    SELECT 
        'INP_' || clm_id::text as claim_id,
        desynpuf_id,
        clm_from_dt::date as service_date,
        prvdr_num as provider_id,
        'Inpatient' as claim_type,
        COALESCE(clm_pmt_amt, 0) as billed_amount,
        (clm_thru_dt::date - clm_from_dt::date) + 1 as days_to_process,
        clm_drg_cd as drg_code,
        icd9_dgns_cd_1 as primary_diagnosis
    FROM public.inpatient_claims
    
    UNION ALL
    
    -- Outpatient Claims (no clm_drg_cd, so use NULL)
    SELECT 
        'OUT_' || clm_id::text as claim_id,
        desynpuf_id,
        clm_from_dt::date as service_date,
        prvdr_num as provider_id,
        'Outpatient' as claim_type,
        COALESCE(clm_pmt_amt, 0) as billed_amount,
        1 as days_to_process,
        NULL as drg_code,
        icd9_dgns_cd_1 as primary_diagnosis
    FROM public.outpatient_claims
),
with_denials AS (
    SELECT 
        c.*,
        CASE 
            WHEN claim_type = 'Inpatient' 
                 AND billed_amount > (
                     SELECT PERCENTILE_CONT(0.75) 
                     WITHIN GROUP (ORDER BY billed_amount) 
                     FROM combined_claims 
                     WHERE claim_type = 'Inpatient'
                 )
                 AND (abs(hashtext(claim_id)) % 100) < 20
            THEN 'Medical Necessity'
            
            WHEN claim_type = 'Outpatient' 
                 AND (abs(hashtext(claim_id)) % 100) < 10
            THEN CASE (abs(hashtext(claim_id)) % 3)
                WHEN 0 THEN 'Missing Prior Authorization'
                WHEN 1 THEN 'Coding Error'
                ELSE 'Out of Network'
            END
            
            ELSE 'None'
        END as denial_reason,
        
        CASE 
            WHEN claim_type = 'Inpatient' 
                 AND billed_amount > (
                     SELECT PERCENTILE_CONT(0.75) 
                     WITHIN GROUP (ORDER BY billed_amount) 
                     FROM combined_claims 
                     WHERE claim_type = 'Inpatient'
                 )
                 AND (abs(hashtext(claim_id)) % 100) < 20
            THEN billed_amount * 0.4
            
            WHEN claim_type = 'Outpatient' 
                 AND (abs(hashtext(claim_id)) % 100) < 10
            THEN billed_amount * 0.8
            
            ELSE 0
        END as denial_amount
    FROM combined_claims c
)
SELECT 
    ROW_NUMBER() OVER (ORDER BY w.claim_id) as claim_key,
    w.claim_id,
    p.patient_key,
    d.date_key,
    pr.provider_key,
    dr.denial_key,
    w.claim_type,
    w.drg_code,
    w.primary_diagnosis,
    w.billed_amount,
    (w.billed_amount - w.denial_amount) as paid_amount,
    w.denial_amount,
    CASE WHEN w.denial_amount > 0 THEN 'Denied' ELSE 'Clean' END as claim_status,
    w.days_to_process
FROM with_denials w
JOIN public.dim_patient p ON w.desynpuf_id = p.patient_id
JOIN public.dim_date d ON TO_CHAR(w.service_date, 'YYYYMMDD')::int = d.date_key
JOIN public.dim_provider pr ON w.provider_id = pr.provider_id
JOIN public.dim_denial_reason dr ON w.denial_reason = dr.denial_reason;

-- Add constraints
ALTER TABLE public.fact_claims ADD PRIMARY KEY (claim_key);
ALTER TABLE public.fact_claims ADD CONSTRAINT fk_fact_patient 
    FOREIGN KEY (patient_key) REFERENCES public.dim_patient(patient_key);
ALTER TABLE public.fact_claims ADD CONSTRAINT fk_fact_date 
    FOREIGN KEY (date_key) REFERENCES public.dim_date(date_key);
ALTER TABLE public.fact_claims ADD CONSTRAINT fk_fact_provider 
    FOREIGN KEY (provider_key) REFERENCES public.dim_provider(provider_key);
ALTER TABLE public.fact_claims ADD CONSTRAINT fk_fact_denial 
    FOREIGN KEY (denial_key) REFERENCES public.dim_denial_reason(denial_key);

CREATE INDEX idx_fact_claims_date ON public.fact_claims(date_key);
CREATE INDEX idx_fact_claims_patient ON public.fact_claims(patient_key);
CREATE INDEX idx_fact_claims_provider ON public.fact_claims(provider_key);

-- Verification queries
SELECT 'dim_date' as table_name, count(*) as rows FROM public.dim_date
UNION ALL SELECT 'dim_patient', count(*) FROM public.dim_patient
UNION ALL SELECT 'dim_provider', count(*) FROM public.dim_provider
UNION ALL SELECT 'dim_denial_reason', count(*) FROM public.dim_denial_reason
UNION ALL SELECT 'fact_claims', count(*) FROM public.fact_claims;

-- 
ALTER TABLE public.fact_claims
RENAME COLUMN billed_amount TO allowed_amount;

ALTER TABLE public.fact_claims
RENAME COLUMN paid_amount TO final_paid_amount;


-- sanity check
SELECT
  SUM(allowed_amount) AS total_allowed,
  SUM(final_paid_amount) AS total_paid,
  SUM(denial_amount) AS total_denied
FROM public.fact_claims;






