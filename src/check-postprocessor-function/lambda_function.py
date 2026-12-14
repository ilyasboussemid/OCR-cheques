import re


def clean_amount(raw_val):
    if not raw_val:
        return "0.00"
    cleaned = re.sub(r"[^0-9.,]", "", str(raw_val)).replace(",", ".")
    match = re.search(r"\d+(?:\.\d{1,2})?", cleaned)
    return f"{float(match.group(0)):.2f}" if match else "0.00"


def lambda_handler(event, context):
    blocks = event.get("TextractResult", {}).get("Blocks", [])
    answers_by_id = {
        b["Id"]: b for b in blocks if b.get("BlockType") == "QUERY_RESULT"
    }

    extracted = {}
    confidences = []

    for block in blocks:
        if block.get("BlockType") == "QUERY":
            alias = block.get("Query", {}).get("Alias", "")
            rels = block.get("Relationships", [])
            answer_text = "NON_DETECTE"
            for rel in rels:
                if rel.get("Type") == "ANSWER" and rel.get("Ids"):
                    ans_block = answers_by_id.get(rel["Ids"][0], {})
                    answer_text = ans_block.get("Text", "NON_DETECTE")
                    if "Confidence" in ans_block:
                        confidences.append(float(ans_block["Confidence"]))
            if alias:
                extracted[alias] = answer_text.strip() if answer_text else "NON_DETECTE"

    avg_confidence = round(sum(confidences) / len(confidences), 2) if confidences else 0.0

    return {
        "transaction_id": event.get("transaction_id"),
        "bucket": event.get("bucket"),
        "image_key": event.get("key"),
        "amount_num": clean_amount(extracted.get("AMOUNT_NUM")),
        "beneficiary": extracted.get("BENEFICIARY", "NON_DETECTE") or "NON_DETECTE",
        "date": extracted.get("DATE", "NON_DETECTE") or "NON_DETECTE",
        "cmc7": extracted.get("CMC7", "NON_DETECTE") or "NON_DETECTE",
        "confidence_score": str(avg_confidence),
        "status": "PROCESSED",
    }
