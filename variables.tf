variable "region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-central-1"
}

variable "databricks_account_id" {
  description = "Databricks account ID"
  type        = string
}

variable "databricks_client_id" {
  description = "Service principal client ID"
  type        = string
}

variable "databricks_client_secret" {
  description = "Service principal client secret"
  type        = string
  sensitive   = true
}