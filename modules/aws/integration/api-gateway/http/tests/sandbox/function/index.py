import base64
import os
import socket
import ssl
import time
import urllib.error
import urllib.parse
import urllib.request


def handler(event, context):
    if "call" in event:
        time.sleep(15)
        url = event["call"]
        return websocket(url, event["message"]) if url.startswith("wss://") else http(url)
    if "methodArn" in event:
        statement = {"Effect": "Allow", "Action": "execute-api:Invoke", "Resource": event["methodArn"]}
        return {"principalId": "sandbox", "policyDocument": {"Version": "2012-10-17", "Statement": [statement]}}
    if event.get("type") == "REQUEST":
        return {"isAuthorized": True}
    return {"statusCode": 200, "body": "ok"}


def http(url):
    request = urllib.request.Request(url, headers={"Authorization": "test"})
    try:
        with urllib.request.urlopen(request, timeout=20) as answer:
            return {"status": answer.status, "body": ""}
    except urllib.error.HTTPError as error:
        return {"status": error.code, "body": ""}


def websocket(url, message):
    address = urllib.parse.urlsplit(url)
    connection = socket.create_connection((address.hostname, 443), 20)
    connection = ssl.create_default_context().wrap_socket(connection, server_hostname=address.hostname)
    lines = [
        f"GET {address.path}?{address.query} HTTP/1.1",
        f"Host: {address.hostname}",
        "Upgrade: websocket",
        "Connection: Upgrade",
        f"Sec-WebSocket-Key: {base64.b64encode(os.urandom(16)).decode()}",
        "Sec-WebSocket-Version: 13",
    ]
    connection.sendall(("\r\n".join(lines) + "\r\n\r\n").encode())
    stream = connection.makefile("rb")
    status = int(stream.readline().split()[1])
    while stream.readline().strip():
        pass
    if status != 101:
        return {"status": status, "body": ""}
    data = message.encode()
    mask = os.urandom(4)
    masked = bytes(byte ^ mask[index % 4] for index, byte in enumerate(data))
    connection.sendall(bytes([0x81, 0x80 | len(data)]) + mask + masked)
    size = stream.read(2)[1]
    return {"status": status, "body": stream.read(size).decode()}
