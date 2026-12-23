data "aws_caller_identity" "current" {}

locals {
  # Single source of keys for everything in this file.
  # Add or remove a catalog here; every resource below follows.
  catalogs = {
    learning = { comment = "Sandbox catalog for learning" }
  }
}

# ---------------------------------------------------------------- S3 --------

resource "aws_s3_bucket" "unity_catalog" {
  for_each      = local.catalogs
  bucket        = "${var.prefix}-${each.key}-uc"
  force_destroy = true # sandbox: let `terraform destroy` delete it even if non-empty
}

resource "aws_s3_bucket_server_side_encryption_configuration" "unity_catalog" {
  for_each = local.catalogs
  bucket   = aws_s3_bucket.unity_catalog[each.key].bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "unity_catalog" {
  for_each                = local.catalogs
  bucket                  = aws_s3_bucket.unity_catalog[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --------------------------------------------------------------- IAM --------

data "databricks_aws_unity_catalog_assume_role_policy" "this" {
  for_each       = local.catalogs
  provider       = databricks.workspace_dev
  aws_account_id = data.aws_caller_identity.current.account_id
  role_name      = "${var.prefix}-${each.key}-uc-access"
  external_id    = var.databricks_account_id
}

data "databricks_aws_unity_catalog_policy" "this" {
  for_each       = local.catalogs
  provider       = databricks.workspace_dev
  aws_account_id = data.aws_caller_identity.current.account_id
  bucket_name    = aws_s3_bucket.unity_catalog[each.key].id
  role_name      = "${var.prefix}-${each.key}-uc-access"
}

resource "aws_iam_role" "unity_catalog" {
  for_each           = local.catalogs
  name               = "${var.prefix}-${each.key}-uc-access"
  assume_role_policy = data.databricks_aws_unity_catalog_assume_role_policy.this[each.key].json
  tags               = var.tags
}

resource "aws_iam_role_policy" "unity_catalog" {
  for_each = local.catalogs
  name     = "${var.prefix}-${each.key}-uc-policy"
  role     = aws_iam_role.unity_catalog[each.key].id # reference, so the role exists first
  policy   = data.databricks_aws_unity_catalog_policy.this[each.key].json
}

# IAM is eventually consistent: give the role a moment before Databricks validates it.
resource "time_sleep" "wait_for_uc_iam" {
  for_each        = local.catalogs
  create_duration = "20s"

  triggers = {
    role_arn  = aws_iam_role.unity_catalog[each.key].arn
    policy_id = aws_iam_role_policy.unity_catalog[each.key].id
  }
}

# -------------------------------------------------------- Unity Catalog -----

resource "databricks_storage_credential" "this" {
  for_each = local.catalogs
  provider = databricks.workspace_dev
  name     = "${var.prefix}-${each.key}-storage-credential"
  comment  = "Credential for the ${each.key} UC bucket"

  aws_iam_role {
    # read through the sleep so this waits for wait_for_uc_iam[each.key]
    role_arn = time_sleep.wait_for_uc_iam[each.key].triggers["role_arn"]
  }
}

resource "databricks_external_location" "this" {
  for_each        = local.catalogs
  provider        = databricks.workspace_dev
  name            = "${var.prefix}-${each.key}-external-location"
  url             = "s3://${aws_s3_bucket.unity_catalog[each.key].id}"
  credential_name = databricks_storage_credential.this[each.key].id
  comment         = "External location backing the ${each.key} catalog"
  force_destroy   = true # sandbox: this flag being absent is what blocked the last destroy
}

resource "databricks_catalog" "this" {
  for_each     = local.catalogs
  provider     = databricks.workspace_dev
  name         = each.key
  comment      = each.value.comment
  storage_root = "s3://${aws_s3_bucket.unity_catalog[each.key].id}/${each.key}"
  depends_on   = [databricks_external_location.this]
}

resource "databricks_schema" "default" {
  for_each     = local.catalogs
  provider     = databricks.workspace_dev
  catalog_name = databricks_catalog.this[each.key].name
  name         = "default"
}

resource "databricks_grants" "catalog" {
  for_each = local.catalogs
  provider = databricks.workspace_dev
  catalog  = databricks_catalog.this[each.key].name

  grant {
    principal  = "account users"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "CREATE_TABLE", "CREATE_SCHEMA", "CREATE_VOLUME"]
  }
}
