locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  cross_region = var.accepter.region != data.aws_region.current.region

  # A null accepter.account_id means the requester's own account.
  accepter_account_id = coalesce(var.accepter.account_id, data.aws_caller_identity.current.account_id)
  cross_account       = local.accepter_account_id != data.aws_caller_identity.current.account_id

  # Each CIDR as an integer range [start, end], so overlap and containment are plain comparisons.
  requester_start = sum([for i, o in split(".", split("/", var.requester.cidr_block)[0]) : tonumber(o) * pow(256, 3 - i)])
  requester_end   = local.requester_start + pow(2, 32 - tonumber(split("/", var.requester.cidr_block)[1])) - 1
  accepter_start  = sum([for i, o in split(".", split("/", var.accepter.cidr_block)[0]) : tonumber(o) * pow(256, 3 - i)])
  accepter_end    = local.accepter_start + pow(2, 32 - tonumber(split("/", var.accepter.cidr_block)[1])) - 1

  cidr_overlap = local.requester_start <= local.accepter_end && local.accepter_start <= local.requester_end

  route_start = { for key, route in var.routes : key => sum([for i, o in split(".", split("/", route.destination_cidr_block)[0]) : tonumber(o) * pow(256, 3 - i)]) }
  route_end   = { for key, route in var.routes : key => local.route_start[key] + pow(2, 32 - tonumber(split("/", route.destination_cidr_block)[1])) - 1 }

  requester_routes = { for key, route in var.routes : key => route if route.side == "requester" }
  accepter_routes  = { for key, route in var.routes : key => route if route.side == "accepter" }
}
