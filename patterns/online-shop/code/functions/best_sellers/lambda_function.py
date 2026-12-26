"""Bring the best sellers of yesterday from the lake to the home page."""

import os
import time
from datetime import UTC, datetime

import boto3

QUERY = """
SELECT product_id, pieces, clicks FROM best_sellers
WHERE day = current_date - interval '1' day ORDER BY pieces DESC, clicks DESC LIMIT 20
"""

athena = boto3.client("athena")


def handler(_event, _context):
    query = athena.start_query_execution(
        QueryString=QUERY, WorkGroup=os.environ["WORKGROUP"],
        QueryExecutionContext={"Catalog": os.environ["CATALOG"], "Database": "gold"},
    )["QueryExecutionId"]
    while (status := athena.get_query_execution(QueryExecutionId=query)["QueryExecution"]["Status"])["State"] in ("QUEUED", "RUNNING"):
        time.sleep(1)
    if status["State"] != "SUCCEEDED":
        raise RuntimeError(f"query {query}: {status.get('StateChangeReason', status['State'])}")
    # The first row has the names of the columns.
    rows = athena.get_query_results(QueryExecutionId=query)["ResultSet"]["Rows"][1:]
    products = [row["Data"][0]["VarCharValue"] for row in rows]
    if products:
        boto3.resource("dynamodb").Table(os.environ["BEST_SELLERS_TABLE"]).put_item(
            Item={"id": "today", "products": products, "made_at": datetime.now(UTC).isoformat()}
        )
    return {"products": len(products)}
