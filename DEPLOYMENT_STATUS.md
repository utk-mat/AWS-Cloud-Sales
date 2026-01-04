# Deployment Status

## ✅ Successfully Deployed

All AWS resources have been successfully created:

1. **Lambda Function**: `sales-analytics-lambda`
   - ARN: `arn:aws:lambda:eu-north-1:195275662425:function:sales-analytics-lambda`
   - Runtime: Python 3.11
   - Environment Variables:
     - `S3_BUCKET_NAME`: `amazon-s3-demo-for-assignment`
     - `S3_OBJECT_KEY`: `Amazon Sale Report(in).csv`

2. **API Gateway**: `sales-analytics-api`
   - API ID: `kidlb288m0`
   - **API Endpoint URL**: `https://kidlb288m0.execute-api.eu-north-1.amazonaws.com/prod/kpis`
   - Route: `GET /kpis`
   - Stage: `prod`

3. **EventBridge Schedule**: `sales-analytics-schedule`
   - Schedule: Every 15 minutes
   - Target: Lambda function

4. **IAM Role**: `sales-analytics-lambda-role`
   - Has S3 read permissions for the specific object
   - Has CloudWatch Logs permissions

## ⚠️ Issue: S3 Access Denied

The Lambda function is getting `AccessDenied` when trying to read from S3. This is likely because:

**The S3 bucket has a bucket policy that's blocking access from the Lambda role.**

## 🔧 Fix Required: Update S3 Bucket Policy

You need to add a statement to your S3 bucket policy to allow the Lambda role to read the object.

### Step 1: Get Current Bucket Policy

```bash
aws s3api get-bucket-policy --bucket amazon-s3-demo-for-assignment --region eu-north-1
```

### Step 2: Update Bucket Policy

Add this statement to your bucket policy (or create a new policy if one doesn't exist):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowLambdaToReadSalesData",
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::195275662425:role/sales-analytics-lambda-role"
      },
      "Action": [
        "s3:GetObject",
        "s3:GetObjectVersion"
      ],
      "Resource": "arn:aws:s3:::amazon-s3-demo-for-assignment/Amazon Sale Report(in).csv"
    }
  ]
}
```

### Step 3: Apply the Policy

If you have an existing policy, merge this statement with it. Then apply:

```bash
aws s3api put-bucket-policy \
  --bucket amazon-s3-demo-for-assignment \
  --policy file://bucket-policy.json \
  --region eu-north-1
```

### Alternative: Use AWS Console

1. Go to S3 Console → `amazon-s3-demo-for-assignment` bucket
2. Click "Permissions" tab
3. Click "Bucket policy"
4. Add the statement above (merge with existing if needed)
5. Save

## ✅ After Fixing S3 Access

Once the bucket policy is updated, test the API:

```bash
curl "https://kidlb288m0.execute-api.eu-north-1.amazonaws.com/prod/kpis"
```

You should see JSON response with KPIs like:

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
      "Shipped - Delivered to Buyer": 30000.0
    }
  },
  "source": {
    "s3_bucket": "amazon-s3-demo-for-assignment",
    "s3_object_key": "Amazon Sale Report(in).csv"
  }
}
```

## 📋 Deliverables Checklist

- ✅ **Deployed function link**: `https://kidlb288m0.execute-api.eu-north-1.amazonaws.com/prod/kpis`
- ✅ **Code repo**: Ready to push to GitHub (all files in this directory)
- ⏳ **Screenshots**: 
  - Lambda console (after fixing S3 access)
  - API JSON response (after fixing S3 access)
  - CloudWatch Logs (will show successful runs after fix)

## 🔗 Useful Links

- **Lambda Console**: https://eu-north-1.console.aws.amazon.com/lambda/home?region=eu-north-1#/functions/sales-analytics-lambda
- **API Gateway Console**: https://eu-north-1.console.aws.amazon.com/apigateway/main/apis/kidlb288m0
- **EventBridge Console**: https://eu-north-1.console.aws.amazon.com/events/home?region=eu-north-1#/rules/sales-analytics-schedule
- **CloudWatch Logs**: https://eu-north-1.console.aws.amazon.com/cloudwatch/home?region=eu-north-1#logsV2:log-groups/log-group/%2Faws%2Flambda%2Fsales-analytics-lambda
- **S3 Bucket**: https://s3.console.aws.amazon.com/s3/buckets/amazon-s3-demo-for-assignment?region=eu-north-1

