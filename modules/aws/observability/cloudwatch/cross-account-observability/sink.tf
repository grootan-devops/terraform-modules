resource "aws_oam_sink" "this" {
  for_each = local.sink_set

  name = local.rendered_name
  tags = local.tags
}

resource "aws_oam_sink_policy" "this" {
  for_each = local.sink_policy_enabled ? local.sink_set : toset([])

  sink_identifier = aws_oam_sink.this[each.key].id
  policy          = local.sink_policy_json
}
