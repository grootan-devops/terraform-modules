"""Write the price list of a supplier into the products. The search sees the change by itself."""

import json
import os
from decimal import Decimal

import boto3
from botocore.exceptions import ClientError


def handler(event, _context):
    table = boto3.resource("dynamodb").Table(os.environ["PRODUCTS_TABLE"])
    unknown = []
    for record in event["Records"]:
        for product in json.loads(record["body"], parse_float=Decimal):
            try:
                # A supplier may change a price, and never add a product.
                table.update_item(
                    Key={"id": product["id"]}, UpdateExpression="SET price = :price", ConditionExpression="attribute_exists(id)",
                    ExpressionAttributeValues={":price": product["price"]},
                )
            except ClientError as error:
                if error.response["Error"]["Code"] != "ConditionalCheckFailedException":
                    raise
                unknown.append(product["id"])
    print(json.dumps({"level": "INFO", "message": "prices written", "unknown_products": unknown}))
    return {"batchItemFailures": []}
