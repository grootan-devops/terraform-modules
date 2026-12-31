resource "aws_oam_sink" "this" {
  count = var.sink == null ? 0 : 1

  name = local.rendered_name
  tags = merge(var.tags, local.governance_tags)
}

resource "aws_oam_sink_policy" "this" {
  count = var.sink == null ? 0 : 1

  sink_identifier = aws_oam_sink.this[0].arn
  policy          = local.sink_policy
}
