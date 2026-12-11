-- =====================================================
-- Day 4: AWS Glue Data Catalog + Amazon Athena
-- Database: weather_db | Region: ap-south-1
-- Tables: weather (Parquet, partitioned by city/dt)
--         weather_csv (CSV, for comparison)
-- =====================================================

-- Q1: Preview data
SELECT * FROM weather LIMIT 10;

-- Q2: Daily summary per city
-- Data scanned: 3.24 KB (column pruning: only 2 columns read)
SELECT city, dt,
       ROUND(AVG(temperature_c), 1) AS avg_temp_c,
       MAX(temperature_c)           AS max_temp_c,
       ROUND(SUM(rain_mm), 1)       AS total_rain_mm
FROM weather
GROUP BY city, dt
ORDER BY city, dt;

-- Q3: Top 5 rainiest city-days
SELECT city, dt, ROUND(SUM(rain_mm), 1) AS total_rain_mm
FROM weather
GROUP BY city, dt
ORDER BY total_rain_mm DESC
LIMIT 5;

-- Q4: Partition pruning demo
-- Data scanned: 0.39 KB vs 3.24 KB (~88% less) - only city=kandy/ read
SELECT ROUND(AVG(temperature_c), 1) AS avg_temp_c
FROM weather
WHERE city = 'kandy';

-- Q5: Window function - hottest hour per city
-- RANK() gives ties the same rank (jaffna returned 2 rows)
SELECT city, dt, "time", temperature_c
FROM (
  SELECT city, dt, "time", temperature_c,
         RANK() OVER (PARTITION BY city ORDER BY temperature_c DESC) AS rnk
  FROM weather
) t
WHERE rnk = 1
ORDER BY temperature_c DESC;

-- Q6: CSV vs Parquet - same query, same results
-- Parquet: 2.01 KB scanned | CSV: 11.95 KB scanned (~83% less with Parquet)
SELECT city, ROUND(AVG(temperature_c), 1) AS avg_temp_c
FROM weather
GROUP BY city
ORDER BY city;

SELECT city, ROUND(AVG(temperature_c), 1) AS avg_temp_c
FROM weather_csv
GROUP BY city
ORDER BY city;

-- Q7: Reusable view for dashboards
CREATE OR REPLACE VIEW daily_city_summary AS
SELECT city,
       dt,
       ROUND(AVG(temperature_c), 1) AS avg_temp_c,
       MAX(temperature_c)           AS max_temp_c,
       MIN(temperature_c)           AS min_temp_c,
       ROUND(AVG(humidity_pct), 0)  AS avg_humidity_pct,
       ROUND(SUM(rain_mm), 1)       AS total_rain_mm
FROM weather
GROUP BY city, dt;

SELECT * FROM daily_city_summary ORDER BY dt, city;

-- Load new Hive-style partitions (city=X/dt=Y/) into the catalog
MSCK REPAIR TABLE weather;