"""Send news to the screen of one customer, over AppSync Events."""

import json
import os
import urllib.request

import boto3
from botocore.auth import SigV4Auth
from botocore.awsrequest import AWSRequest


def tell(customer_id, news):
    session = boto3.Session()
    address = f"https://{os.environ['LIVE_HOST']}/event"
    body = json.dumps({"channel": f"/orders/{customer_id}", "events": [json.dumps(news)]})
    request = AWSRequest("POST", address, data=body, headers={"content-type": "application/json"})
    SigV4Auth(session.get_credentials().get_frozen_credentials(), "appsync", session.region_name).add_auth(request)
    with urllib.request.urlopen(urllib.request.Request(address, body.encode(), dict(request.headers)), timeout=5) as answer:
        answer.read()
