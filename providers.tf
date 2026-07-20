provider "aws" {
  region  = var.region
  profile = "databricks-iac"
}

provider "databricks" {
  alias         = "mws"
  host          = "https://dbc-fb229680-3d03.cloud.databricks.com"
  account_id    = var.databricks_account_id
  client_id     = var.databricks_client_id
  client_secret = var.databricks_client_secret
}