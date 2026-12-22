"""Gateway tool: search one Bedrock knowledge base and return the matching passages.

The gateway passes the tool arguments as the event. Zip this file as query_knowledge_base.zip.
"""

import os

import boto3

MAX_RESULTS = 10

client = boto3.client("bedrock-agent-runtime")


def handler(event, context):
    query = str(event.get("query") or "").strip()
    if not query:
        return {"error": "query is required"}
    try:
        wanted = int(event.get("max_results") or 5)
    except (TypeError, ValueError):
        wanted = 5

    response = client.retrieve(
        knowledgeBaseId=os.environ["KNOWLEDGE_BASE_ID"],
        retrievalQuery={"text": query},
        retrievalConfiguration={
            "vectorSearchConfiguration": {"numberOfResults": max(1, min(wanted, MAX_RESULTS))}
        },
    )
    return {
        "results": [
            {
                "text": result["content"].get("text", ""),
                "source": result.get("location", {}).get("s3Location", {}).get("uri"),
                "score": result.get("score"),
            }
            for result in response["retrievalResults"]
        ]
    }
