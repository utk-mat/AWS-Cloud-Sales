## Sales ETL Analytics API (AWS Lambda + API Gateway)

This project exposes aggregated Amazon sales KPIs as a **serverless analytics API** on AWS.

It assumes your **ETL output (CSV)** is stored in **Amazon S3** and provides:

- **AWS Lambda** (Python) that:
  - Reads the CSV from S3.
  - Computes KPIs such as total revenue and top-performing region.
  - Returns JSON via **API Gateway** (HTTP API).
  - Logs results to **CloudWatch Logs**.
- **EventBridge scheduled trigger** to run KPI calculations on a schedule (e.g., every 15 minutes) and log results.
- **AWS CLI deployment script** (no Terraform required) to deploy all AWS resources.

---

## 1. Project structure

```text
Week4_AWS/
  README.md
  requirements.txt
  deploy.sh              # AWS CLI deployment script
  lambda/
    handler.py
  terraform/             # Optional: Terraform IaC (alternative to deploy.sh)
    main.tf
    variables.tf
    outputs.tf
```

---

## 2. Prerequisites

- AWS account with permissions to manage:
  - Lambda, IAM, CloudWatch Logs, EventBridge, API Gateway, S3.
- **AWS CLI installed and configured** (`aws --version`, then `aws configure`).
- **Python 3.10+** and `pip` (for packaging Lambda dependencies).
- **zip** command (usually pre-installed on macOS/Linux).

---

## 3. Configure ETL output in S3

1. Create (or reuse) an S3 bucket, for example: `my-sales-etl-bucket`.
2. Upload your ETL output CSV to S3, e.g.:
   - Local file: `Amazon Sale Report(in).csv`
   - S3 key: `Amazon Sale Report(in).csv` (or any path you prefer)
3. Note:
   - **Bucket name** (e.g., `my-sales-etl-bucket`)
   - **Object key** (e.g., `Amazon Sale Report(in).csv`)
   - **AWS Region** (e.g., `us-east-1`, `ap-south-1`)

You will provide these to the deployment script.

---

## 4. AWS CLI Deployment (Recommended - No Terraform Required)

The `deploy.sh` script automates the entire deployment using AWS CLI.

### Quick Start

1. **Make the script executable:**
   ```bash
   chmod +x deploy.sh
   ```

2. **Set your S3 bucket name and run:**
   ```bash
   export S3_BUCKET_NAME=your-bucket-name
   export AWS_REGION=us-east-1  # Optional, defaults to us-east-1
   ./deploy.sh
   ```

   Or edit the script directly to set `S3_BUCKET_NAME` and other variables at the top.

### Configuration Options

You can customize the deployment by setting environment variables:

```bash
export S3_BUCKET_NAME=my-sales-etl-bucket
export S3_OBJECT_KEY="Amazon Sale Report(in).csv"  # Default if not set
export AWS_REGION=ap-south-1                        # Default: us-east-1
export PROJECT_NAME=sales-analytics                 # Default: sales-analytics
export SCHEDULE_EXPRESSION="rate(15 minutes)"      # Default: rate(15 minutes)

./deploy.sh
```

### What the Script Does

The deployment script will:

1. ✅ Package your Lambda function (installs dependencies, creates zip)
2. ✅ Create IAM role and policies for Lambda execution
3. ✅ Create/update Lambda function with your S3 configuration
4. ✅ Create API Gateway HTTP API with `GET /kpis` endpoint
5. ✅ Create EventBridge schedule rule (default: every 15 minutes)
6. ✅ Configure all necessary permissions

### Deployment Output

After successful deployment, you'll see:

```
=== Deployment Complete! ===

Deployment Summary:
  Lambda Function: sales-analytics-lambda
  API Endpoint: https://xxxxx.execute-api.us-east-1.amazonaws.com/prod/kpis
  EventBridge Rule: sales-analytics-schedule (rate(15 minutes))

Test your API:
  curl "https://xxxxx.execute-api.us-east-1.amazonaws.com/prod/kpis"
```

**Save the API Endpoint URL** - you'll need it for testing and deliverables!

---

## 4a. Alternative: Terraform Deployment

If you prefer Terraform, you can use the `terraform/` directory instead:

```bash
cd terraform
terraform init
terraform apply \
  -var="aws_region=ap-south-1" \
  -var="project_name=sales-analytics" \
  -var="s3_bucket_name=my-sales-etl-bucket" \
  -var="s3_object_key=Amazon Sale Report(in).csv"
```

---

## 5. Updating the Deployment

If you need to update the Lambda code or configuration:

1. **Update code**: Edit `lambda/handler.py`
2. **Redeploy**: Run `./deploy.sh` again (it will update existing resources)
3. **Or update manually**:
   ```bash
   # Package Lambda
   cd lambda
   pip install -r ../requirements.txt -t .
   zip -r ../build/lambda.zip .
   cd ..
   
   # Update Lambda function
   aws lambda update-function-code \
     --function-name sales-analytics-lambda \
     --zip-file fileb://build/lambda.zip
   ```

---

## 6. Lambda handler behavior

The single Lambda function supports two types of invocations:

- **HTTP (API Gateway)**:
  - Triggered by REST/HTTP call.
  - Returns JSON body with KPIs.
- **Scheduled (EventBridge)**:
  - Triggered on a cron/interval schedule.
  - Computes the same KPIs but only logs them to CloudWatch, and returns a simple status object (used internally).

Key KPIs returned:

- **`total_revenue`** – sum of `Amount` for non-cancelled orders.
- **`total_orders`** – count of non-cancelled orders.
- **`top_state_by_revenue`** – `ship-state` with maximum revenue.
- **`revenue_by_status`** – revenue breakdown per `Status`.

---

## 7. Testing the API

1. After deployment, copy the `API Endpoint` from the deployment script output.
2. Call the endpoint (GET) using curl or a browser:

```bash
curl "<api_endpoint_url>"
```

Example JSON response:

```json
{
  "status": "ok",
  "kpis": {
    "total_revenue": 123456.78,
    "total_orders": 987,
    "top_state_by_revenue": {
      "state": "MAHARASHTRA",
      "revenue": 54321.0
    },
    "revenue_by_status": {
      "Shipped": 80000.0,
      "Shipped - Delivered to Buyer": 30000.0,
      "Cancelled": 0.0
    }
  },
  "source": {
    "s3_bucket": "my-sales-etl-bucket",
    "s3_object_key": "etl/amazon_sales.csv"
  }
}
```

---

## 8. Logs and schedule

- **CloudWatch Logs**:
  - Log group: `/aws/lambda/<lambda_function_name>`
  - Contains:
    - Invocation details
    - KPI values
    - Errors (if any)
- **EventBridge schedule**:
  - Rule name: `<project_name>-schedule`
  - Default: runs **every 15 minutes** (configurable in Terraform).

---

## 9. Deliverables to capture (you will generate these)

Once you deploy this in your AWS account, you can collect:

- **Deployed function link**:
  - API URL from `api_endpoint_url` output (e.g., `https://xyz.execute-api.ap-south-1.amazonaws.com/prod/kpis`).
- **Code repo**:
  - Initialize a Git repository and push this folder to GitHub:
    ```bash
    cd /Users/utkarshbmathur/Blend_All_Projects/Week4_AWS
    git init
    git add .
    git commit -m "Sales ETL analytics API"
    git remote add origin <your-github-repo-url>
    git push -u origin main
    ```
- **Screenshots**:
  - AWS Lambda console showing:
    - Function configuration
    - Recent invocation logs (CloudWatch tab).
  - API test:
    - Browser or Postman/curl showing JSON response from the API.
  - CloudWatch Logs:
    - Log stream with KPI output from scheduled EventBridge runs.

---

## 10. Local testing (optional)

You can run the handler locally with a sample event:

```bash
pip install -r requirements.txt
export S3_BUCKET_NAME=my-sales-etl-bucket
export S3_OBJECT_KEY=etl/amazon_sales.csv

python -m lambda.handler
```

This will execute a local test run (simulating a scheduled invocation) and print the KPI JSON.

---

## 11. Clean up

To remove all AWS resources created by the deployment script:

```bash
# Delete Lambda function
aws lambda delete-function --function-name sales-analytics-lambda

# Delete API Gateway (get API ID first)
API_ID=$(aws apigatewayv2 get-apis --query "Items[?Name=='sales-analytics-api'].ApiId" --output text)
aws apigatewayv2 delete-api --api-id "$API_ID"

# Delete EventBridge rule
aws events delete-rule --name sales-analytics-schedule

# Delete IAM role and policy
aws iam detach-role-policy --role-name sales-analytics-lambda-role \
  --policy-arn arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):policy/sales-analytics-lambda-policy
aws iam delete-role --role-name sales-analytics-lambda-role
aws iam delete-policy --policy-arn arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):policy/sales-analytics-lambda-policy
```

**Note:** Make sure you also remove any test objects from S3 if no longer needed.


