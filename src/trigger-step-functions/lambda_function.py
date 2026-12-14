import json
import os
import re
import urllib.parse
import uuid
import boto3

sfn = boto3.client("stepfunctions")
STATE_MACHINE_ARN = os.environ["STATE_MACHINE_ARN"]

UUID_PATTERN = re.compile(
    r"([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})"
)


def extract_transaction_id(key):
    filename = os.path.basename(key)
    match = UUID_PATTERN.search(filename)
    return match.group(1) if match else str(uuid.uuid4())


def lambda_handler(event, context):
    started_executions = []

    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])

        if key.endswith("/"):
            continue

        transaction_id = extract_transaction_id(key)
        execution_name = f"cheque-{transaction_id[:8]}-{uuid.uuid4().hex[:6]}"

        payload = {
            "bucket": bucket,
            "key": key,
            "transaction_id": transaction_id,
        }

        resp = sfn.start_execution(
            stateMachineArn=STATE_MACHINE_ARN,
            name=execution_name,
            input=json.dumps(payload),
        )
        started_executions.append(
            {
                "transaction_id": transaction_id,
                "executionArn": resp["executionArn"],
            }
        )

    return {
        "statusCode": 200,
        "started": started_executions,
    }
