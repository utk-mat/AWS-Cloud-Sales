output "lambda_function_name" {
  description = "Name of the deployed Lambda function"
  value       = aws_lambda_function.sales_kpi_lambda.function_name
}

output "api_endpoint_url" {
  description = "Invoke URL for the HTTP API endpoint exposing KPIs"
  value       = "${aws_apigatewayv2_api.sales_kpi_api.api_endpoint}${aws_apigatewayv2_stage.sales_kpi_stage.name}/kpis"
}


