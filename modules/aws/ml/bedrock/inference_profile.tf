resource "aws_bedrock_inference_profile" "this" {
  for_each = var.inference_profiles

  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description

  model_source {
    copy_from = each.value.model_arn
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
