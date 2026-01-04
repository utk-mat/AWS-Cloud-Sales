import csv
import io
import json
import logging
import os
from typing import Any, Dict, List, Tuple

import boto3
from botocore.exceptions import BotoCoreError, ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

S3_BUCKET_ENV = "S3_BUCKET_NAME"
S3_KEY_ENV = "S3_OBJECT_KEY"


def _get_s3_client():
    return boto3.client("s3")


def _load_csv_from_s3(bucket: str, key: str) -> List[Dict[str, str]]:
    """
    Load CSV from S3 into a list of dict rows.
    """
    s3 = _get_s3_client()
    try:
        response = s3.get_object(Bucket=bucket, Key=key)
        body = response["Body"].read().decode("utf-8-sig")
    except (BotoCoreError, ClientError) as exc:
        logger.exception("Failed to read CSV from S3: bucket=%s key=%s", bucket, key)
        raise RuntimeError(f"Error reading CSV from S3: {exc}") from exc

    reader = csv.DictReader(io.StringIO(body))
    rows = [row for row in reader]
    logger.info("Loaded %d rows from S3 CSV", len(rows))
    return rows


def _parse_float_safe(value: str) -> float:
    if value is None:
        return 0.0
    value = str(value).strip()
    if not value:
        return 0.0
    try:
        # Remove commas if present
        value = value.replace(",", "")
        return float(value)
    except (ValueError, TypeError):
        return 0.0


def _is_cancelled(status: str) -> bool:
    if not status:
        return False
    s = status.strip().lower()
    return "cancelled" in s or "returned" in s


def compute_kpis(rows: List[Dict[str, str]]) -> Dict[str, Any]:
    """
    Compute KPIs from CSV rows.

    Expected columns (based on provided sample):
    - 'Status'
    - 'Amount'
    - 'ship-state'
    """
    total_revenue = 0.0
    total_orders = 0
    revenue_by_state: Dict[str, float] = {}
    revenue_by_status: Dict[str, float] = {}

    for row in rows:
        status = row.get("Status", "") or row.get("status", "")
        amount = _parse_float_safe(row.get("Amount") or row.get("amount"))
        state = row.get("ship-state") or row.get("ship_state") or "UNKNOWN"

        if _is_cancelled(status):
            # Treat cancelled orders as zero revenue and skip count
            continue

        total_orders += 1
        total_revenue += amount

        # Group by state
        state_key = (state or "UNKNOWN").strip() or "UNKNOWN"
        revenue_by_state[state_key] = revenue_by_state.get(state_key, 0.0) + amount

        # Group by status
        status_key = (status or "UNKNOWN").strip() or "UNKNOWN"
        revenue_by_status[status_key] = revenue_by_status.get(status_key, 0.0) + amount

    # Determine top state by revenue
    top_state: Tuple[str, float] = ("N/A", 0.0)
    if revenue_by_state:
        top_state = max(revenue_by_state.items(), key=lambda kv: kv[1])

    kpis = {
        "total_revenue": round(total_revenue, 2),
        "total_orders": total_orders,
        "top_state_by_revenue": {
            "state": top_state[0],
            "revenue": round(top_state[1], 2),
        },
        "revenue_by_status": {k: round(v, 2) for k, v in revenue_by_status.items()},
    }

    logger.info("Computed KPIs: %s", json.dumps(kpis))
    return kpis


def _build_response(status_code: int, body: Dict[str, Any]) -> Dict[str, Any]:
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
        },
        "body": json.dumps(body),
    }


def lambda_handler(event: Dict[str, Any], context: Any) -> Dict[str, Any]:
    """
    Entry point for both:
    - API Gateway HTTP events
    - EventBridge scheduled events
    """
    logger.info("Received event: %s", json.dumps(event))

    bucket = os.environ.get(S3_BUCKET_ENV)
    key = os.environ.get(S3_KEY_ENV)

    if not bucket or not key:
        logger.error("Missing S3 configuration in environment variables")
        body = {
            "status": "error",
            "message": "S3_BUCKET_NAME and S3_OBJECT_KEY must be configured",
        }
        # If invoked from API Gateway, return HTTP error; for schedule it's also fine.
        return _build_response(500, body)

    # Load data & compute KPIs
    try:
        rows = _load_csv_from_s3(bucket, key)
        kpis = compute_kpis(rows)
    except Exception as exc:  # pylint: disable=broad-except
        logger.exception("Failed to compute KPIs from S3 CSV")
        return _build_response(
            500,
            {
                "status": "error",
                "message": f"Failed to compute KPIs: {exc}",
            },
        )

    result_body = {
        "status": "ok",
        "kpis": kpis,
        "source": {
            "s3_bucket": bucket,
            "s3_object_key": key,
        },
    }

    # Distinguish between API Gateway HTTP and EventBridge schedule
    if "requestContext" in event:
        # API Gateway HTTP invocation
        return _build_response(200, result_body)

    # EventBridge or other non-HTTP invocation:
    # Just return a simple JSON (not strictly used) – KPIs are logged already.
    logger.info("Scheduled invocation completed successfully")
    return {
        "status": "ok",
        "kpis": kpis,
        "invocation_type": "scheduled",
    }


if __name__ == "__main__":
    """
    Allow local test execution:
    - Uses environment variables for S3 bucket/key.
    """
    test_event: Dict[str, Any] = {
        "source": "local-test",
        "detail-type": "ManualTest",
    }
    response = lambda_handler(test_event, context=None)
    print(json.dumps(response, indent=2))


