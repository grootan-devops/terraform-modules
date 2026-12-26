"""Write all paid orders of last month into one file for the tax office."""

import csv
import io
import os

import boto3

from database import connect

QUERY = """
SELECT id, day, total FROM orders
WHERE state <> 'placed'
  AND day >= date_trunc('month', current_date) - interval '1 month' AND day < date_trunc('month', current_date)
ORDER BY day, id
"""

database = connect()
try:
    rows = database.run(QUERY)
    month = database.run("SELECT to_char(current_date - interval '1 month', 'YYYY-MM')")[0][0]
finally:
    database.close()

text = io.StringIO()
writer = csv.writer(text)
writer.writerow(["order", "day", "total"])
writer.writerows(rows)
key = f"{os.environ['EXPORT_PATH']}{month}.csv"
boto3.client("s3").put_object(Bucket=os.environ["EXPORT_BUCKET"], Key=key, Body=text.getvalue().encode(), ContentType="text/csv")
print(f"{len(rows)} orders in {key}")
