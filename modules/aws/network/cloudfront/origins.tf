resource "aws_cloudfront_origin_access_control" "this" {
  for_each = local.access_controls

  name                              = "${local.rendered_name}-${each.key}"
  description                       = "Signs requests of ${local.rendered_name} to ${each.key} origins"
  origin_access_control_origin_type = each.key
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_vpc_origin" "this" {
  for_each = local.vpc_origins

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  vpc_origin_endpoint_config {
    name                   = "${local.rendered_name}-${each.key}"
    arn                    = each.value.arn
    http_port              = each.value.http_port
    https_port             = each.value.https_port
    origin_protocol_policy = local.protocols[each.value.protocol]

    origin_ssl_protocols {
      items    = ["TLSv1.2"]
      quantity = 1
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lambda_permission" "url" {
  for_each = { for label, origin in var.origins : label => origin.function_arn if origin.type == "lambda" }

  region                 = split(":", each.value)[3]
  statement_id           = "${local.rendered_name}-${each.key}-url"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = each.value
  principal              = "cloudfront.amazonaws.com"
  source_arn             = local.distribution_arn
  function_url_auth_type = "AWS_IAM"
}

resource "aws_lambda_permission" "invoke" {
  for_each = { for label, origin in var.origins : label => origin.function_arn if origin.type == "lambda" }

  region        = split(":", each.value)[3]
  statement_id  = "${local.rendered_name}-${each.key}-invoke"
  action        = "lambda:InvokeFunction"
  function_name = each.value
  principal     = "cloudfront.amazonaws.com"
  source_arn    = local.distribution_arn
}

resource "aws_cloudfront_anycast_ip_list" "this" {
  count = var.static_ips == null ? 0 : var.static_ips.existing == null ? 1 : 0

  # Another number makes a new list before the old one goes, so it needs another name.
  name     = var.static_ips.ip_count == 21 ? local.rendered_name : "${local.rendered_name}-${var.static_ips.ip_count}"
  ip_count = var.static_ips.ip_count
  tags     = local.tags

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_trust_store" "this" {
  count = var.client_certificates == null ? 0 : var.client_certificates.trust_store == null ? 1 : 0

  name = local.rendered_name
  tags = local.tags

  ca_certificates_bundle_source {
    ca_certificates_bundle_s3_location {
      bucket  = var.client_certificates.bucket
      key     = var.client_certificates.key
      region  = var.client_certificates.region
      version = var.client_certificates.version
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}
