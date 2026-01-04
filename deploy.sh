#!/bin/bash

# Sales Analytics Lambda Deployment Script
# This script deploys the Lambda function, API Gateway, and EventBridge schedule using AWS CLI

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration - EDIT THESE VALUES
AWS_REGION="${AWS_REGION:-us-east-1}"
PROJECT_NAME="${PROJECT_NAME:-sales-analytics}"
S3_BUCKET_NAME="${S3_BUCKET_NAME:-}"
S3_OBJECT_KEY="${S3_OBJECT_KEY:-Amazon Sale Report(in).csv}"
SCHEDULE_EXPRESSION="${SCHEDULE_EXPRESSION:-rate(15 minutes)}"

# Derived values
LAMBDA_NAME="${PROJECT_NAME}-lambda"
ROLE_NAME="${PROJECT_NAME}-lambda-role"
POLICY_NAME="${PROJECT_NAME}-lambda-policy"
API_NAME="${PROJECT_NAME}-api"
RULE_NAME="${PROJECT_NAME}-schedule"
BUILD_DIR="build"
LAMBDA_ZIP="${BUILD_DIR}/lambda.zip"

echo -e "${GREEN}=== Sales Analytics Lambda Deployment ===${NC}"
echo ""

# Validate inputs
if [ -z "$S3_BUCKET_NAME" ]; then
    echo -e "${RED}Error: S3_BUCKET_NAME is required${NC}"
    echo "Set it as an environment variable or edit this script:"
    echo "  export S3_BUCKET_NAME=your-bucket-name"
    echo "  ./deploy.sh"
    exit 1
fi

echo -e "${YELLOW}Configuration:${NC}"
echo "  AWS Region: $AWS_REGION"
echo "  Project Name: $PROJECT_NAME"
echo "  S3 Bucket: $S3_BUCKET_NAME"
echo "  S3 Object Key: $S3_OBJECT_KEY"
echo "  Schedule: $SCHEDULE_EXPRESSION"
echo ""

# Check AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo -e "${RED}Error: AWS CLI is not installed${NC}"
    echo "Install it from: https://aws.amazon.com/cli/"
    exit 1
fi

# Check AWS credentials
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}Error: AWS credentials not configured${NC}"
    echo "Run: aws configure"
    exit 1
fi

# Create build directory
echo -e "${YELLOW}Creating build directory...${NC}"
mkdir -p "$BUILD_DIR"

# Package Lambda function
echo -e "${YELLOW}Packaging Lambda function...${NC}"
cd lambda

# Install dependencies if requirements.txt exists
if [ -f "requirements.txt" ]; then
    echo "Installing Python dependencies..."
    pip install -r requirements.txt -t . --quiet || {
        echo -e "${RED}Error: Failed to install dependencies${NC}"
        echo "Make sure pip is installed and you have write permissions"
        exit 1
    }
fi

# Create zip file
echo "Creating deployment package..."
zip -r "../${LAMBDA_ZIP}" . -q
cd ..

echo -e "${GREEN}✓ Lambda package created: ${LAMBDA_ZIP}${NC}"
echo ""

# Get AWS Account ID
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo "AWS Account ID: $ACCOUNT_ID"
echo ""

# Step 1: Create IAM Role
echo -e "${YELLOW}Step 1: Creating IAM Role...${NC}"
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}"

# Check if role exists
if aws iam get-role --role-name "$ROLE_NAME" &> /dev/null; then
    echo "Role already exists, skipping creation"
else
    # Create trust policy
    cat > /tmp/trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF

    aws iam create-role \
        --role-name "$ROLE_NAME" \
        --assume-role-policy-document file:///tmp/trust-policy.json \
        --description "Execution role for ${PROJECT_NAME} Lambda" \
        > /dev/null

    echo -e "${GREEN}✓ IAM Role created${NC}"
fi

# Step 2: Create IAM Policy
echo -e "${YELLOW}Step 2: Creating IAM Policy...${NC}"

# Create policy document
cat > /tmp/lambda-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowLogs",
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:${AWS_REGION}:${ACCOUNT_ID}:log-group:/aws/lambda/${LAMBDA_NAME}:*"
    },
    {
      "Sid": "AllowReadSalesCsvFromS3",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:GetObjectVersion"
      ],
      "Resource": "arn:aws:s3:::${S3_BUCKET_NAME}/${S3_OBJECT_KEY}"
    }
  ]
}
EOF

POLICY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/${POLICY_NAME}"

# Check if policy exists
if aws iam get-policy --policy-arn "$POLICY_ARN" &> /dev/null; then
    echo "Policy already exists, creating new version..."
    aws iam create-policy-version \
        --policy-arn "$POLICY_ARN" \
        --policy-document file:///tmp/lambda-policy.json \
        --set-as-default \
        > /dev/null
else
    aws iam create-policy \
        --policy-name "$POLICY_NAME" \
        --policy-document file:///tmp/lambda-policy.json \
        --description "Policy for ${PROJECT_NAME} Lambda" \
        > /dev/null
fi

# Attach policy to role
echo "Attaching policy to role..."
aws iam attach-role-policy \
    --role-name "$ROLE_NAME" \
    --policy-arn "$POLICY_ARN" \
    > /dev/null 2>&1 || echo "Policy already attached"

# Attach basic Lambda execution policy
aws iam attach-role-policy \
    --role-name "$ROLE_NAME" \
    --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole" \
    > /dev/null 2>&1 || echo "Basic execution policy already attached"

echo -e "${GREEN}✓ IAM Policy created and attached${NC}"
echo ""

# Wait for role to be ready
echo "Waiting for IAM role to be ready..."
sleep 5

# Step 3: Create Lambda Function
echo -e "${YELLOW}Step 3: Creating Lambda Function...${NC}"

if aws lambda get-function --function-name "$LAMBDA_NAME" --region "$AWS_REGION" &> /dev/null; then
    echo "Lambda function exists, updating code..."
    aws lambda update-function-code \
        --function-name "$LAMBDA_NAME" \
        --zip-file "fileb://${LAMBDA_ZIP}" \
        --region "$AWS_REGION" \
        > /dev/null

    echo "Updating configuration..."
    aws lambda update-function-configuration \
        --function-name "$LAMBDA_NAME" \
        --environment "Variables={S3_BUCKET_NAME=${S3_BUCKET_NAME},S3_OBJECT_KEY=${S3_OBJECT_KEY}}" \
        --timeout 30 \
        --memory-size 256 \
        --region "$AWS_REGION" \
        > /dev/null

    echo -e "${GREEN}✓ Lambda function updated${NC}"
else
    aws lambda create-function \
        --function-name "$LAMBDA_NAME" \
        --runtime python3.11 \
        --role "$ROLE_ARN" \
        --handler handler.lambda_handler \
        --zip-file "fileb://${LAMBDA_ZIP}" \
        --timeout 30 \
        --memory-size 256 \
        --description "Sales KPI analytics Lambda reading ETL output from S3" \
        --environment "Variables={S3_BUCKET_NAME=${S3_BUCKET_NAME},S3_OBJECT_KEY=${S3_OBJECT_KEY}}" \
        --region "$AWS_REGION" \
        > /dev/null

    echo -e "${GREEN}✓ Lambda function created${NC}"
fi

LAMBDA_ARN=$(aws lambda get-function --function-name "$LAMBDA_NAME" --region "$AWS_REGION" --query 'Configuration.FunctionArn' --output text)
echo "Lambda ARN: $LAMBDA_ARN"
echo ""

# Step 4: Create API Gateway
echo -e "${YELLOW}Step 4: Creating API Gateway...${NC}"

# Check if API exists
API_ID=$(aws apigatewayv2 get-apis --region "$AWS_REGION" --query "Items[?Name=='${API_NAME}'].ApiId" --output text 2>/dev/null || echo "")

if [ -z "$API_ID" ]; then
    API_ID=$(aws apigatewayv2 create-api \
        --name "$API_NAME" \
        --protocol-type HTTP \
        --region "$AWS_REGION" \
        --query 'ApiId' \
        --output text)

    echo -e "${GREEN}✓ API Gateway created${NC}"
else
    echo "API Gateway already exists"
fi

# Create integration
echo "Creating API integration..."
INTEGRATION_ID=$(aws apigatewayv2 get-integrations \
    --api-id "$API_ID" \
    --region "$AWS_REGION" \
    --query "Items[?IntegrationUri=='${LAMBDA_ARN}'].IntegrationId" \
    --output text 2>/dev/null || echo "")

if [ -z "$INTEGRATION_ID" ]; then
    INTEGRATION_ID=$(aws apigatewayv2 create-integration \
        --api-id "$API_ID" \
        --integration-type AWS_PROXY \
        --integration-method POST \
        --integration-uri "$LAMBDA_ARN" \
        --payload-format-version "2.0" \
        --region "$AWS_REGION" \
        --query 'IntegrationId' \
        --output text)

    echo -e "${GREEN}✓ Integration created${NC}"
else
    echo "Integration already exists"
fi

# Create route
echo "Creating route..."
ROUTE_EXISTS=$(aws apigatewayv2 get-routes \
    --api-id "$API_ID" \
    --region "$AWS_REGION" \
    --query "Items[?RouteKey=='GET /kpis']" \
    --output text 2>/dev/null || echo "")

if [ -z "$ROUTE_EXISTS" ]; then
    aws apigatewayv2 create-route \
        --api-id "$API_ID" \
        --route-key "GET /kpis" \
        --target "integrations/${INTEGRATION_ID}" \
        --region "$AWS_REGION" \
        > /dev/null

    echo -e "${GREEN}✓ Route created${NC}"
else
    echo "Route already exists"
fi

# Create stage
echo "Creating stage..."
STAGE_EXISTS=$(aws apigatewayv2 get-stages \
    --api-id "$API_ID" \
    --region "$AWS_REGION" \
    --query "Items[?StageName=='prod']" \
    --output text 2>/dev/null || echo "")

if [ -z "$STAGE_EXISTS" ]; then
    aws apigatewayv2 create-stage \
        --api-id "$API_ID" \
        --stage-name prod \
        --auto-deploy \
        --region "$AWS_REGION" \
        > /dev/null

    echo -e "${GREEN}✓ Stage created${NC}"
else
    echo "Stage already exists"
fi

# Add Lambda permission for API Gateway
echo "Adding Lambda permission for API Gateway..."
API_GW_ARN="arn:aws:execute-api:${AWS_REGION}:${ACCOUNT_ID}:${API_ID}/*/*"
aws lambda add-permission \
    --function-name "$LAMBDA_NAME" \
    --statement-id AllowAPIGatewayInvoke \
    --action lambda:InvokeFunction \
    --principal apigateway.amazonaws.com \
    --source-arn "$API_GW_ARN" \
    --region "$AWS_REGION" \
    > /dev/null 2>&1 || echo "Permission already exists"

API_ENDPOINT=$(aws apigatewayv2 get-apis --api-id "$API_ID" --region "$AWS_REGION" --query 'Items[0].ApiEndpoint' --output text)
API_URL="${API_ENDPOINT}/prod/kpis"

echo -e "${GREEN}✓ API Gateway configured${NC}"
echo ""

# Step 5: Create EventBridge Schedule
echo -e "${YELLOW}Step 5: Creating EventBridge Schedule...${NC}"

RULE_ARN="arn:aws:events:${AWS_REGION}:${ACCOUNT_ID}:rule/${RULE_NAME}"

# Check if rule exists
if aws events describe-rule --name "$RULE_NAME" --region "$AWS_REGION" &> /dev/null; then
    echo "EventBridge rule exists, updating..."
    aws events put-rule \
        --name "$RULE_NAME" \
        --schedule-expression "$SCHEDULE_EXPRESSION" \
        --description "Scheduled KPI refresh for sales analytics Lambda" \
        --region "$AWS_REGION" \
        > /dev/null
else
    aws events put-rule \
        --name "$RULE_NAME" \
        --schedule-expression "$SCHEDULE_EXPRESSION" \
        --description "Scheduled KPI refresh for sales analytics Lambda" \
        --state ENABLED \
        --region "$AWS_REGION" \
        > /dev/null

    echo -e "${GREEN}✓ EventBridge rule created${NC}"
fi

# Add Lambda as target
echo "Adding Lambda as target..."
aws events put-targets \
    --rule "$RULE_NAME" \
    --targets "Id=1,Arn=${LAMBDA_ARN}" \
    --region "$AWS_REGION" \
    > /dev/null 2>&1 || echo "Target already configured"

# Add Lambda permission for EventBridge
echo "Adding Lambda permission for EventBridge..."
aws lambda add-permission \
    --function-name "$LAMBDA_NAME" \
    --statement-id AllowEventBridgeInvoke \
    --action lambda:InvokeFunction \
    --principal events.amazonaws.com \
    --source-arn "$RULE_ARN" \
    --region "$AWS_REGION" \
    > /dev/null 2>&1 || echo "Permission already exists"

echo -e "${GREEN}✓ EventBridge schedule configured${NC}"
echo ""

# Cleanup temp files
rm -f /tmp/trust-policy.json /tmp/lambda-policy.json

# Summary
echo -e "${GREEN}=== Deployment Complete! ===${NC}"
echo ""
echo -e "${YELLOW}Deployment Summary:${NC}"
echo "  Lambda Function: $LAMBDA_NAME"
echo "  API Endpoint: $API_URL"
echo "  EventBridge Rule: $RULE_NAME ($SCHEDULE_EXPRESSION)"
echo ""
echo -e "${YELLOW}Test your API:${NC}"
echo "  curl \"$API_URL\""
echo ""
echo -e "${YELLOW}View Logs:${NC}"
echo "  aws logs tail /aws/lambda/$LAMBDA_NAME --follow --region $AWS_REGION"
echo ""
echo -e "${YELLOW}View in AWS Console:${NC}"
echo "  Lambda: https://${AWS_REGION}.console.aws.amazon.com/lambda/home?region=${AWS_REGION}#/functions/${LAMBDA_NAME}"
echo "  API Gateway: https://${AWS_REGION}.console.aws.amazon.com/apigateway/main/apis/${API_ID}"
echo "  EventBridge: https://${AWS_REGION}.console.aws.amazon.com/events/home?region=${AWS_REGION}#/rules/${RULE_NAME}"
echo "  CloudWatch Logs: https://${AWS_REGION}.console.aws.amazon.com/cloudwatch/home?region=${AWS_REGION}#logsV2:log-groups/log-group/%2Faws%2Flambda%2F${LAMBDA_NAME}"
echo ""

