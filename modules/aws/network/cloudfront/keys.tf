resource "aws_cloudfront_public_key" "this" {
  for_each = var.public_keys

  name        = "${local.rendered_name}-${each.key}"
  comment     = "Key ${each.key} of ${local.rendered_name}"
  encoded_key = each.value

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
    ignore_changes        = [encoded_key]
  }
}

resource "aws_cloudfront_key_group" "this" {
  for_each = var.key_groups

  name    = "${local.rendered_name}-${each.key}"
  comment = "Signers ${each.key} of ${local.rendered_name}"
  items   = [for label in each.value : aws_cloudfront_public_key.this[label].id]

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_field_level_encryption_profile" "this" {
  for_each = var.field_encryption

  name    = "${local.rendered_name}-${each.key}"
  comment = "Fields ${each.key} of ${local.rendered_name}"

  encryption_entities {
    items {
      public_key_id = aws_cloudfront_public_key.this[each.value.public_key].id
      provider_id   = local.rendered_name

      field_patterns {
        items = each.value.fields
      }
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_field_level_encryption_config" "this" {
  for_each = var.field_encryption

  comment = "Fields ${each.key} of ${local.rendered_name}"

  content_type_profile_config {
    forward_when_content_type_is_unknown = false

    content_type_profiles {
      items {
        content_type = "application/x-www-form-urlencoded"
        format       = "URLEncoded"
        profile_id   = aws_cloudfront_field_level_encryption_profile.this[each.key].id
      }
    }
  }

  query_arg_profile_config {
    forward_when_query_arg_profile_is_unknown = false
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}
