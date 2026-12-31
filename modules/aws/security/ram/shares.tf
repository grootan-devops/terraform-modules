resource "aws_ram_resource_share" "this" {
  for_each = var.shares

  region                    = each.value.region
  name                      = "${local.rendered_name}-${each.key}"
  allow_external_principals = each.value.allow_outside_organization
  permission_arns           = length(each.value.permissions) > 0 ? local.permission_arns[each.key] : null
  tags                      = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  resource_share_configuration {
    retain_sharing_on_account_leave_organization = each.value.keep_access_after_leaving
  }

  lifecycle {
    precondition {
      condition     = each.value.region != data.aws_region.current.region
      error_message = "shares[\"${each.key}\"].region is ${coalesce(each.value.region, "null")}, the Region of the provider. Leave it out."
    }

    precondition {
      condition     = alltrue([for arn in each.value.resource_arns : contains(["", coalesce(each.value.region, data.aws_region.current.region)], split(":", arn)[3])])
      error_message = "shares[\"${each.key}\"] is in ${coalesce(each.value.region, data.aws_region.current.region)}, but one of its resources is in another Region. A share holds only resources of its own Region. Set region, or use one share for each Region."
    }

    precondition {
      condition     = data.aws_partition.current.partition != "aws" || coalesce(each.value.region, data.aws_region.current.region) == "us-east-1" || !anytrue([for arn in each.value.resource_arns : contains(["cloudfront", "networkmanager", "route53-recovery-control", "route53globalresolver"], split(":", arn)[2])])
      error_message = "shares[\"${each.key}\"] has a global resource: a Cloud WAN core network, CloudFront VPC origin, ARC cluster or Global Resolver view. AWS shares it only from us-east-1. Set region = \"us-east-1\"."
    }

    precondition {
      condition     = length(each.value.permissions) == 0 || length(each.value.permissions) == length(local.resource_types[each.key])
      error_message = "shares[\"${each.key}\"] has ${length(each.value.permissions)} permissions for ${length(local.resource_types[each.key])} resource types (${join(", ", local.resource_types[each.key])}). Give one for each type, or none. Otherwise AWS adds its own, and Terraform replaces the share on every run."
    }
  }

  depends_on = [aws_ram_sharing_with_organization.this]
}

resource "aws_ram_resource_share_associations_exclusive" "this" {
  for_each = var.shares

  region             = each.value.region
  resource_share_arn = aws_ram_resource_share.this[each.key].arn
  resource_arns      = each.value.resource_arns
  principals         = each.value.share_with
  sources            = length(each.value.service_source_accounts) > 0 ? each.value.service_source_accounts : null
}
