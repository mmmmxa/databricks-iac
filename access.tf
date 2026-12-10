data "databricks_user" "me" {
  provider  = databricks.mws
  user_name = var.admin_user_name
}

resource "databricks_permission_assignment" "me" {
  provider     = databricks.workspace_dev
  principal_id = data.databricks_user.me.id
  permissions  = ["ADMIN"]
}
