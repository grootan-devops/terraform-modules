"""Make clean rows of the paid orders and the clicks of yesterday, and put wrong ones aside.

A second run of the same day writes the same rows again and no copies.
"""

import sys

from awsglue.utils import getResolvedOptions
from pyspark.sql import SparkSession
from pyspark.sql import functions as f

args = getResolvedOptions(sys.argv, ["quarantine"])
spark = SparkSession.builder.getOrCreate()
YESTERDAY = "date_sub(current_date(), 1)"


def loaded(kind, schema):
    """Records of the last two days, because some arrive after midnight."""
    raw = spark.table(f"lake.bronze.{kind}").where("loaded_at >= current_timestamp() - interval 2 days")
    return raw.select("raw", f.from_json("raw", schema).alias("record"))


def replace_day(rows, table):
    rows.createOrReplaceTempView("new_rows")
    spark.sql(f"DELETE FROM lake.silver.{table} WHERE day = {YESTERDAY}")
    spark.sql(f"INSERT INTO lake.silver.{table} SELECT * FROM new_rows")


events = loaded("events", """detail struct<type: string, order_id: string, customer_id: string, email: string, day: string,
    lines: array<struct<product_id: string, pieces: int, price: decimal(12,2)>>>""")
paid = events.where("record.detail.type = 'OrderPaid'")
wrong = "record.detail.order_id IS NULL OR record.detail.lines IS NULL OR to_date(record.detail.day) IS NULL"
paid.where(wrong).select("raw").write.mode("append").text(f"{args['quarantine']}orders/")

replace_day(
    paid.where(f"NOT ({wrong})")
    .selectExpr("record.detail.*", "explode(record.detail.lines) AS line")
    .selectExpr(
        "order_id", "customer_id", "email", "line.product_id AS product_id", "line.pieces AS pieces",
        "CAST(line.pieces * line.price AS decimal(12,2)) AS total", "to_date(day) AS day",
    )
    .where(f"day = {YESTERDAY}")
    .dropDuplicates(["order_id", "product_id"]),
    "orders",
)

replace_day(
    loaded("clicks", "click_id string, session_id string, product_id string, time timestamp")
    .selectExpr("record.click_id", "record.session_id", "record.product_id", "to_date(record.time) AS day")
    .where(f"product_id IS NOT NULL AND day = {YESTERDAY}")
    .dropDuplicates(["click_id"])
    .drop("click_id"),
    "clicks",
)
