"""Say where an order is. Two callers, and each must prove that it may know:

- The phone app over the HTTP API, with the token of the customer. Verified Permissions decides.
- The assistant, with the number of the order and the postcode of the delivery, as the customer typed them.
"""

import json
import os

import boto3

from database import connect

rights = boto3.client("verifiedpermissions")


def handler(event, _context):
    if "requestContext" in event:
        return for_customer(event)
    order = read(event.get("order_id", ""))
    if not order or plain(order["postcode"]) != plain(event.get("postcode", "")):
        # The same answer for both, so nobody finds out which numbers exist.
        return {"found": False}
    return {"found": True, "state": order["state"], "day": order["day"]}


def for_customer(event):
    order_id = event["pathParameters"]["id"]
    order = read(order_id)
    if not order or not allowed(event, order_id, order["customer_id"]):
        return {"statusCode": 404, "body": json.dumps({"message": "not found"})}
    return {"statusCode": 200, "headers": {"content-type": "application/json"}, "body": json.dumps({"state": order["state"], "day": order["day"]})}


def allowed(event, order_id, owner):
    pool = event["requestContext"]["authorizer"]["jwt"]["claims"]["iss"].rpartition("/")[2]
    order = {"entityType": "Shop::Order", "entityId": order_id}
    answer = rights.is_authorized_with_token(
        policyStoreId=os.environ["POLICY_STORE_ID"],
        accessToken=event["headers"]["authorization"].removeprefix("Bearer "),
        action={"actionType": "Shop::Action", "actionId": "ViewOrder"},
        resource=order,
        entities={"entityList": [{
            "identifier": order,
            "attributes": {"owner": {"entityIdentifier": {"entityType": "Shop::User", "entityId": f"{pool}|{owner}"}}},
        }]},
    )
    return answer["decision"] == "ALLOW"


def read(order_id):
    database = connect()
    try:
        found = database.run("SELECT customer_id, postcode, state, day FROM orders WHERE id = :id", id=order_id)
    finally:
        database.close()
    if not found:
        return None
    customer_id, postcode, state, day = found[0]
    return {"customer_id": customer_id, "postcode": postcode, "state": state, "day": str(day)}


def plain(postcode):
    return "".join(postcode.split()).upper()
