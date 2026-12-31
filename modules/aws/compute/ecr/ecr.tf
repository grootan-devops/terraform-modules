#trivy:ignore:AWS-0030
#trivy:ignore:AWS-0031
resource "aws_ecr_repository" "this" {
  for_each = local.repositories

  name                 = each.value.name
  image_tag_mutability = length(each.value.changeable_tags) > 0 && each.value.immutable_tags ? "IMMUTABLE_WITH_EXCLUSION" : each.value.immutable_tags ? "IMMUTABLE" : "MUTABLE"
  force_delete         = each.value.force_delete
  tags                 = merge(each.value.tags, local.tags, { Name = each.value.name })

  encryption_configuration {
    encryption_type = var.encryption == "customer_key" ? "KMS" : "AES256"
    kms_key         = each.value.kms_key_arn
  }

  dynamic "image_tag_mutability_exclusion_filter" {
    for_each = each.value.immutable_tags ? each.value.changeable_tags : []

    content {
      filter      = image_tag_mutability_exclusion_filter.value
      filter_type = "WILDCARD"
    }
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each = local.lifecycle_policies

  repository = aws_ecr_repository.this[each.key].name
  policy     = each.value
}

resource "aws_ecr_repository_policy" "this" {
  for_each = { for key, statements in local.repository_statements : key => statements if length(statements) > 0 }

  repository = aws_ecr_repository.this[each.key].name
  policy     = jsonencode({ Version = "2012-10-17", Statement = each.value })
}
