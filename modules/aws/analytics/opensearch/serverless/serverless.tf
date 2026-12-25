resource "terraform_data" "fixed" {
  input = local.fixed

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = jsonencode(self.output) == jsonencode(local.fixed)
      error_message = "The collection ${self.output.name} exists with ${jsonencode(self.output)}, and the inputs now ask for ${jsonencode(local.fixed)}. AWS or Terraform would delete the collection with its data for this. Take the old inputs back, or make another module call and index the data again."
    }
  }
}

resource "aws_opensearchserverless_collection_group" "this" {
  count = var.existing_group == null ? 1 : 0

  name             = local.collection_name
  description      = "Compute units of ${local.rendered_name}."
  generation       = "NEXTGEN"
  standby_replicas = "ENABLED"
  tags             = local.tags

  capacity_limits = [{
    min_indexing_capacity_in_ocu = var.capacity.min_indexing
    max_indexing_capacity_in_ocu = var.capacity.max_indexing
    min_search_capacity_in_ocu   = var.capacity.min_search
    max_search_capacity_in_ocu   = var.capacity.max_search
  }]

  lifecycle {
    ignore_changes = [name]
  }

  depends_on = [terraform_data.fixed]
}

resource "aws_opensearchserverless_collection" "this" {
  name                  = local.collection_name
  type                  = local.types[var.type]
  description           = "Data of ${local.rendered_name} for ${replace(var.type, "_", " ")}."
  collection_group_name = local.group_name
  standby_replicas      = "ENABLED"
  vector_options        = var.vector_acceleration == null ? null : [{ serverless_vector_acceleration = var.vector_acceleration }]
  tags                  = local.tags

  encryption_config = [{
    aws_owned_key = var.encryption == "aws_key" ? true : null
    kms_key_arn   = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
  }]

  lifecycle {
    ignore_changes = [name, type, collection_group_name, standby_replicas, encryption_config]
  }

  depends_on = [terraform_data.fixed]
}
