resource "terraform_data" "disks" {
  count = length(local.single_disks) > 0 ? 1 : 0

  input = {
    zone = data.aws_subnet.this[0].availability_zone
    key  = var.encryption == "customer_key" ? var.kms_key_arn : "aws_key"
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.zone == data.aws_subnet.this[0].availability_zone
      error_message = "The data disks are in ${self.output.zone} and cannot move to ${data.aws_subnet.this[0].availability_zone}. Keep single.subnet_id in the same zone, or move the disks with snapshots as the README says."
    }

    postcondition {
      condition     = self.output.key == (var.encryption == "customer_key" ? var.kms_key_arn : "aws_key")
      error_message = "The key of data disks cannot change, because AWS would make new and empty ones. Keep encryption and kms_key_arn, or move the disks with snapshots as the README says."
    }
  }
}

resource "aws_ebs_volume" "this" {
  for_each = local.single_disks

  availability_zone          = terraform_data.disks[0].output.zone
  encrypted                  = true
  kms_key_id                 = terraform_data.disks[0].output.key == "aws_key" ? null : terraform_data.disks[0].output.key
  size                       = each.value.size
  type                       = each.value.type
  iops                       = each.value.iops
  throughput                 = each.value.throughput
  snapshot_id                = each.value.snapshot_id
  volume_initialization_rate = each.value.initialization_rate
  final_snapshot             = var.single.final_snapshots
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    ignore_changes = [snapshot_id, volume_initialization_rate]
  }
}

resource "aws_volume_attachment" "this" {
  for_each = local.single_disks

  device_name                    = each.value.device_name
  instance_id                    = aws_instance.this["this"].id
  volume_id                      = aws_ebs_volume.this[each.key].id
  stop_instance_before_detaching = true
}
