from datetime import datetime, timezone
import os
import boto3

dynamodb = boto3.resource("dynamodb")
TABLE_NAME = os.environ["DYNAMODB_TABLE"]
table = dynamodb.Table(TABLE_NAME)


def lambda_handler(event, context):
    now_iso = datetime.now(timezone.utc).replace(tzinfo=None).isoformat()

    item = {
        "transaction_id": str(event.get("transaction_id", "")),
        "amount_num": str(event.get("amount_num", "0.00")),
        "beneficiary": str(event.get("beneficiary", "NON_DETECTE")),
        "bucket": str(event.get("bucket", "")),
        "cmc7": str(event.get("cmc7", "NON_DETECTE")),
        "confidence_score": str(event.get("confidence_score", "0.0")),
        "date": str(event.get("date", "NON_DETECTE")),
        "image_key": str(event.get("image_key", "")),
        "processed_at": now_iso,
        "status": str(event.get("status", "PROCESSED")),
    }

    table.put_item(Item=item)

    return {
        "saved": True,
        "item": item,
    }
