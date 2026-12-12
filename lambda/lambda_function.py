# lambda/lambda_function.py - Open-Meteo API -> S3 raw zone
import json, os, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone
import boto3

s3 = boto3.client("s3")
BUCKET = os.environ["BUCKET"]
URL = "https://api.open-meteo.com/v1/forecast"
CITIES = {
    "colombo": (6.9271, 79.8612), "kandy": (7.2906, 80.6337),
    "galle": (6.0535, 80.2210), "jaffna": (9.6615, 80.0255),
    "matara": (5.9549, 80.5550),
}
SL_TZ = timezone(timedelta(hours=5, minutes=30))

def lambda_handler(event, context):
    ingest_date = datetime.now(SL_TZ).date().isoformat()
    keys = []
    for city, (lat, lon) in CITIES.items():
        query = urllib.parse.urlencode({
            "latitude": lat, "longitude": lon,
            "hourly": "temperature_2m,relative_humidity_2m,precipitation",
            "timezone": "Asia/Colombo", "past_days": 1, "forecast_days": 1,
        })
        with urllib.request.urlopen(f"{URL}?{query}", timeout=20) as resp:
            data = json.loads(resp.read())
        if not data.get("hourly", {}).get("time"):
            raise ValueError(f"No hourly data returned for {city}")
        key = f"raw/weather/ingest_date={ingest_date}/{city}.json"
        s3.put_object(Bucket=BUCKET, Key=key, Body=json.dumps(data).encode("utf-8"),
                      ContentType="application/json")
        print("uploaded", key)
        keys.append(key)
    return {"status": "ok", "ingest_date": ingest_date, "files": len(keys)}