data "databricks_spark_version" "latest_lts" {
  provider          = databricks.workspace_dev
  long_term_support = true
}

resource "databricks_cluster" "learning" {
  provider                 = databricks.workspace_dev
  cluster_name             = "learning-cluster"
  spark_version            = data.databricks_spark_version.latest_lts.id
  node_type_id             = "m5d.large"
  num_workers              = 0
  autotermination_minutes  = 15
  data_security_mode       = "SINGLE_USER"
  single_user_name         = data.databricks_user.me.user_name

  aws_attributes {
    availability = "ON_DEMAND"
    zone_id      = "auto"
  }

  spark_conf = {
    "spark.databricks.cluster.profile" = "singleNode"
    "spark.master"                     = "local[*]"
  }

  custom_tags = {
    "ResourceClass" = "SingleNode"
  }
}