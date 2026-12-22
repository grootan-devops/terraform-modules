resource "aws_ecr_repository" "this" {
  name                 = local.rendered_name
  image_tag_mutability = var.repository.image_tag_mutability
  force_delete         = var.repository.force_delete
  tags                 = local.tags

  # Both arguments are ForceNew. The resolved key ARN is passed, not var.kms_key_arn: the API
  # returns an ARN, so a key ID would diff against it and replace the repository.
  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = data.aws_kms_key.this.arn
  }

  image_scanning_configuration {
    scan_on_push = true
  }

  dynamic "image_tag_mutability_exclusion_filter" {
    for_each = var.repository.image_tag_mutability_exclusions

    content {
      filter      = image_tag_mutability_exclusion_filter.value
      filter_type = "WILDCARD"
    }
  }
}
