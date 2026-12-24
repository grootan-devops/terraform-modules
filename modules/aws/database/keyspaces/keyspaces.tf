resource "aws_keyspaces_keyspace" "this" {
  count = var.create_keyspace ? 1 : 0

  name = local.keyspace_name
  tags = local.tags

  replication_specification {
    replication_strategy = length(var.replica_regions) > 0 ? "MULTI_REGION" : "SINGLE_REGION"
    region_list          = length(var.replica_regions) > 0 ? setunion(var.replica_regions, [data.aws_region.current.region]) : null
  }

  timeouts {
    create = "10m"
    delete = "10m"
  }

  lifecycle {
    ignore_changes = [name, replication_specification]

    postcondition {
      condition     = self.name == local.keyspace_name
      error_message = "The keyspace is ${self.name} in AWS, but the inputs give ${local.keyspace_name}. A new name deletes the keyspace with all its tables. Set keyspace_name = \"${self.name}\" to keep it, or plan with -replace for the keyspace if you do not need the tables."
    }

    precondition {
      condition     = length(var.replica_regions) == 0 || data.aws_partition.current.partition == "aws"
      error_message = "replica_regions does not work in ${data.aws_partition.current.partition}: AWS does not copy keyspaces in the GovCloud and China Regions."
    }

    postcondition {
      condition     = setsubtract(coalesce(self.replication_specification[0].region_list, []), [data.aws_region.current.region]) == var.replica_regions
      error_message = "replica_regions is ${jsonencode(var.replica_regions)}, but the copies in AWS are ${jsonencode(setsubtract(coalesce(self.replication_specification[0].region_list, []), [data.aws_region.current.region]))}. Terraform would have to delete the keyspace to change this. Add a Region with aws keyspaces update-keyspace, see Copies in other Regions in the README, or set replica_regions to what AWS has. AWS cannot remove a Region."
    }
  }
}
