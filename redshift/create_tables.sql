-- Redshift DDL for the Retail Sales star schema (retail_dwh)
-- Designed for Amazon Redshift. Not run: my AWS Free plan account does not include Redshift.
-- The same data was loaded to S3 and queried with Athena (see notes).

-- Small dimensions: DISTSTYLE ALL copies the whole table to every node,
-- so joins with fact_sales never move dimension rows between nodes.
CREATE TABLE dim_date (
    date_id       INT          NOT NULL PRIMARY KEY,
    full_date     DATE         NOT NULL,
    day           INT          NOT NULL,
    month         INT          NOT NULL,
    month_name    VARCHAR(20)  NOT NULL,
    quarter       INT          NOT NULL,
    year          INT          NOT NULL,
    weekday_name  VARCHAR(15)  NOT NULL,
    is_weekend    BOOLEAN      NOT NULL
) DISTSTYLE ALL SORTKEY (full_date);

CREATE TABLE dim_product (
    product_id    INT           NOT NULL PRIMARY KEY,
    product_name  VARCHAR(100)  NOT NULL,
    category      VARCHAR(50),
    sub_category  VARCHAR(50),
    brand         VARCHAR(50),
    unit_price    DECIMAL(10,2) NOT NULL
) DISTSTYLE ALL;

CREATE TABLE dim_region (
    region_id     INT          NOT NULL PRIMARY KEY,
    region_name   VARCHAR(50)  NOT NULL,
    country       VARCHAR(50),
    state         VARCHAR(50)
) DISTSTYLE ALL;

-- Customer is the dimension most likely to grow large, so it is distributed
-- on customer_id instead of being copied to every node.
CREATE TABLE dim_customer (
    customer_id       INT           NOT NULL PRIMARY KEY,
    customer_name     VARCHAR(100)  NOT NULL,
    gender            VARCHAR(10),
    age_group         VARCHAR(20),
    city              VARCHAR(50),
    country           VARCHAR(50),
    customer_segment  VARCHAR(30)
) DISTKEY (customer_id);

-- Fact table: same DISTKEY as dim_customer, so rows for one customer sit on the
-- same node as that customer (co-located join, no data shuffle).
-- SORTKEY date_id lets date-range filters skip blocks (zone maps).
-- Note: PRIMARY KEY and FOREIGN KEY are not enforced in Redshift; they are hints for the optimizer.
CREATE TABLE fact_sales (
    sales_id      INT            NOT NULL PRIMARY KEY,
    date_id       INT            NOT NULL REFERENCES dim_date(date_id),
    customer_id   INT            NOT NULL REFERENCES dim_customer(customer_id),
    product_id    INT            NOT NULL REFERENCES dim_product(product_id),
    region_id     INT            NOT NULL REFERENCES dim_region(region_id),
    quantity      INT            NOT NULL,
    unit_price    DECIMAL(10,2)  NOT NULL,
    discount      DECIMAL(5,2),
    sales_amount  DECIMAL(12,2)  NOT NULL,
    profit        DECIMAL(12,2)
) DISTKEY (customer_id) SORTKEY (date_id);