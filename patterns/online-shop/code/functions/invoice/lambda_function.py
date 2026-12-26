"""Write the invoice of each paid order, mail the link, and tell the browser of the customer."""

import html
import json
import os

import boto3

from live import tell

s3, mail = boto3.client("s3"), boto3.client("sesv2")


def handler(event, _context):
    failed = []
    for record in event["Records"]:
        try:
            write(json.loads(record["body"])["detail"])
        except Exception as error:  # One bad order must not stop the others.
            print(json.dumps({"level": "ERROR", "message": str(error), "message_id": record["messageId"]}))
            failed.append({"itemIdentifier": record["messageId"]})
    return {"batchItemFailures": failed}


def write(order):
    rows = "".join(
        f"<tr><td>{html.escape(line['name'])}</td><td>{int(line['pieces'])}</td><td>{html.escape(str(line['price']))}</td></tr>"
        for line in order["lines"]
    )
    page = f"<h1>Invoice {html.escape(order['order_id'])}</h1><table>{rows}</table><p>Total: {html.escape(str(order['total']))}</p>"
    s3.put_object(
        Bucket=os.environ["INVOICES_BUCKET"], Key=f"invoices/{order['customer_id']}/{order['order_id']}.html",
        Body=page.encode(), ContentType="text/html; charset=utf-8",
    )
    # The link goes to the shop and not to the bucket: the shop asks for a login first.
    link = f"{os.environ['SHOP_URL']}/orders/{order['order_id']}/invoice"
    mail.send_email(
        FromEmailAddress=os.environ["MAIL_FROM"], Destination={"ToAddresses": [order["email"]]},
        ConfigurationSetName=os.environ["MAIL_CONFIGURATION_SET"],
        Content={"Template": {
            "TemplateName": os.environ["MAIL_TEMPLATE"], "TemplateData": json.dumps({"order": order["order_id"], "link": link}),
        }},
    )
    tell(order["customer_id"], {"order_id": order["order_id"], "news": "invoice"})
