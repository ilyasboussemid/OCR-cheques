import os
import re
import boto3
import cv2
import numpy as np
import pytesseract

REGION = os.environ.get("AWS_S3_REGION", os.environ.get("AWS_REGION", "eu-west-3"))
s3 = boto3.client("s3", region_name=REGION)


def preprocess_image(image_bytes):
    np_arr = np.frombuffer(image_bytes, np.uint8)
    img = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
    if img is None:
        raise ValueError("Impossible de decoder l'image fournie depuis S3.")

    img = cv2.resize(img, None, fx=2, fy=2, interpolation=cv2.INTER_CUBIC)
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    return clahe.apply(gray)


def extract_cheque_fields(text):
    # 1. Montant numerique
    amount_match = re.search(
        r"(?:#|\b)(\d{1,3}(?:[\s.]\d{3})*)\s*[.,]\s*(\d{2})(?:#|\b|\s*(?:DH|MAD|EUR|\u20ac))?",
        text,
        re.IGNORECASE,
    )
    if amount_match:
        int_part = amount_match.group(1).replace(" ", "")
        dec_part = amount_match.group(2)
        amount = f"{int_part}.{dec_part}"
    else:
        space_amount = re.search(r"\b(\d{2,4})\s+(\d{2})\b", text)
        amount = f"{space_amount.group(1)}.{space_amount.group(2)}" if space_amount else "0.00"

    # 2. Beneficiaire (ordre de -> "a <Prenom Nom>" -> civilite/societe)
    benef_match = re.search(
        r"(?:ordre\s+de|b[\u00e9e]n[\u00e9e]ficiaire)[ \t]*[:\-]?[ \t]*([A-Za-z\u00c0-\u00ff][A-Za-z\u00c0-\u00ff.\-']*(?:[ \t]+[A-Za-z\u00c0-\u00ff][A-Za-z\u00c0-\u00ff.\-']*){0,4})",
        text,
        re.IGNORECASE,
    )
    if not benef_match:
        benef_match = re.search(
            r"(?:^|\n)[ \t]*[\u00e0a](?:[ \t]*[:\-][ \t]*|[ \t]+)(?:[0-9\u00a9\u00ae@]+[ \t]+)?([A-Za-z\u00c0-\u00ff][A-Za-z\u00c0-\u00ff.\-']+(?:[ \t]+[A-Za-z\u00c0-\u00ff][A-Za-z\u00c0-\u00ff.\-']+){1,4})",
            text,
            re.IGNORECASE,
        )
    if not benef_match:
        benef_match = re.search(
            r"\b((?:Mr|M\.|Mme|Mlle|Monsieur|Madame|Dr|SARL|SAS|SA|STE)\.?(?:[ \t]+[A-Za-z\u00c0-\u00ff][A-Za-z\u00c0-\u00ff.\-']+){1,4})",
            text,
            re.IGNORECASE,
        )
    beneficiary = benef_match.group(1).strip() if benef_match else "NON_DETECTE"

    # 3. Date (accepte "_29/12/2020", "LE29/12/2020" ou date en lettres)
    date_match = re.search(
        r"(?<!\d)(\d{1,2}[ \t]*[/.\-][ \t]*\d{1,2}[ \t]*[/.\-][ \t]*(?:(?:19|20)\d{2}|\d{2}))(?!\d)",
        text,
    )
    if not date_match:
        date_match = re.search(
            r"(?<!\d)(\d{1,2}[ \t]+[A-Za-z\u00c0-\u00ff]{3,10}[ \t]+20\d{2})(?!\d)",
            text,
            re.IGNORECASE,
        )
    date_val = (
        re.sub(r"[ \t]*([/.\-])[ \t]*", r"\1", date_match.group(1).strip())
        if date_match
        else "NON_DETECTE"
    )

    # 4. Ligne CMC7
    cmc7_match = re.search(r"([0-9][0-9\s\-]{15,38}[0-9])", text)
    cmc7 = re.sub(r"\s+", " ", cmc7_match.group(1)).strip() if cmc7_match else "NON_DETECTE"

    return {
        "AMOUNT_NUM": amount,
        "BENEFICIARY": beneficiary,
        "DATE": date_val,
        "CMC7": cmc7,
    }


def build_textract_compatible_response(fields):
    blocks = []
    for idx, (alias, value) in enumerate(fields.items(), start=1):
        ans_id = f"ans-{idx}"
        confidence = 92.5 if value not in ("0.00", "NON_DETECTE") else 40.0
        blocks.append({
            "BlockType": "QUERY",
            "Id": f"qry-{idx}",
            "Query": {"Text": alias, "Alias": alias},
            "Relationships": [{"Type": "ANSWER", "Ids": [ans_id]}],
        })
        blocks.append({
            "BlockType": "QUERY_RESULT",
            "Id": ans_id,
            "Text": value,
            "Confidence": confidence,
        })
    return {"Blocks": blocks}


def lambda_handler(event, context):
    bucket = event.get("bucket")
    key = event.get("key")
    transaction_id = event.get("transaction_id", "default-tx")

    obj = s3.get_object(Bucket=bucket, Key=key)
    image_bytes = obj["Body"].read()

    processed_img = preprocess_image(image_bytes)
    raw_text = pytesseract.image_to_string(processed_img, lang="fra+eng", config="--psm 6")
    fields = extract_cheque_fields(raw_text)

    if any(v in ("0.00", "NON_DETECTE") for v in fields.values()):
        raw_text_11 = pytesseract.image_to_string(processed_img, lang="fra+eng", config="--psm 11")
        fallback_fields = extract_cheque_fields(raw_text_11)
        for k, v in fields.items():
            if v in ("0.00", "NON_DETECTE") and fallback_fields[k] not in ("0.00", "NON_DETECTE"):
                fields[k] = fallback_fields[k]
        raw_text = f"{raw_text}\n---PSM11---\n{raw_text_11}"

    return {
        "status": event.get("status", "VALIDATED"),
        "bucket": bucket,
        "key": key,
        "transaction_id": transaction_id,
        "raw_text": raw_text,
        "TextractResult": build_textract_compatible_response(fields),
    }