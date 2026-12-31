resource "aws_cloudfront_cache_policy" "this" {
  for_each = var.cache_policies

  name        = "${local.rendered_name}-${each.key}"
  comment     = "Copies of ${local.rendered_name}: ${each.key}"
  default_ttl = each.value.default_seconds
  min_ttl     = each.value.min_seconds
  max_ttl     = each.value.max_seconds

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_brotli = each.value.max_seconds > 0
    enable_accept_encoding_gzip   = each.value.max_seconds > 0

    headers_config {
      header_behavior = length(each.value.headers) > 0 ? "whitelist" : "none"

      dynamic "headers" {
        for_each = length(each.value.headers) > 0 ? [each.value.headers] : []

        content {
          items = headers.value
        }
      }
    }

    cookies_config {
      cookie_behavior = length(each.value.cookies) > 0 ? (contains(each.value.cookies, "*") ? "all" : "whitelist") : length(each.value.except_cookies) > 0 ? "allExcept" : "none"

      dynamic "cookies" {
        for_each = [for names in [setunion(each.value.cookies, each.value.except_cookies)] : names if length(names) > 0 && !contains(names, "*")]

        content {
          items = cookies.value
        }
      }
    }

    query_strings_config {
      query_string_behavior = length(each.value.query_strings) > 0 ? (contains(each.value.query_strings, "*") ? "all" : "whitelist") : length(each.value.except_query_strings) > 0 ? "allExcept" : "none"

      dynamic "query_strings" {
        for_each = [for names in [setunion(each.value.query_strings, each.value.except_query_strings)] : names if length(names) > 0 && !contains(names, "*")]

        content {
          items = query_strings.value
        }
      }
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_origin_request_policy" "this" {
  for_each = var.request_policies

  name    = "${local.rendered_name}-${each.key}"
  comment = "What the origin of ${local.rendered_name} sees: ${each.key}"

  headers_config {
    header_behavior = length(each.value.headers) > 0 ? (contains(each.value.headers, "*") ? "allViewer" : "whitelist") : length(each.value.except_headers) > 0 ? "allExcept" : "none"

    dynamic "headers" {
      for_each = [for names in [setunion(each.value.headers, each.value.except_headers)] : names if length(names) > 0 && !contains(names, "*")]

      content {
        items = headers.value
      }
    }
  }

  cookies_config {
    cookie_behavior = length(each.value.cookies) > 0 ? (contains(each.value.cookies, "*") ? "all" : "whitelist") : length(each.value.except_cookies) > 0 ? "allExcept" : "none"

    dynamic "cookies" {
      for_each = [for names in [setunion(each.value.cookies, each.value.except_cookies)] : names if length(names) > 0 && !contains(names, "*")]

      content {
        items = cookies.value
      }
    }
  }

  query_strings_config {
    query_string_behavior = length(each.value.query_strings) > 0 ? (contains(each.value.query_strings, "*") ? "all" : "whitelist") : length(each.value.except_query_strings) > 0 ? "allExcept" : "none"

    dynamic "query_strings" {
      for_each = [for names in [setunion(each.value.query_strings, each.value.except_query_strings)] : names if length(names) > 0 && !contains(names, "*")]

      content {
        items = query_strings.value
      }
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_response_headers_policy" "this" {
  for_each = var.response_headers_policies

  name    = "${local.rendered_name}-${each.key}"
  comment = "Headers of ${local.rendered_name}: ${each.key}"

  security_headers_config {
    dynamic "strict_transport_security" {
      for_each = each.value.hsts_seconds > 0 ? [each.value] : []

      content {
        access_control_max_age_sec = strict_transport_security.value.hsts_seconds
        include_subdomains         = strict_transport_security.value.hsts_subdomains
        preload                    = strict_transport_security.value.hsts_preload
        override                   = true
      }
    }

    dynamic "content_type_options" {
      for_each = each.value.no_sniff ? [true] : []

      content {
        override = true
      }
    }

    dynamic "frame_options" {
      for_each = [for value in [each.value.frames] : value if value != "none"]

      content {
        frame_option = frame_options.value
        override     = true
      }
    }

    dynamic "referrer_policy" {
      for_each = [for value in [each.value.referrer] : value if value != "none"]

      content {
        referrer_policy = referrer_policy.value
        override        = true
      }
    }

    dynamic "content_security_policy" {
      for_each = each.value.content_security_policy[*]

      content {
        content_security_policy = content_security_policy.value
        override                = true
      }
    }
  }

  dynamic "cors_config" {
    for_each = each.value.cors[*]

    content {
      access_control_allow_credentials = cors_config.value.credentials
      access_control_max_age_sec       = cors_config.value.max_age_seconds
      origin_override                  = true

      access_control_allow_headers {
        items = cors_config.value.headers
      }

      access_control_allow_methods {
        items = cors_config.value.methods
      }

      access_control_allow_origins {
        items = cors_config.value.origins
      }

      dynamic "access_control_expose_headers" {
        for_each = length(cors_config.value.expose) > 0 ? [cors_config.value.expose] : []

        content {
          items = access_control_expose_headers.value
        }
      }
    }
  }

  dynamic "custom_headers_config" {
    for_each = length(each.value.add) > 0 ? [each.value.add] : []

    content {
      dynamic "items" {
        for_each = custom_headers_config.value

        content {
          header   = items.key
          value    = items.value
          override = true
        }
      }
    }
  }

  dynamic "remove_headers_config" {
    for_each = length(each.value.remove) > 0 ? [each.value.remove] : []

    content {
      dynamic "items" {
        for_each = remove_headers_config.value

        content {
          header = items.value
        }
      }
    }
  }

  dynamic "server_timing_headers_config" {
    for_each = each.value.server_timing_percent[*]

    content {
      enabled       = true
      sampling_rate = server_timing_headers_config.value
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}
