"""Take messages of the payment company, and pay back a return.

Two callers: the HTTP API with a signed message, and the workflow of the returns with {"action": "refund", "order": "<number>"}.
"""

import base64
import hashlib
import hmac
import json
import os
from functools import cache

import boto3

from database import connect
from live import tell

events, secrets = boto3.client("events"), boto3.client("secretsmanager")


@cache
def signing_key():
    return json.loads(secrets.get_secret_value(SecretId=os.environ["PAYMENT_SECRET_ARN"])["SecretString"])["signing_key"].encode()


def handler(event, _context):
    if event.get("action") == "refund":
        # Here your code tells the payment company to pay back. It must accept the same order twice: the workflow tries again.
        finish(event["order"], "refunded", "OrderRefunded")
        return {"order": event["order"], "state": "refunded"}

    body = event.get("body") or ""
    body = base64.b64decode(body) if event.get("isBase64Encoded") else body.encode()
    signature = event.get("headers", {}).get("x-signature", "")
    # Without the right signature nothing of the message is read.
    if not hmac.compare_digest(hmac.new(signing_key(), body, hashlib.sha256).hexdigest(), signature):
        return {"statusCode": 401, "body": "wrong signature"}
    message = json.loads(body)
    if message.get("state") == "paid":
        finish(message["order_id"], "paid", "OrderPaid")
    return {"statusCode": 204}


def finish(order_id, state, kind):
    database = connect()
    try:
        # The order changes only when the event is out, so nothing gets lost between the two.
        database.run("START TRANSACTION")
        # Only the first message changes the row, so a second one starts nothing.
        found = database.run(
            "UPDATE orders SET state = :state WHERE id = :id AND state <> :state RETURNING customer_id, email, lines, total, day",
            state=state, id=order_id,
        )
        if not found:
            return
        customer_id, email, lines, total, day = found[0]
        send(kind, {"order_id": order_id, "customer_id": customer_id, "email": email, "lines": lines, "total": str(total), "day": str(day)})
        database.run("COMMIT")
    finally:
        database.close()
    tell(customer_id, {"order_id": order_id, "news": state})


def send(kind, order):
    answer = events.put_events(Entries=[{
        "EventBusName": os.environ["EVENT_BUS"], "Source": "shop.payment", "DetailType": kind, "Detail": json.dumps({"type": kind, **order}),
    }])
    if answer["FailedEntryCount"]:
        raise RuntimeError(f"the event of order {order['order_id']} was refused: {answer['Entries'][0].get('ErrorCode')}")
