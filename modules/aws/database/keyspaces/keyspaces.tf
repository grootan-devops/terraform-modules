resource "aws_keyspaces_keyspace" "this" {
  name = local.keyspace_name

  replication_specification {
    replication_strategy = "SINGLE_REGION"
  }

  tags = local.tags
}
