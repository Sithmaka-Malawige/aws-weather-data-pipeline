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