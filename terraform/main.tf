terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

locals {
  lambda_name = "${var.project_name}-lambda"
}

# Package Lambda from local source directory
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../lambda"
  output_path = "${path.module}/../build/lambda.zip"
}

resource "aws_iam_role" "lambda_execution_role" {
  name               = "${var.project_name}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "lambda_policy" {
  statement {
    sid    = "AllowLogs"
    effect = "Allow"

    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]

    resources = ["arn:aws:logs:${var.aws_region}:*:log-group:/aws/lambda/${local.lambda_name}:*"]
  }

  statement {
    sid    = "AllowReadSalesCsvFromS3"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
    ]

    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}/${var.s3_object_key}"
    ]
  }
}

resource "aws_iam_policy" "lambda_inline_policy" {
  name   = "${var.project_name}-lambda-policy"
  policy = data.aws_iam_policy_document.lambda_policy.json
}

resource "aws_iam_role_policy_attachment" "lambda_policy_attachment" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.lambda_inline_policy.arn
}

resource "aws_lambda_function" "sales_kpi_lambda" {
  function_name = local.lambda_name
  role          = aws_iam_role.lambda_execution_role.arn

  runtime = "python3.11"
  handler = "handler.lambda_handler"

  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      S3_BUCKET_NAME = var.s3_bucket_name
      S3_OBJECT_KEY  = var.s3_object_key
    }
  }

  timeout      = 30
  memory_size  = 256
  description  = "Sales KPI analytics Lambda reading ETL output from S3"
  publish      = true
}

#
# API Gateway HTTP API
#

resource "aws_apigatewayv2_api" "sales_kpi_api" {
  name          = "${var.project_name}-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "sales_kpi_integration" {
  api_id                 = aws_apigatewayv2_api.sales_kpi_api.id
  integration_type       = "AWS_PROXY"
  integration_method     = "POST"
  integration_uri        = aws_lambda_function.sales_kpi_lambda.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "sales_kpi_route" {
  api_id    = aws_apigatewayv2_api.sales_kpi_api.id
  route_key = "GET /kpis"

  target = "integrations/${aws_apigatewayv2_integration.sales_kpi_integration.id}"
}

resource "aws_apigatewayv2_stage" "sales_kpi_stage" {
  api_id      = aws_apigatewayv2_api.sales_kpi_api.id
  name        = "prod"
  auto_deploy = true
}

resource "aws_lambda_permission" "allow_apigw_invoke" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.sales_kpi_lambda.function_name
  principal     = "apigateway.amazonaws.com"

  source_arn = "${aws_apigatewayv2_api.sales_kpi_api.execution_arn}/*/*"
}

#
# EventBridge schedule for periodic KPI refresh
#

resource "aws_cloudwatch_event_rule" "sales_kpi_schedule" {
  name                = "${var.project_name}-schedule"
  schedule_expression = var.schedule_expression
  description         = "Scheduled KPI refresh for sales analytics Lambda"
}

resource "aws_cloudwatch_event_target" "sales_kpi_target" {
  rule      = aws_cloudwatch_event_rule.sales_kpi_schedule.name
  target_id = "SalesKpiLambdaTarget"
  arn       = aws_lambda_function.sales_kpi_lambda.arn
}

resource "aws_lambda_permission" "allow_events_invoke" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.sales_kpi_lambda.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.sales_kpi_schedule.arn
}


