terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.38"
    }
  }

  backend "s3" {
    bucket       = "tofu-state-databricks"
    key          = "databricks/terraform.tfstate"
    region       = "eu-central-1"
    profile      = "databricks-iac"
    use_lockfile = true
    encrypt      = true
  }
}
