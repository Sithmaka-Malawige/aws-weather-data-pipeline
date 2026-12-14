# Day notes

## Day 2 — S3, IAM and AWS CLI (Dec 9, 2026)
- Created an S3 data lake bucket in ap-south-1 with raw, processed and athena-results zones.
- Enabled versioning and tested it by uploading the same file twice (two version IDs).
- Added lifecycle rules: Athena results expire after 7 days, old versions are deleted after 7 days.
- Wrote a least-privilege IAM policy in JSON that gives read-only access to one bucket.
- Installed and configured AWS CLI, and used it to upload, list and download S3 files.
- Rotated a leaked access key: deactivated and deleted it, then created a new one.

## Day 3 — Python ingestion and Parquet (Dec 10, 2026)
- Pulled 48 hours of hourly weather for 5 Sri Lankan cities from the Open-Meteo API.
- Saved raw JSON to S3 with boto3 under raw/weather/ingest_date=2026-12-10/.
- Cleaned the data with pandas: renamed columns, parsed timestamps, checked for duplicates, nulls and out-of-range values (all 0).
- Wrote Hive-partitioned Parquet (Snappy) to processed/weather/city=X/dt=Y/ (10 files).
- A Parquet file was about 55% smaller than the same data as CSV (5,463 vs 12,241 bytes).
- Noticed the small files problem: 10 files of about 3 KB each.

## Day 4 — Glue Data Catalog + Athena (Dec 11, 2026)
- Created Glue database `weather_db` (via CLI - console had no Databases link)
- Ran 2 crawlers: `weather` (Parquet, 10 partitions: city/dt) and `weather_csv`
- Learned: crawler names the table after the folder at the target path
- Athena results: partition pruning cut data scanned by ~88% (3.24 KB -> 0.39 KB)
- Parquet vs CSV, same query: 2.01 KB vs 11.95 KB (~83% less)
- Used RANK() window function (ties return extra rows) and created view `daily_city_summary`
- MSCK REPAIR TABLE loads new Hive-style partitions into the catalog

## Day 5 — Spark ETL with AWS Glue (Dec 11, 2026)
- Rewrote the Day 3 pandas transform in PySpark and ran it as Glue job `weather-transform` (Glue 5.0, 2 x G.1X workers, 10-minute timeout, 0 retries).
- Passed the bucket name as a job parameter (--BUCKET) instead of hard-coding it.
- Used arrays_zip + explode to flatten the hourly lists, and row_number() to keep one row per city and hour.
- The run succeeded in 1 min 22 s and wrote 240 rows. Athena check: 48 unique hours per city, no duplicates.
- Pinned Glue 5.0 (Spark 3.5) instead of the default Glue 6.0 (Spark 4.1), because the script was written for Spark 3.5.
- Max concurrency = 1 rejected a second run while the first one was still running.
- Pandas vs Spark: pandas runs on one machine and the data must fit in its memory; Spark splits the data across many workers; Spark is lazy and runs the plan only when an action (write, count) is called.

## Day 6 — Serverless ingestion with AWS Lambda (Dec 12, 2026)
- Moved the Day 3 API-to-S3 step into Lambda function `weather-ingest` (Python 3.15, 128 MB, 1-minute timeout).
- Used urllib instead of requests, so no layer was needed. Bucket name comes from an environment variable.
- Used Sri Lanka time for ingest_date, because Lambda runs in UTC.
- Least privilege: an inline policy allows only s3:PutObject on raw/weather/* of one bucket.
- Run result: 5 files in 3.5 s, 98 MB memory used, 0.4 s cold start (Init Duration).
- Debugging: the console and the CLI both failed with connection errors. S3 and Logs calls worked but Lambda calls did not, so the problem was my home network. It worked on a phone hotspot.
- Re-ran the Glue job (99 s). New partitions dt=2026-12-11 and 2026-12-12 were not visible in Athena until I ran MSCK REPAIR TABLE.

## Day 7 — Retail star schema: MySQL to S3, Athena, Redshift design (Dec 14, 2026)
- Redshift is not available on my AWS Free plan, so I followed Path B and did not upgrade.
- Rebuilt my retail_dwh star schema in MySQL from my own scripts (20, 10, 10, 5, 45 rows).
- Extracted the 5 tables with Python (pandas + SQLAlchemy) and uploaded them as CSV to s3://.../retail/<table>/. The password is asked at run time with getpass, not stored.
- Created 5 external tables in Athena (retail_db) and ran my 7 analytical queries (joins, CTEs, LAG, RANK, running total).
- Reconciled results with MySQL. In Athena, DECIMAL / DECIMAL cut the margin to 2 decimal places, so I cast to DOUBLE to get the correct percentage.
- Wrote Redshift DDL: DISTSTYLE ALL for small dimensions, DISTKEY(customer_id) on dim_customer and fact_sales for co-located joins, SORTKEY(date_id) on the fact table. Also wrote COPY commands.

## Day 8 — Orchestration with Step Functions and EventBridge (Dec 14, 2026)
- Built Step Functions state machine `weather-pipeline`: Ingest (Lambda) -> Transform (Glue job, .sync) -> Catalog (Glue crawler).
- .sync makes the workflow wait for the Glue job to finish, so the crawler runs only if the job succeeds.
- Added Retry on Ingest (30 s, backoff x2) and Transform for temporary errors.
- The auto-created role did not allow the aws-sdk crawler call, so I added an inline policy for glue:StartCrawler on one crawler only.
- Manual run succeeded: Lambda returned 5 files for ingest_date 2026-12-14, then the Glue job and crawler ran.
- Scheduled it with EventBridge Scheduler: cron(0 6 * * ? *) in Asia/Colombo, so it runs every day at 6:00 AM Sri Lanka time.
- Airflow mapping: state machine = DAG, task state = task/operator, Retry = retries, Scheduler = schedule.

## Day 9 — Monitoring, data quality and alerts (Dec 14, 2026)
- Created SNS topic `weather-pipeline-alerts` with a confirmed email subscription.
- Added data quality checks to the Glue job before the write: row count > 0, no null temperatures, temperature 5-45 C, humidity 0-100, exactly 5 cities. If a check fails, the job raises an error, so bad data never reaches processed/ (fail fast).
- Used cache() so the five count() actions do not re-run the whole Spark plan.
- Added Catch to every task in the state machine. On failure it publishes the error to SNS (States.JsonToString) and ends in a Fail state.
- Tested the failure path: set --BUCKET to a wrong name. Transform failed after one retry, Catalog did not run, and I received the "Weather pipeline FAILED" email with NoSuchBucket in the body.
- Restored the bucket name and re-ran: all steps succeeded and the DQ checks passed.