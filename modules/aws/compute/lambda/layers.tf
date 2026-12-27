resource "aws_lambda_layer_version" "this" {
  for_each = var.layers

  layer_name               = "${local.name}-${each.key}"
  description              = each.value.description
  license_info             = each.value.license
  compatible_runtimes      = length(each.value.runtimes) == 0 ? var.runtime[*] : each.value.runtimes
  compatible_architectures = [var.architecture]
  filename                 = each.value.file
  source_code_hash         = each.value.file == null ? null : filebase64sha256(each.value.file)
  s3_bucket                = try(each.value.s3.bucket, null)
  s3_key                   = try(each.value.s3.key, null)
  s3_object_version        = try(each.value.s3.version, null)
  skip_destroy             = each.value.keep_old_versions

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lambda_layer_version_permission" "this" {
  for_each = local.layer_shares

  layer_name      = aws_lambda_layer_version.this[each.value.label].layer_arn
  version_number  = aws_lambda_layer_version.this[each.value.label].version
  statement_id    = replace(each.key, "/", "-")
  action          = "lambda:GetLayerVersion"
  principal       = each.value.principal
  organization_id = each.value.organization_id
  skip_destroy    = var.layers[each.value.label].keep_old_versions
}
