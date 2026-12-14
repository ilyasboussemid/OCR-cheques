from datetime import datetime, timezone
import json
import os
import uuid
import boto3

s3 = boto3.client("s3")
dynamodb = boto3.resource("dynamodb")

S3_BUCKET = os.environ["S3_BUCKET"]
DYNAMODB_TABLE = os.environ["DYNAMODB_TABLE"]
table = dynamodb.Table(DYNAMODB_TABLE)

ALLOWED_CONTENT_TYPES = {
    "image/jpeg": "jpg",
    "image/jpg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
}


def lambda_handler(event, context):
    body = event.get("body") or "{}"
    if isinstance(body, str):
        try:
            body = json.loads(body)
        except json.JSONDecodeError:
            body = {}

    content_type = body.get("content_type", "image/jpeg").lower()
    if content_type not in ALLOWED_CONTENT_TYPES:
        return {
            "statusCode": 400,
            "headers": {"Content-Type": "application/json"},
            "body": json.dumps({"error": f"Content-Type non supporte : {content_type}"}),
        }

    ext = ALLOWED_CONTENT_TYPES[content_type]
    transaction_id = str(uuid.uuid4())
    key = f"uploads/{transaction_id}.{ext}"

    presigned_url = s3.generate_presigned_url(
        ClientMethod="put_object",
        Params={
            "Bucket": S3_BUCKET,
            "Key": key,
            "ContentType": content_type,
        },
        ExpiresIn=300,
    )

    table.put_item(
        Item={
            "transaction_id": transaction_id,
            "bucket": S3_BUCKET,
            "image_key": key,
            "status": "PENDING",
            "processed_at": datetime.now(timezone.utc).replace(tzinfo=None).isoformat(),
        }
    )

    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(
            {
                "transaction_id": transaction_id,
                "upload_url": presigned_url,
                "key": key,
                "content_type": content_type,
                "expires_in": 300,
            }
        ),
    }
