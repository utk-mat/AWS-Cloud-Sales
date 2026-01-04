variable "aws_region" {
  description = "AWS region to deploy resources into"
  type        = string
}

variable "project_name" {
  description = "Name prefix for all created resources"
  type        = string
  default     = "sales-analytics"
}

variable "s3_bucket_name" {
  description = "Name of the S3 bucket containing the ETL output CSV"
  type        = string
}

variable "s3_object_key" {
  description = "Object key (path) to the ETL output CSV within the S3 bucket"
  type        = string
}

variable "schedule_expression" {
  description = "EventBridge schedule expression for KPI refresh"
  type        = string
  # Every 15 minutes by default
  default = "rate(15 minutes)"
}


