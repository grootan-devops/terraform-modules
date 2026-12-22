resource "aws_route53_zone" "this" {
  name              = var.zone.domain_name
  comment           = var.zone.comment
  force_destroy     = var.zone.force_destroy
  delegation_set_id = var.zone.delegation_set_id

  # Optional and Computed in the provider: set it explicitly on public zones so turning it off is a
  # real change, and leave it null on private zones, which do not support it.
  enable_accelerated_recovery = local.is_public ? var.ha.accelerated_recovery : null

  # The inline set is exclusive: associations made outside this module are removed on apply. The
  # data source reference orders the DNS attribute checks before the zone.
  dynamic "vpc" {
    for_each = data.aws_vpc.this

    content {
      vpc_id = vpc.value.id
    }
  }

  tags = local.tags

  timeouts {
    create = var.zone.timeouts.create
    update = var.zone.timeouts.update
    delete = var.zone.timeouts.delete
  }
}
