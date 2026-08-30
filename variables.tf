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

variable "unity_catalog_metastore_admin" {
  description = "Username of the user to be set as unity catalog metastore admin"
  type        = string
}

variable "catalogs" {
  description = "List of Unity Catalog catalog names to create, each with its own bucket"
  type        = list(string)
  default     = ["learning", "iggy-sandbox"]
}

variable "prefix" {
  description = "Prefix for resource naming (must be globally unique for S3)"
  type        = string
}

variable "admin_user_name" {
  description = "Admin user name"
  type        = string
}

variable "tags" {
  default = {}
}

variable "cidr_block" {
  default = "10.4.0.0/16"
}
