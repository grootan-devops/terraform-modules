resource "aws_sfn_alias" "this" {
  for_each = var.aliases

  name        = each.key
  description = each.value.description

  routing_configuration {
    state_machine_version_arn = each.value.version == null ? aws_sfn_state_machine.this.state_machine_version_arn : "${aws_sfn_state_machine.this.arn}:${each.value.version}"
    weight                    = each.value.percent
  }

  dynamic "routing_configuration" {
    for_each = each.value.other_version == null ? [] : [each.value.other_version]

    content {
      state_machine_version_arn = "${aws_sfn_state_machine.this.arn}:${routing_configuration.value}"
      weight                    = 100 - each.value.percent
    }
  }
}
