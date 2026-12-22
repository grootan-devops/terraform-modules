data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

# Read only with replicas: a replica Region must differ from the primary key's Region.
data "aws_region" "current" {
  count = length(var.replicas) > 0 ? 1 : 0
}
