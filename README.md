# Serverless Weather Data Pipeline on AWS

A daily, fully automated data pipeline that collects hourly weather data for
five Sri Lankan cities (Colombo, Kandy, Galle, Jaffna, Matara) and makes it
available for SQL analysis.

![Architecture](docs/architecture.png)

## Tech stack
Python · AWS Lambda · Amazon S3 · AWS Glue (PySpark) · Glue Data Catalog ·
Amazon Athena · AWS Step Functions · Amazon EventBridge Scheduler · Amazon SNS ·
IAM · pandas · Git

## How it works
1. **EventBridge Scheduler** starts the **Step Functions** workflow every day at 06:00 (Asia/Colombo).
2. **Lambda** (`weather-ingest`) calls the Open-Meteo API and stores raw JSON in S3:
   `raw/weather/ingest_date=YYYY-MM-DD/<city>.json`
3. A **Glue PySpark job** (`weather-transform`) flattens the JSON, fixes types,
   removes duplicates with a `row_number()` window, runs data quality checks,
   and writes Parquet partitioned by `city` and `dt` to the processed zone.
4. A **Glue Crawler** updates the Data Catalog, so new partitions are visible in **Athena**.
5. If any step fails, Step Functions catches the error and sends an **SNS email alert**.

## Data quality checks (before writing)
Row count > 0 · no null temperatures · temperature 5–45 °C · humidity 0–100 ·
all 5 cities present · one row per city per hour.
If a check fails, the job stops, so bad data never reaches the processed zone.

## Results
| Test | Data scanned |
|---|---|
| Same query on CSV vs Parquet | 11.95 KB vs 2.01 KB (**~83% less**) |
| Partition pruning (`WHERE city = 'kandy'`) | 3.24 KB vs 0.39 KB (**~88% less**) |

- Failure path tested: a wrong bucket name made the Glue step fail; the crawler did not run and
  a "Weather pipeline FAILED" email arrived with the error details.
- Total AWS cost for the whole project: **under $1**.

## Security
- One least-privilege IAM role per service (for example, Lambda can only `s3:PutObject` on `raw/weather/*`).
- S3 bucket is private, encrypted (SSE-S3) and versioned.
- No credentials in code; configuration through environment variables and job parameters.

## Retail star schema (warehouse part)
My MySQL retail star schema (`fact_sales` + 4 dimensions) was extracted with Python
(pandas + SQLAlchemy) to S3 and queried in Athena with 7 analytical queries (CTEs, `LAG`, `RANK`),
reconciled against MySQL. I also designed Redshift DDL with distribution and sort keys
(`redshift/`). Redshift itself was not run, because it is not available on my AWS Free plan.

## Repository structure
```
notebooks/      Day 3 ingestion + pandas transform, Day 7 MySQL-to-S3 extract
sql/            Athena queries (partition pruning, window functions, views)
glue/           PySpark ETL job with data quality checks
lambda/         Ingestion function + least-privilege IAM policy
redshift/       Star schema DDL (DISTKEY / SORTKEY) and COPY commands
stepfunctions/  State machine definition (Retry + Catch + SNS)
docs/           Architecture diagram and day-by-day notes
```

## What I learned
- Columnar formats and partitioning matter a lot for query cost.
- Pipelines must fail safely: retries, data quality gates and alerts.
- Least-privilege IAM and keeping secrets out of code.

## Next steps
Incremental loads with Glue job bookmarks · Airflow version of the DAG · Infrastructure as Code with Terraform.

## Author
Sithmaka Malawige · [GitHub](https://github.com/Sithmaka-Malawige) · [LinkedIn](https://linkedin.com/in/sithmaka-malawige)