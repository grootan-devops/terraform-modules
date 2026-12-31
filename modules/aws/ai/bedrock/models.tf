resource "aws_bedrock_inference_profile" "this" {
  for_each = var.models

  name        = "${local.rendered_name}-${each.key}-${substr(sha256(jsonencode([each.value.model_arn, each.value.description])), 0, 6)}"
  description = each.value.description
  tags        = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  model_source {
    copy_from = each.value.model_arn
  }

  lifecycle {
    create_before_destroy = true
  }
}
