locals {
  uc = { for name in var.catalogs : name => {
    bucket   = "${var.prefix}-${name}-uc"
    iam_role = "${var.prefix}-${name}-uc-access"
  } }
}

data "databricks_metastore" "this" {
  provider = databricks.mws
  name     = var.unity_catalog_metastore_admin
}

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "unity_catalog" {
  for_each      = local.uc
  bucket        = each.value.bucket
  force_destroy = true # sandbox: let `terraform destroy` delete it even if non-empty
}

resource "aws_s3_bucket_server_side_encryption_configuration" "unity_catalog" {
  for_each = local.uc
  bucket   = aws_s3_bucket.unity_catalog[each.key].bucket
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "unity_catalog" {
  for_each                = local.uc
  bucket                  = aws_s3_bucket.unity_catalog[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "databricks_aws_unity_catalog_assume_role_policy" "this" {
  for_each       = local.uc
  provider       = databricks.workspace_dev
  aws_account_id = data.aws_caller_identity.current.account_id
  role_name      = each.value.iam_role
  external_id    = var.databricks_account_id
}

data "databricks_aws_unity_catalog_policy" "this" {
  for_each       = local.uc
  provider       = databricks.workspace_dev
  aws_account_id = data.aws_caller_identity.current.account_id
  bucket_name    = aws_s3_bucket.unity_catalog[each.key].id
  role_name      = each.value.iam_role
}

resource "aws_iam_role" "unity_catalog" {
  for_each           = local.uc
  name               = each.value.iam_role
  assume_role_policy = data.databricks_aws_unity_catalog_assume_role_policy.this[each.key].json
  tags               = var.tags
}

resource "aws_iam_role_policy" "unity_catalog" {
  for_each = local.uc
  name     = "${var.prefix}-${each.key}-uc-policy"
  role     = aws_iam_role.unity_catalog[each.key].id
  policy   = data.databricks_aws_unity_catalog_policy.this[each.key].json
}

resource "time_sleep" "wait_for_uc_iam" {
  for_each = local.uc
  triggers = {
    role_arn  = aws_iam_role.unity_catalog[each.key].arn
    policy_id = aws_iam_role_policy.unity_catalog[each.key].id
  }
  create_duration = "20s"
}

resource "databricks_storage_credential" "this" {
  for_each = local.uc
  provider = databricks.workspace_dev
  name     = "${var.prefix}-${each.key}-storage-credential"
  aws_iam_role {
    role_arn = aws_iam_role.unity_catalog[each.key].arn
  }
  comment = "Credential for the ${each.key} UC bucket (iam-ready: ${time_sleep.wait_for_uc_iam[each.key].id})"
}

# resource "databricks_external_location" "this" {
#   for_each        = local.uc
#   provider        = databricks.workspace_dev
#   name            = "${var.prefix}-${each.key}-external-location"
#   url             = "s3://${aws_s3_bucket.unity_catalog[each.key].id}"
#   credential_name = databricks_storage_credential.this[each.key].id
#   comment         = "External location backing the ${each.key} catalog"
# }

resource "databricks_external_location" "this" {
  for_each           = local.uc
  provider           = databricks.workspace_dev
  name               = "${var.prefix}-${each.key}-external-location"
  url                = "s3://${aws_s3_bucket.unity_catalog[each.key].id}"
  credential_name    = databricks_storage_credential.this[each.key].name
  comment            = "External location backing the ${each.key} catalog"
  enable_file_events = false
}

resource "databricks_grants" "external_location" {
  for_each          = local.uc
  provider          = databricks.workspace_dev
  external_location = databricks_external_location.this[each.key].name

  grant {
    principal  = "account users"
    privileges = ["ALL_PRIVILEGES"]
  }
}

resource "databricks_catalog" "this" {
  for_each      = local.uc
  provider      = databricks.workspace_dev
  name          = each.key
  comment       = "Sandbox catalog for ${each.key}"
  storage_root  = "s3://${aws_s3_bucket.unity_catalog[each.key].id}/${each.key}"
  force_destroy = true

  properties = {
    external_location = databricks_external_location.this[each.key].name
  }
}

resource "databricks_schema" "default" {
  for_each      = local.uc
  provider      = databricks.workspace_dev
  catalog_name  = databricks_catalog.this[each.key].name
  name          = "default"
  force_destroy = true
}

resource "databricks_grants" "this" {
  for_each = local.uc
  provider = databricks.workspace_dev
  catalog  = databricks_catalog.this[each.key].name

  grant {
    principal  = "account users"
    privileges = ["ALL_PRIVILEGES"]
  }
}

moved {
  from = databricks_grants.learning_catalog
  to   = databricks_grants.this
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_role" {
  name               = "default-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

data "aws_iam_policy_document" "s3_write" {
  statement {
    sid    = "BucketLevelActions"
    effect = "Allow"
    actions = [
      "s3:ListBucket"
    ]
    resources = [aws_s3_bucket.unity_catalog["iggy-sandbox"].arn]
  }

  statement {
    sid    = "ObjectLevelActions"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:PutObjectAcl",
      "s3:AbortMultipartUpload"
    ]
    resources = ["${aws_s3_bucket.unity_catalog["iggy-sandbox"].arn}/*"]
  }
}

resource "aws_iam_role_policy" "s3_write" {
  name   = "allow-write-uc-bucket"
  role   = aws_iam_role.ec2_role.id
  policy = data.aws_iam_policy_document.s3_write.json
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "default-ec2-instance-profile"
  role = aws_iam_role.ec2_role.name
}
