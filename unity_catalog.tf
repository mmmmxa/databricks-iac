data "databricks_metastore" "this" {
  provider = databricks.mws
  name     = var.unity_catalog_metastore_admin
}

data "aws_caller_identity" "current" {}

locals {
  uc_bucket   = "${var.prefix}-unity-catalog"
  uc_iam_role = "${var.prefix}-uc-access"
}

resource "aws_s3_bucket" "unity_catalog" {
  bucket        = local.uc_bucket
  force_destroy = true # sandbox: let `terraform destroy` delete it even if non-empty
}

resource "aws_s3_bucket_server_side_encryption_configuration" "unity_catalog" {
  bucket = aws_s3_bucket.unity_catalog.bucket
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "unity_catalog" {
  bucket                  = aws_s3_bucket.unity_catalog.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "databricks_aws_unity_catalog_assume_role_policy" "this" {
  provider       = databricks.workspace_dev
  aws_account_id = data.aws_caller_identity.current.account_id
  role_name      = local.uc_iam_role
  external_id    = var.databricks_account_id
}

data "databricks_aws_unity_catalog_policy" "this" {
  provider       = databricks.workspace_dev
  aws_account_id = data.aws_caller_identity.current.account_id
  bucket_name    = aws_s3_bucket.unity_catalog.id
  role_name      = local.uc_iam_role
}

resource "aws_iam_role" "unity_catalog" {
  name               = local.uc_iam_role
  assume_role_policy = data.databricks_aws_unity_catalog_assume_role_policy.this.json
  tags               = var.tags
}

resource "aws_iam_role_policy" "unity_catalog" {
  name   = "${var.prefix}-uc-policy"
  role   = aws_iam_role.unity_catalog.id
  policy = data.databricks_aws_unity_catalog_policy.this.json
}

resource "time_sleep" "wait_for_uc_iam" {
  depends_on      = [aws_iam_role.unity_catalog, aws_iam_role_policy.unity_catalog]
  create_duration = "20s"
}

resource "databricks_storage_credential" "this" {
  provider = databricks.workspace_dev
  name     = "${var.prefix}-storage-credential"
  aws_iam_role {
    role_arn = aws_iam_role.unity_catalog.arn
  }
  comment    = "Credential for the learning UC bucket"
  depends_on = [time_sleep.wait_for_uc_iam]
}

resource "databricks_external_location" "this" {
  provider        = databricks.workspace_dev
  name            = "${var.prefix}-external-location"
  url             = "s3://${aws_s3_bucket.unity_catalog.id}"
  credential_name = databricks_storage_credential.this.id
  comment         = "External location backing the learning catalog"
}

resource "databricks_catalog" "learning" {
  provider = databricks.workspace_dev
  name     = "learning"
  comment  = "Sandbox catalog for learning"
  storage_root = "s3://${aws_s3_bucket.unity_catalog.id}/learning"
  depends_on = [databricks_external_location.this]
}

resource "databricks_schema" "default" {
  provider     = databricks.workspace_dev
  catalog_name = databricks_catalog.learning.name
  name         = "default"
}

resource "databricks_grants" "learning_catalog" {
  provider = databricks.workspace_dev
  catalog  = databricks_catalog.learning.name

  grant {
    principal  = "account users"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "CREATE_TABLE", "CREATE_SCHEMA", "CREATE_VOLUME"]
  }
}