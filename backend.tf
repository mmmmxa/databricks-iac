terraform {
  required_version = ">= 1.10" # S3 backend use_lockfile needs 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.38"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
  }

  backend "s3" {
    bucket       = "dnovikov-tf-state-databricks"
    key          = "databricks/terraform.tfstate"
    region       = "eu-central-1"
    profile      = "databricks-iac"
    use_lockfile = true
    encrypt      = true
  }
}
