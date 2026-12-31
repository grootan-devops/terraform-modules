resource "terraform_data" "main_vpc" {
  count = local.creates_zone && var.type == "private" ? 1 : 0

  input = var.main_vpc.id

  lifecycle {
    ignore_changes = [input]
  }
}

resource "aws_route53_delegation_set" "this" {
  count = var.delegation_set.create ? 1 : 0

  reference_name = local.rendered_name
}

resource "aws_route53_zone" "this" {
  count = local.creates_zone ? 1 : 0

  name                        = var.domain_name
  comment                     = var.comment
  force_destroy               = var.force_destroy
  delegation_set_id           = var.delegation_set.create ? aws_route53_delegation_set.this[0].id : var.delegation_set.id
  enable_accelerated_recovery = var.type == "public" ? var.accelerated_recovery : null
  tags                        = local.tags

  dynamic "vpc" {
    for_each = var.type == "private" ? [var.main_vpc] : []

    content {
      vpc_id     = vpc.value.id
      vpc_region = vpc.value.region
    }
  }

  lifecycle {
    ignore_changes = [vpc]

    precondition {
      condition     = var.type == "public" || try(terraform_data.main_vpc[0].output == var.main_vpc.id, false)
      error_message = "main_vpc is ${try(var.main_vpc.id, "null")}, but this zone was created with another VPC. AWS needs one VPC at all times, so main_vpc cannot change. Set it back, and add the new VPC in vpcs."
    }
  }
}
