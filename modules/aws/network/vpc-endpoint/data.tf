# Keyed by list index so the keys are known at plan even when the subnet IDs are not.
data "aws_subnet" "this" {
  for_each = { for index, id in var.network.subnet_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Subnet ${self.id} is in ${self.vpc_id}, not network.vpc_id ${var.network.vpc_id}. Interface endpoints must use subnets of their own VPC."
    }
  }
}
