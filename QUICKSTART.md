# Quick Start Guide - Sales Analytics API Deployment

## Prerequisites Check

```bash
# Check AWS CLI is installed
aws --version

# Check AWS credentials are configured
aws sts get-caller-identity

# Check Python and pip
python3 --version
pip3 --version
```

## Step-by-Step Deployment

### 1. Set Your S3 Bucket Name

```bash
export S3_BUCKET_NAME=your-bucket-name-here
```

**Important:** Replace `your-bucket-name-here` with the actual S3 bucket name where you uploaded your CSV file.

### 2. (Optional) Set Other Configuration

```bash
export S3_OBJECT_KEY="Amazon Sale Report(in).csv"  # Your CSV file name in S3
export AWS_REGION=us-east-1                        # Your AWS region
export PROJECT_NAME=sales-analytics                # Project name prefix
```

### 3. Run Deployment

```bash
chmod +x deploy.sh
./deploy.sh
```

The script will:
- ✅ Package your Lambda function
- ✅ Create IAM roles and policies
- ✅ Deploy Lambda function
- ✅ Create API Gateway
- ✅ Set up EventBridge schedule
- ✅ Output your API endpoint URL

### 4. Test Your API

After deployment, you'll see an output like:

```
API Endpoint: https://xxxxx.execute-api.us-east-1.amazonaws.com/prod/kpis
```

Test it:

```bash
curl "https://xxxxx.execute-api.us-east-1.amazonaws.com/prod/kpis"
```

Or open the URL in your browser!

### 5. View Logs

```bash
aws logs tail /aws/lambda/sales-analytics-lambda --follow
```

## Troubleshooting

### Error: "S3_BUCKET_NAME is required"
- Make sure you set: `export S3_BUCKET_NAME=your-bucket-name`

### Error: "AWS credentials not configured"
- Run: `aws configure`
- Enter your AWS Access Key ID, Secret Access Key, and region

### Error: "Failed to install dependencies"
- Make sure pip is installed: `pip3 install --upgrade pip`
- Try: `python3 -m pip install boto3`

### Lambda can't read from S3
- Check the S3 bucket name and object key are correct
- Verify the Lambda IAM role has S3 read permissions (the script sets this up)
- Check the CSV file exists in S3

### API returns 500 error
- Check CloudWatch Logs: `aws logs tail /aws/lambda/sales-analytics-lambda`
- Verify S3_BUCKET_NAME and S3_OBJECT_KEY environment variables in Lambda console

## Next Steps

1. ✅ Test the API endpoint
2. ✅ Check CloudWatch Logs for scheduled runs
3. ✅ Take screenshots for deliverables:
   - Lambda console
   - API response (JSON)
   - CloudWatch Logs
4. ✅ Push code to GitHub (see README.md)

## Common Commands

```bash
# View Lambda function details
aws lambda get-function --function-name sales-analytics-lambda

# Update Lambda code (after making changes)
cd lambda
pip3 install -r requirements.txt -t .
zip -r ../build/lambda.zip .
cd ..
aws lambda update-function-code \
  --function-name sales-analytics-lambda \
  --zip-file fileb://build/lambda.zip

# View recent logs
aws logs tail /aws/lambda/sales-analytics-lambda --since 1h

# Test Lambda directly (not via API)
aws lambda invoke \
  --function-name sales-analytics-lambda \
  --payload '{}' \
  response.json
cat response.json
```

