"""Say if a postal address can be right: GET /?country=DE&postcode=10115. Every account of the company may ask, over VPC Lattice."""

import json
import re

POSTCODES = {
    "AT": r"\d{4}", "CH": r"\d{4}", "DE": r"\d{5}", "FR": r"\d{5}", "GB": r"[A-Z]{1,2}\d[A-Z\d]? ?\d[A-Z]{2}", "IE": r"[A-Z]\d[\dW] ?[A-Z\d]{4}",
    "IN": r"[1-9]\d{5}", "US": r"\d{5}(-\d{4})?",
}


def handler(event, _context):
    asked = event.get("queryStringParameters") or {}
    # Lattice sends each value as a list.
    country, postcode = (one(asked.get(name)).strip().upper() for name in ("country", "postcode"))
    if country not in POSTCODES:
        return answer(400, {"message": f"country must be one of {', '.join(POSTCODES)}"})
    return answer(200, {"possible": bool(re.fullmatch(POSTCODES[country], postcode))})


def one(value):
    return str(value[0] if isinstance(value, list) and value else value or "")


def answer(status, body):
    return {"statusCode": status, "headers": {"content-type": "application/json"}, "body": json.dumps(body)}
