-- Load the CSV files exported from MySQL (notebooks/02_retail_mysql_to_s3.ipynb).
-- COPY loads files in parallel across all slices; much faster than row-by-row INSERT.
-- IAM_ROLE default = the namespace's default IAM role with read access to the bucket.

COPY dim_date     FROM 's3://sithmaka-de-datalake-2026/retail/dim_date/'
IAM_ROLE default FORMAT AS CSV IGNOREHEADER 1 DATEFORMAT 'auto' REGION 'ap-south-1';

COPY dim_customer FROM 's3://sithmaka-de-datalake-2026/retail/dim_customer/'
IAM_ROLE default FORMAT AS CSV IGNOREHEADER 1 REGION 'ap-south-1';

COPY dim_product  FROM 's3://sithmaka-de-datalake-2026/retail/dim_product/'
IAM_ROLE default FORMAT AS CSV IGNOREHEADER 1 REGION 'ap-south-1';

COPY dim_region   FROM 's3://sithmaka-de-datalake-2026/retail/dim_region/'
IAM_ROLE default FORMAT AS CSV IGNOREHEADER 1 REGION 'ap-south-1';

COPY fact_sales   FROM 's3://sithmaka-de-datalake-2026/retail/fact_sales/'
IAM_ROLE default FORMAT AS CSV IGNOREHEADER 1 REGION 'ap-south-1';

-- If a COPY fails, check the reason:
-- SELECT * FROM sys_load_error_detail ORDER BY start_time DESC LIMIT 5;

-- Row count check (expected 20, 10, 10, 5, 45 - same as MySQL):
SELECT 'fact_sales', COUNT(*) FROM fact_sales;