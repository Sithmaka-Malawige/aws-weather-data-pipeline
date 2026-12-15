-- =====================================================
-- Retail Sales Data Warehouse on Amazon Athena (Day 7)
-- Source: MySQL retail_dwh star schema, exported to S3 as CSV
--         with notebooks/02_retail_mysql_to_s3.ipynb
-- Database: retail_db | Region: ap-south-1
-- =====================================================

CREATE DATABASE retail_db;

-- ---------- External tables (schema-on-read over CSV in S3) ----------

CREATE EXTERNAL TABLE dim_date (
  date_id INT, full_date DATE, `day` INT, `month` INT, month_name STRING,
  quarter INT, `year` INT, weekday_name STRING, is_weekend INT
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://sithmaka-de-datalake-2026/retail/dim_date/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE dim_customer (
  customer_id INT, customer_name STRING, gender STRING, age_group STRING,
  city STRING, country STRING, customer_segment STRING
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://sithmaka-de-datalake-2026/retail/dim_customer/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE dim_product (
  product_id INT, product_name STRING, category STRING, sub_category STRING,
  brand STRING, unit_price DECIMAL(10,2)
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://sithmaka-de-datalake-2026/retail/dim_product/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE dim_region (
  region_id INT, region_name STRING, country STRING, state STRING
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://sithmaka-de-datalake-2026/retail/dim_region/'
TBLPROPERTIES ('skip.header.line.count'='1');

CREATE EXTERNAL TABLE fact_sales (
  sales_id INT, date_id INT, customer_id INT, product_id INT, region_id INT,
  quantity INT, unit_price DECIMAL(10,2), discount DECIMAL(5,2),
  sales_amount DECIMAL(12,2), profit DECIMAL(12,2)
)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 's3://sithmaka-de-datalake-2026/retail/fact_sales/'
TBLPROPERTIES ('skip.header.line.count'='1');

-- ---------- Row count check (matches MySQL: 20, 10, 10, 5, 45) ----------
SELECT 'dim_date' t, COUNT(*) n FROM dim_date
UNION ALL SELECT 'dim_customer', COUNT(*) FROM dim_customer
UNION ALL SELECT 'dim_product', COUNT(*) FROM dim_product
UNION ALL SELECT 'dim_region', COUNT(*) FROM dim_region
UNION ALL SELECT 'fact_sales', COUNT(*) FROM fact_sales;

-- =====================================================
-- The 7 analytical queries, adapted from MySQL to Athena (Trino SQL)
-- Changes from MySQL:
--   1. Reserved words (year, month) are quoted with "double quotes", not backticks.
--   2. In Athena, DECIMAL / DECIMAL keeps only 2 decimal places, so the
--      percentage in Q3 and Q6 came out wrong (e.g. 25.00 instead of 25.63).
--      Casting to DOUBLE fixed it. All results were reconciled with MySQL.
-- =====================================================

-- Q1: Revenue by region and month (23 rows; first: Western / January / 206.00)
SELECT r.region_name, d.month_name, d."year", SUM(f.sales_amount) AS total_revenue
FROM fact_sales f
JOIN dim_region r ON f.region_id = r.region_id
JOIN dim_date d   ON f.date_id = d.date_id
GROUP BY r.region_name, d.month_name, d."month", d."year"
ORDER BY d."year", d."month", total_revenue DESC;

-- Q2: Top 5 products by revenue (top: Smart Watch / 1140.75)
SELECT p.product_name, p.category,
       SUM(f.sales_amount) AS total_revenue, SUM(f.quantity) AS units_sold
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.product_name, p.category
ORDER BY total_revenue DESC
LIMIT 5;

-- Q3: Quarter-over-quarter growth with LAG (Q2 2025: -10.33%)
WITH quarterly_revenue AS (
  SELECT d."year", d.quarter, SUM(f.sales_amount) AS revenue
  FROM fact_sales f JOIN dim_date d ON f.date_id = d.date_id
  GROUP BY d."year", d.quarter
)
SELECT "year", quarter, revenue,
       LAG(revenue) OVER (ORDER BY "year", quarter) AS prev_quarter_revenue,
       ROUND((CAST(revenue AS DOUBLE) - LAG(revenue) OVER (ORDER BY "year", quarter))
             / LAG(revenue) OVER (ORDER BY "year", quarter) * 100, 2) AS growth_pct
FROM quarterly_revenue
ORDER BY "year", quarter;

-- Q4: Customer segment performance (top: Regular / 23 orders / 1802.45)
SELECT c.customer_segment, COUNT(f.sales_id) AS total_orders,
       ROUND(AVG(f.sales_amount), 2) AS avg_order_value, SUM(f.sales_amount) AS total_spend
FROM fact_sales f
JOIN dim_customer c ON f.customer_id = c.customer_id
GROUP BY c.customer_segment
ORDER BY total_spend DESC;

-- Q5: Running total of daily sales with SUM() OVER (18 rows; final: 3726.52)
SELECT d.full_date, SUM(f.sales_amount) AS daily_revenue,
       SUM(SUM(f.sales_amount)) OVER (ORDER BY d.full_date) AS running_total
FROM fact_sales f JOIN dim_date d ON f.date_id = d.date_id
GROUP BY d.full_date
ORDER BY d.full_date;

-- Q6: Profit margin by region (top: Eastern / 25.63%)
SELECT r.region_name, SUM(f.sales_amount) AS total_revenue, SUM(f.profit) AS total_profit,
       ROUND(CAST(SUM(f.profit) AS DOUBLE) / CAST(SUM(f.sales_amount) AS DOUBLE) * 100, 2) AS profit_margin_pct
FROM fact_sales f JOIN dim_region r ON f.region_id = r.region_id
GROUP BY r.region_name
ORDER BY profit_margin_pct DESC;

-- Q7: Product rank within each category with RANK() (10 rows)
WITH product_revenue AS (
  SELECT p.category, p.product_name, SUM(f.sales_amount) AS revenue
  FROM fact_sales f JOIN dim_product p ON f.product_id = p.product_id
  GROUP BY p.category, p.product_name
)
SELECT category, product_name, revenue,
       RANK() OVER (PARTITION BY category ORDER BY revenue DESC) AS rank_in_category
FROM product_revenue
ORDER BY category, rank_in_category;