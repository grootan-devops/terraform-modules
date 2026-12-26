"""Login to the database with IAM: a token for 15 minutes in place of a password."""

import os
import ssl
from pathlib import Path

import boto3
import pg8000.native


def connect():
    host, port, user = os.environ["DATABASE_HOST"], int(os.environ["DATABASE_PORT"]), os.environ["DATABASE_USER"]
    trust = ssl.create_default_context()
    # The certificate of the database itself is from the authority of RDS, the one of the proxy from a public one.
    bundle = Path(__file__).with_name("rds-certificates.pem")
    if bundle.is_file():
        trust.load_verify_locations(bundle)
    token = boto3.client("rds").generate_db_auth_token(DBHostname=host, Port=port, DBUsername=user)
    return pg8000.native.Connection(user, host=host, port=port, database=os.environ["DATABASE_NAME"], password=token, ssl_context=trust)
