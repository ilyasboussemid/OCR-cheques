import os
import boto3

s3 = boto3.client("s3")
ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".tiff", ".bmp"}
MAX_FILE_SIZE_BYTES = 10 * 1024 * 1024  # 10 MB


def lambda_handler(event, context):
    bucket = event.get("bucket")
    key = event.get("key")
    transaction_id = event.get("transaction_id")

    if not bucket or not key or not transaction_id:
        raise ValueError("Champs requis manquants : bucket, key ou transaction_id.")

    _, ext = os.path.splitext(key.lower())
    if ext not in ALLOWED_EXTENSIONS:
        raise ValueError(f"Extension non supportee : {ext}. Formats acceptes : {sorted(ALLOWED_EXTENSIONS)}")

    head = s3.head_object(Bucket=bucket, Key=key)
    size = head.get("ContentLength", 0)
    if size <= 0 or size > MAX_FILE_SIZE_BYTES:
        raise ValueError(f"Taille de fichier invalide : {size} octets (max {MAX_FILE_SIZE_BYTES}).")

    return {
        "status": "VALIDATED",
        "bucket": bucket,
        "key": key,
        "transaction_id": transaction_id,
        "file_size": size,
    }
