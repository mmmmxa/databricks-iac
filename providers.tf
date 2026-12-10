provider "aws" {
  region  = var.region
  profile = "databricks-iac"

  # Every AWS resource from this config gets these tags, so leftovers can be found with:
  #   aws resourcegroupstaggingapi get-resources --tag-filters Key=Project,Values=databricks-iac
  default_tags {
    tags = {
      Project   = "databricks-iac"
      ManagedBy = "terraform"
    }
  }
}

provider "databricks" {
  alias         = "mws"
  host          = "https://accounts.cloud.databricks.com"
  account_id    = var.databricks_account_id
  client_id     = var.databricks_client_id
  client_secret = var.databricks_client_secret
}

provider "databricks" {
  alias         = "workspace_dev"
  host          = databricks_mws_workspaces.this.workspace_url
  account_id    = var.databricks_account_id
  client_id     = var.databricks_client_id
  client_secret = var.databricks_client_secret
}
