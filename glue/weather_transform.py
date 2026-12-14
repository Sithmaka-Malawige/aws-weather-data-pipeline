# glue/weather_transform.py - raw JSON -> clean, partitioned Parquet
import sys
from awsglue.utils import getResolvedOptions
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.context import SparkContext
from pyspark.sql import functions as F
from pyspark.sql.window import Window

args = getResolvedOptions(sys.argv, ["JOB_NAME", "BUCKET"])
sc = SparkContext()
glue = GlueContext(sc)
spark = glue.spark_session
job = Job(glue)
job.init(args["JOB_NAME"], args)
sc._jsc.hadoopConfiguration().set("mapreduce.fileoutputcommitter.marksuccessfuljobs", "false")

bucket = args["BUCKET"]
raw_path = f"s3://{bucket}/raw/weather/"
out_path = f"s3://{bucket}/processed/weather/"

# 1. EXTRACT: ingest_date=... folders become a column automatically
raw = spark.read.option("multiLine", "true").json(raw_path)
raw = raw.withColumn("city", F.regexp_extract(F.input_file_name(), r"([a-z]+)\.json$", 1))

# 2. FLATTEN: lists inside "hourly" -> one row per hour
arrays = raw.select(
    "city", "ingest_date",
    F.col("hourly.time").alias("t"),
    F.col("hourly.temperature_2m").alias("temp"),
    F.col("hourly.relative_humidity_2m").alias("hum"),
    F.col("hourly.precipitation").alias("rain"),
)
rows = arrays.select("city", "ingest_date",
    F.explode(F.arrays_zip("t", "temp", "hum", "rain")).alias("h"))

# 3. TRANSFORM: names, types, partition column
clean = rows.select(
    "city", "ingest_date",
    F.to_timestamp("h.t", "yyyy-MM-dd'T'HH:mm").alias("time"),
    F.col("h.temp").cast("double").alias("temperature_c"),
    F.col("h.hum").cast("bigint").alias("humidity_pct"),
    F.col("h.rain").cast("double").alias("rain_mm"),
).withColumn("dt", F.date_format("time", "yyyy-MM-dd"))

# 4. DEDUPLICATE: same city+hour can come from 2 ingest days -> keep the newest
w = Window.partitionBy("city", "time").orderBy(F.col("ingest_date").desc())
final = (clean.withColumn("rn", F.row_number().over(w))
         .filter("rn = 1").drop("rn", "ingest_date"))

# 4b. DATA QUALITY: stop before writing if the data looks wrong
final = final.cache()
total = final.count()
null_temps = final.filter(F.col("temperature_c").isNull()).count()
bad_temps = final.filter((F.col("temperature_c") < 5) | (F.col("temperature_c") > 45)).count()
bad_humidity = final.filter((F.col("humidity_pct") < 0) | (F.col("humidity_pct") > 100)).count()
cities = final.select("city").distinct().count()
print(f"DQ: rows={total} null_temps={null_temps} bad_temps={bad_temps} "
      f"bad_humidity={bad_humidity} cities={cities}")
errors = []
if total == 0: errors.append("no rows")
if null_temps > 0: errors.append(f"{null_temps} null temperatures")
if bad_temps > 0: errors.append(f"{bad_temps} temperatures outside 5-45 C")
if bad_humidity > 0: errors.append(f"{bad_humidity} humidity values outside 0-100")
if cities != 5: errors.append(f"expected 5 cities, got {cities}")
if errors:
    raise Exception("Data quality check failed: " + "; ".join(errors))

# 5. LOAD: full refresh of the processed zone
final.write.mode("overwrite").partitionBy("city", "dt").parquet(out_path)
print("rows written:", final.count())
job.commit()