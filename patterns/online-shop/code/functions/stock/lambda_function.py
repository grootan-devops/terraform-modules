"""Ask the program of the warehouse how many pieces are left, and write them into the table of the stock."""

import base64
import json
import os
import urllib.request

import boto3

# Only for an environment with sample_stock in env.hcl, to try the shop.
SAMPLE = [{"id": "rucksack-blue", "pieces": 12}, {"id": "tent-2", "pieces": 3}, {"id": "stove", "pieces": 40}]


def handler(_event, _context):
    if "STOCK_URL" not in os.environ and "SAMPLE_STOCK" not in os.environ:
        raise RuntimeError("there is no warehouse to ask, and invented numbers are not allowed here")
    products = ask() if "STOCK_URL" in os.environ else SAMPLE
    low = int(os.environ["LOW_BELOW"])
    table = boto3.resource("dynamodb").Table(os.environ["STOCK_TABLE"])
    with table.batch_writer(overwrite_by_pkeys=["id"]) as batch:
        for product in products:
            pieces = int(product["pieces"])
            # The pipe watches level, and tells purchasing when it changes to low.
            batch.put_item({"id": product["id"], "pieces": pieces, "level": "low" if pieces < low else "ok"})
    return {"products": len(products)}


def ask():
    secret = boto3.client("secretsmanager").get_secret_value(SecretId=os.environ["STOCK_SECRET_ARN"])
    login = json.loads(secret["SecretString"])
    token = base64.b64encode(f"{login['user']}:{login['password']}".encode()).decode()
    request = urllib.request.Request(os.environ["STOCK_URL"], headers={"authorization": f"Basic {token}"})
    with urllib.request.urlopen(request, timeout=30) as answer:
        return json.load(answer)
