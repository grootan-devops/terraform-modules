variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  origins = {
    files = { type = "s3", domain_name = "files.s3.eu-west-1.amazonaws.com" }
  }
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudfront_distribution" {
    defaults = { id = "E123", arn = "arn:aws:cloudfront::111122223333:distribution/E123", domain_name = "d123.cloudfront.net" }
  }

  mock_resource "aws_cloudfront_multitenant_distribution" {
    defaults = { id = "E456", arn = "arn:aws:cloudfront::111122223333:distribution/E456", domain_name = "d456.cloudfront.net" }
  }

  mock_resource "aws_cloudfront_function" {
    defaults = { arn = "arn:aws:cloudfront::111122223333:function/mocked" }
  }

  mock_resource "aws_cloudfront_key_value_store" {
    defaults = { arn = "arn:aws:cloudfront::111122223333:key-value-store/mocked" }
  }

  mock_resource "aws_cloudfront_realtime_log_config" {
    defaults = { arn = "arn:aws:cloudfront::111122223333:realtime-log-config/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_cloudfront_distribution.this[0].enabled && aws_cloudfront_distribution.this[0].is_ipv6_enabled && aws_cloudfront_distribution.this[0].http_version == "http2and3" && aws_cloudfront_distribution.this[0].default_root_object == "index.html" && aws_cloudfront_distribution.this[0].price_class == "PriceClass_100" && aws_cloudfront_distribution.this[0].viewer_certificate[0].cloudfront_default_certificate
    error_message = "A site with the name of AWS."
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https" && aws_cloudfront_distribution.this[0].default_cache_behavior[0].cache_policy_id == "658327ea-f89d-4fab-a63d-7e88639e58f6" && aws_cloudfront_distribution.this[0].default_cache_behavior[0].origin_request_policy_id == null && aws_cloudfront_distribution.this[0].default_cache_behavior[0].response_headers_policy_id == "67f7725c-6f97-4210-82d7-5512b31e9d03" && length(aws_cloudfront_distribution.this[0].default_cache_behavior[0].allowed_methods) == 2
    error_message = "HTTPS, copies, security headers, and only reading."
  }

  assert {
    condition     = jsonencode(keys(aws_cloudfront_origin_access_control.this)) == jsonencode(["s3"]) && aws_cloudfront_origin_access_control.this["s3"].signing_behavior == "always" && length(one([for origin in aws_cloudfront_distribution.this[0].origin : origin if origin.origin_id == "files"]).custom_origin_config) == 0
    error_message = "The bucket stays private."
  }

  assert {
    condition     = length(aws_cloudfront_multitenant_distribution.this) + length(aws_cloudfront_vpc_origin.this) + length(aws_cloudfront_function.this) + length(aws_cloudfront_anycast_ip_list.this) + length(aws_cloudfront_trust_store.this) + length(aws_cloudfront_continuous_deployment_policy.this) + length(aws_cloudfront_monitoring_subscription.this) + length(aws_cloudwatch_log_delivery.this) + length(module.realtime_role) + length(output.alarm_arns) + length(output.static_ips) == 0 && output.domain_name == "d123.cloudfront.net"
    error_message = "Nothing paid by the month, and nothing else, is on."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    domain_names    = ["www.example.com"]
    certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a"
    web_acl_arn     = "arn:aws:wafv2:us-east-1:111122223333:global/webacl/a/b"
    edge_locations  = "all"
    http_version    = "http2"
    origins = {
      files = { type = "s3", domain_name = "files.s3.eu-west-1.amazonaws.com", shield_region = "eu-west-1" }
      api   = { type = "private", domain_name = "api.example.com", arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/a/0", protocol = "http", http_port = 8080 }
      other = { type = "private", domain_name = "b.example.com", vpc_origin = { id = "vo_1", account_id = "444455556666" } }
      func  = { type = "lambda", domain_name = "a.lambda-url.eu-central-1.on.aws", function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:f" }
      shop  = { type = "web", domain_name = "shop.example.org", path = "/v1", headers = { X-Origin = "a" }, client_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a", ip_type = "dualstack" }
    }
    origin_groups    = { safe = { first = "files", second = "shop" } }
    default_behavior = { origin = "safe", functions = { request = "go" }, response_headers = "own" }
    behaviors = [
      { path = "/api/*", origin = "api", grpc = true, http = "refuse", forward = "own", cache = "short", field_encryption = "card", realtime_logs = "live" },
      { path = "/private/*", origin = "files", key_groups = ["app"], response_headers = "none", methods = "read_options", cache = "origin" },
      { path = "/edge", origin = "func", lambda_functions = { origin-request = { arn = "arn:aws:lambda:us-east-1:111122223333:function:e:3", include_body = true } } },
    ]
    cache_policies            = { short = { default_seconds = 5, headers = ["X-A"], cookies = ["*"], except_query_strings = ["utm"] } }
    request_policies          = { own = { headers = ["*"], cookies = ["a"], query_strings = ["*"] } }
    response_headers_policies = { own = { content_security_policy = "default-src 'self'", cors = { origins = ["https://a.example.com"], expose = ["X-B"] }, add = { X-C = "1" }, remove = ["Server"], server_timing_percent = 1 }, bare = { hsts_seconds = 0, no_sniff = false, frames = "none", referrer = "none" } }
    functions                 = { go = { code = "function handler(event) { return event.request; }", key_value_store = "moved" } }
    key_value_stores          = { moved = { values = { "/a" = "/b" } }, free = {} }
    public_keys               = { app = "-----BEGIN PUBLIC KEY-----\nabc\n-----END PUBLIC KEY-----" }
    key_groups                = { app = ["app"] }
    field_encryption          = { card = { public_key = "app", fields = ["card_number"] } }
    error_pages               = { "404" = { page = "/404.html" }, "500" = { cache_seconds = 0 } }
    countries                 = { except = ["KP"] }
    client_certificates       = { bucket = "ca", key = "ca.pem", mode = "optional" }
    connection_function       = { code = "function connectionHandler(c) { c.allow(); }", key_value_store = "free" }
    cache_tag_header          = "Cache-Tag"
    static_ips                = { ip_count = 3 }
    ipv6                      = false
    rollout                   = { staging_domain_name = "d9.cloudfront.net", percent = 10, sticky_seconds = 300 }
    logs                      = { create = true, retention_in_days = 30 }
    kms_key_arn               = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    realtime_logs             = { live = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/s", sample_percent = 5, kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    extra_metrics             = true
    alarms                    = { create = true, disabled = ["client_errors"] }
  }

  assert {
    condition     = length(aws_cloudfront_distribution.this[0].origin) == 5 && one([for origin in aws_cloudfront_distribution.this[0].origin : origin if origin.origin_id == "api"]).vpc_origin_config[0].vpc_origin_id == aws_cloudfront_vpc_origin.this["api"].id && one([for origin in aws_cloudfront_distribution.this[0].origin : origin if origin.origin_id == "other"]).vpc_origin_config[0].owner_account_id == "444455556666" && one([for origin in aws_cloudfront_distribution.this[0].origin : origin if origin.origin_id == "shop"]).custom_origin_config[0].origin_mtls_config[0].client_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/a" && one([for origin in aws_cloudfront_distribution.this[0].origin : origin if origin.origin_id == "files"]).origin_shield[0].origin_shield_region == "eu-west-1" && aws_cloudfront_vpc_origin.this["api"].vpc_origin_endpoint_config[0].http_port == 8080
    error_message = "Each kind of origin must reach AWS."
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].default_cache_behavior[0].target_origin_id == "safe" && aws_cloudfront_distribution.this[0].default_cache_behavior[0].response_headers_policy_id == aws_cloudfront_response_headers_policy.this["own"].id && length(aws_cloudfront_distribution.this[0].default_cache_behavior[0].function_association) == 1 && [for behavior in aws_cloudfront_distribution.this[0].ordered_cache_behavior : behavior.path_pattern] == ["/api/*", "/private/*", "/edge"]
    error_message = "The rules must stay in order."
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].viewer_protocol_policy == "https-only" && aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].grpc_config[0].enabled && aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].cache_policy_id == aws_cloudfront_cache_policy.this["short"].id && aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].origin_request_policy_id == aws_cloudfront_origin_request_policy.this["own"].id && aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].realtime_log_config_arn == "arn:aws:cloudfront::111122223333:realtime-log-config/mocked" && length(aws_cloudfront_distribution.this[0].ordered_cache_behavior[1].trusted_key_groups) == 1 && aws_cloudfront_distribution.this[0].ordered_cache_behavior[1].response_headers_policy_id == null && aws_cloudfront_distribution.this[0].ordered_cache_behavior[2].cache_policy_id == "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" && aws_cloudfront_distribution.this[0].ordered_cache_behavior[2].origin_request_policy_id == "b689b0a8-53d0-40ab-baf2-68738e2966ac"
    error_message = "Labels and ready-made policies must be found."
  }

  assert {
    condition     = aws_cloudfront_cache_policy.this["short"].parameters_in_cache_key_and_forwarded_to_origin[0].cookies_config[0].cookie_behavior == "all" && aws_cloudfront_cache_policy.this["short"].parameters_in_cache_key_and_forwarded_to_origin[0].query_strings_config[0].query_string_behavior == "allExcept" && aws_cloudfront_origin_request_policy.this["own"].headers_config[0].header_behavior == "allViewer" && length(aws_cloudfront_response_headers_policy.this["bare"].security_headers_config[0].frame_options) == 0
    error_message = "Policies must have what you name."
  }

  assert {
    condition     = aws_lambda_permission.url["func"].region == "eu-central-1" && aws_lambda_permission.url["func"].function_url_auth_type == "AWS_IAM" && length(aws_lambda_permission.invoke) == 1
    error_message = "Only this site may call the function."
  }

  assert {
    condition     = jsonencode(keys(aws_cloudfrontkeyvaluestore_keys_exclusive.this)) == jsonencode(["moved"]) && length(aws_cloudfront_key_group.this) == 1 && length(aws_cloudfront_field_level_encryption_config.this) == 1
    error_message = "Tables, keys and encrypted fields."
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].viewer_mtls_config[0].mode == "optional" && length(aws_cloudfront_distribution.this[0].connection_function_association) == 1 && aws_cloudfront_distribution.this[0].cache_tag_config[0].header_name == "Cache-Tag" && aws_cloudfront_anycast_ip_list.this[0].ip_count == 3 && aws_cloudfront_continuous_deployment_policy.this[0].traffic_config[0].single_weight_config[0].weight == 0.1
    error_message = "Certificates, fixed addresses and a rollout."
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].restrictions[0].geo_restriction[0].restriction_type == "blacklist" && length(aws_cloudfront_distribution.this[0].custom_error_response) == 2 && aws_cloudfront_distribution.this[0].viewer_certificate[0].minimum_protocol_version == "TLSv1.2_2025"
    error_message = "Countries, errors and TLS."
  }

  assert {
    condition     = length(module.logs) == 1 && aws_cloudwatch_log_delivery_source.this[0].log_type == "ACCESS_LOGS" && length(module.realtime_role) == 1 && length(aws_cloudfront_monitoring_subscription.this) == 1 && jsonencode(keys(output.alarm_arns)) == jsonencode(["function_errors_go", "server_errors", "slow_origin"])
    error_message = "Logs, metrics and alarms."
  }
}

run "single_page_app_to_a_bucket" {
  command   = apply
  state_key = "spa"

  variables {
    single_page_app = true
    http_version    = "http2"
    logs            = { create = true, bucket = { arn = "arn:aws:s3:::logs", prefix = "site" }, format = "parquet" }
    rollout         = { staging_domain_name = "d9.cloudfront.net", header = "aws-cf-cd-test", value = "1" }
  }

  assert {
    condition     = alltrue([for page in aws_cloudfront_distribution.this[0].custom_error_response : page.response_code == 200 && page.response_page_path == "/index.html"]) && length(module.logs) == 0 && length(aws_cloudwatch_log_delivery.this) == 1 && aws_cloudfront_continuous_deployment_policy.this[0].traffic_config[0].type == "SingleHeader"
    error_message = "Unknown addresses go to the app."
  }
}

run "an_api" {
  command   = apply
  state_key = "api"

  variables {
    origins      = { api = { type = "web", domain_name = "api.example.com" } }
    http_version = "http2"
    staging      = true
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].staging && aws_cloudfront_distribution.this[0].default_root_object == null && length(aws_cloudfront_distribution.this[0].default_cache_behavior[0].allowed_methods) == 7 && aws_cloudfront_distribution.this[0].default_cache_behavior[0].cache_policy_id == "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" && length(aws_cloudfront_origin_access_control.this) == 0
    error_message = "An API must not keep copies."
  }
}

run "multi_tenant" {
  command   = apply
  state_key = "tenants"

  variables {
    type              = "multi_tenant"
    certificate_arn   = "arn:aws:acm:us-east-1:111122223333:certificate/a"
    origins           = { files = { type = "s3", domain_name = "files.s3.eu-west-1.amazonaws.com", path = "/{{customer}}" }, api = { type = "web", domain_name = "api.example.com" } }
    default_behavior  = { origin = "files" }
    behaviors         = [{ path = "/api/*", origin = "api" }]
    tenant_parameters = { customer = { description = "Folder" }, color = { default = "red" } }
    connection_groups = { vip = { ipv6 = false } }
    tenants = {
      acme  = { domains = ["shop.acme.example"], certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a", parameters = { customer = "acme" }, connection_group = "vip", without_waf = true, only_countries = ["DE"] }
      other = { domains = ["b.example", "a.example"], managed_certificate = true, parameters = { customer = "other" } }
    }
  }

  assert {
    condition     = length(aws_cloudfront_distribution.this) == 0 && length(aws_cloudfront_multitenant_distribution.this[0].origin) == 2 && length(aws_cloudfront_multitenant_distribution.this[0].cache_behavior) == 1 && length(aws_cloudfront_multitenant_distribution.this[0].tenant_config[0].parameter_definition) == 2 && output.id == "E456"
    error_message = "One setup for all customers."
  }

  assert {
    condition     = aws_cloudfront_distribution_tenant.this["acme"].customizations[0].web_acl[0].action == "disable" && aws_cloudfront_distribution_tenant.this["acme"].customizations[0].geo_restriction[0].restriction_type == "whitelist" && aws_cloudfront_distribution_tenant.this["other"].managed_certificate_request[0].primary_domain_name == "a.example" && length(aws_cloudfront_distribution_tenant.this["other"].customizations) == 0 && !aws_cloudfront_connection_group.this["vip"].ipv6_enabled
    error_message = "Each customer has its own domains and rules."
  }
}

run "logs_in_wrong_region" {
  command = plan

  variables {
    logs       = { create = true }
    encryption = "aws_key"
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  expect_failures = [output.alarm_arns]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(60) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "type_fails" {
  command = plan

  variables {
    type = "x"
  }

  expect_failures = [var.type]
}

run "type_domains_fails" {
  command = plan

  variables {
    type            = "multi_tenant"
    domain_names    = ["a.example.com"]
    certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a"
  }

  expect_failures = [var.type]
}

run "comment_fails" {
  command = plan

  variables {
    comment = join("", [for index in range(129) : "a"])
  }

  expect_failures = [var.comment]
}

run "domain_names_fails" {
  command = plan

  variables {
    domain_names    = ["https://a.example.com"]
    certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a"
  }

  expect_failures = [var.domain_names]
}

run "domain_names_certificate_fails" {
  command = plan

  variables {
    domain_names = ["a.example.com"]
  }

  expect_failures = [var.domain_names]
}

run "certificate_arn_fails" {
  command = plan

  variables {
    certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/a"
  }

  expect_failures = [var.certificate_arn]
}

run "minimum_tls_fails" {
  command = plan

  variables {
    minimum_tls = "TLSv1"
  }

  expect_failures = [var.minimum_tls]
}

run "edge_locations_fails" {
  command = plan

  variables {
    edge_locations = "x"
  }

  expect_failures = [var.edge_locations]
}

run "http_version_fails" {
  command = plan

  variables {
    http_version = "x"
  }

  expect_failures = [var.http_version]
}

run "origins_type_fails" {
  command = plan

  variables {
    origins = { a = { type = "x", domain_name = "a.example.com" } }
  }

  expect_failures = [var.origins]
}

run "origins_private_fails" {
  command = plan

  variables {
    origins = { a = { type = "private", domain_name = "a.example.com" } }
  }

  expect_failures = [var.origins]
}

run "origins_arn_fails" {
  command = plan

  variables {
    origins = { a = { type = "private", domain_name = "a.example.com", arn = "x" } }
  }

  expect_failures = [var.origins]
}

run "origins_path_fails" {
  command = plan

  variables {
    origins = { a = { type = "web", domain_name = "a.example.com", path = "a/" } }
  }

  expect_failures = [var.origins]
}

run "origins_seconds_fails" {
  command = plan

  variables {
    origins = { a = { type = "web", domain_name = "a.example.com", connect_attempts = 4 } }
  }

  expect_failures = [var.origins]
}

run "origins_headers_fails" {
  command = plan

  variables {
    origins = { a = { type = "web", domain_name = "a.example.com", headers = { Host = "a" } } }
  }

  expect_failures = [var.origins]
}

run "origins_header_of_the_list_fails" {
  command = plan

  variables {
    origins = { a = { type = "web", domain_name = "a.example.com", headers = { Range = "a" } } }
  }

  expect_failures = [var.origins]
}

run "origins_header_authorization_with_a_bucket_fails" {
  command = plan

  variables {
    origins = { a = { type = "s3", domain_name = "a.s3.eu-west-1.amazonaws.com", headers = { Authorization = "a" } } }
  }

  expect_failures = [var.origins]
}

run "origins_limits" {
  command = plan

  variables {
    origins = { a = { type = "web", domain_name = "a.example.com", headers = { Authorization = "a" }, keepalive_seconds = 300, complete_seconds = 60 } }
  }

  assert {
    condition     = one(aws_cloudfront_distribution.this[0].origin).custom_origin_config[0].origin_keepalive_timeout == 300 && one(one(aws_cloudfront_distribution.this[0].origin).custom_header).name == "Authorization" && one(aws_cloudfront_distribution.this[0].origin).response_completion_timeout == 60
    error_message = "AWS takes 300 seconds, and a header Authorization for an address on the internet."
  }
}

run "origins_keepalive_fails" {
  command = plan

  variables {
    origins = { a = { type = "web", domain_name = "a.example.com", keepalive_seconds = 301 } }
  }

  expect_failures = [var.origins]
}

run "origin_groups_fails" {
  command = plan

  variables {
    origin_groups = { a = { first = "files", second = "files" } }
  }

  expect_failures = [var.origin_groups]
}

run "default_behavior_origin_fails" {
  command = plan

  variables {
    default_behavior = { origin = "x" }
  }

  expect_failures = [var.default_behavior]
}

run "default_behavior_methods_fails" {
  command = plan

  variables {
    default_behavior = { methods = "x" }
  }

  expect_failures = [var.default_behavior]
}

run "default_behavior_functions_fails" {
  command = plan

  variables {
    default_behavior = { functions = { request = "x" } }
  }

  expect_failures = [var.default_behavior]
}

run "default_behavior_lambda_fails" {
  command = plan

  variables {
    default_behavior = { lambda_functions = { x = { arn = "x" } } }
  }

  expect_failures = [var.default_behavior]
}

run "default_behavior_two_kinds_of_functions_fail" {
  command = plan

  variables {
    functions        = { go = { code = "x" } }
    default_behavior = { functions = { request = "go" }, lambda_functions = { viewer-response = { arn = "arn:aws:lambda:us-east-1:111122223333:function:e:3" } } }
  }

  expect_failures = [var.default_behavior]
}

run "default_behavior_logs_fails" {
  command = plan

  variables {
    default_behavior = { realtime_logs = "x" }
  }

  expect_failures = [var.default_behavior]
}

run "behaviors_origin_fails" {
  command = plan

  variables {
    behaviors = [{ path = "/a", origin = "x" }]
  }

  expect_failures = [var.behaviors]
}

run "behaviors_http_fails" {
  command = plan

  variables {
    behaviors = [{ path = "/a", http = "x" }]
  }

  expect_failures = [var.behaviors]
}

run "behaviors_functions_fails" {
  command = plan

  variables {
    behaviors = [{ path = "/a", functions = { x = "x" } }]
  }

  expect_failures = [var.behaviors]
}

run "behaviors_lambda_fails" {
  command = plan

  variables {
    behaviors = [{ path = "/a", lambda_functions = { origin-request = { arn = "x" } } }]
  }

  expect_failures = [var.behaviors]
}

run "behaviors_two_kinds_of_functions_fail" {
  command = plan

  variables {
    functions = { go = { code = "x" } }
    behaviors = [{ path = "/a", functions = { request = "go" }, lambda_functions = { viewer-request = { arn = "arn:aws:lambda:us-east-1:111122223333:function:e:3" } } }]
  }

  expect_failures = [var.behaviors]
}

run "behaviors_functions_and_origin_events" {
  command = plan

  variables {
    functions = { go = { code = "x" } }
    behaviors = [{ path = "/a", functions = { request = "go" }, lambda_functions = { origin-request = { arn = "arn:aws:lambda:us-east-1:111122223333:function:e:3" } } }]
  }

  assert {
    condition     = length(aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].function_association) == 1 && length(aws_cloudfront_distribution.this[0].ordered_cache_behavior[0].lambda_function_association) == 1
    error_message = "A function and Lambda work together at different events."
  }
}

run "behaviors_encryption_fails" {
  command = plan

  variables {
    behaviors = [{ path = "/a", field_encryption = "x" }]
  }

  expect_failures = [var.behaviors]
}

run "behaviors_twice_fails" {
  command = plan

  variables {
    behaviors = [{ path = "/a" }, { path = "/a" }]
  }

  expect_failures = [var.behaviors]
}

run "cache_policies_fails" {
  command = plan

  variables {
    cache_policies = { off = {} }
  }

  expect_failures = [var.cache_policies]
}

run "cache_policies_both_fails" {
  command = plan

  variables {
    cache_policies = { a = { cookies = ["a"], except_cookies = ["b"] } }
  }

  expect_failures = [var.cache_policies]
}

run "request_policies_fails" {
  command = plan

  variables {
    request_policies = { everything = {} }
  }

  expect_failures = [var.request_policies]
}

run "request_policies_both_fails" {
  command = plan

  variables {
    request_policies = { a = { headers = ["a"], except_headers = ["b"] } }
  }

  expect_failures = [var.request_policies]
}

run "response_headers_policies_fails" {
  command = plan

  variables {
    response_headers_policies = { security = {} }
  }

  expect_failures = [var.response_headers_policies]
}

run "response_headers_policies_cors_fails" {
  command = plan

  variables {
    response_headers_policies = { a = { cors = { origins = ["*"], credentials = true } } }
  }

  expect_failures = [var.response_headers_policies]
}

run "functions_fails" {
  command = plan

  variables {
    functions = { a = { code = "x", key_value_store = "x" } }
  }

  expect_failures = [var.functions]
}

run "key_value_stores_fails" {
  command = plan

  variables {
    key_value_stores = { A = {} }
  }

  expect_failures = [var.key_value_stores]
}

run "public_keys_fails" {
  command = plan

  variables {
    public_keys = { a = "x" }
  }

  expect_failures = [var.public_keys]
}

run "key_groups_fails" {
  command = plan

  variables {
    key_groups = { a = ["x"] }
  }

  expect_failures = [var.key_groups]
}

run "field_encryption_fails" {
  command = plan

  variables {
    field_encryption = { a = { public_key = "x", fields = ["a"] } }
  }

  expect_failures = [var.field_encryption]
}

run "error_pages_fails" {
  command = plan

  variables {
    error_pages = { "200" = {} }
  }

  expect_failures = [var.error_pages]
}

run "error_pages_app_fails" {
  command = plan

  variables {
    error_pages     = { "404" = { page = "/a" } }
    single_page_app = true
  }

  expect_failures = [var.error_pages]
}

run "countries_both_fails" {
  command = plan

  variables {
    countries = { only = ["DE"], except = ["FR"] }
  }

  expect_failures = [var.countries]
}

run "countries_code_fails" {
  command = plan

  variables {
    countries = { only = ["de"] }
  }

  expect_failures = [var.countries]
}

run "web_acl_arn_fails" {
  command = plan

  variables {
    web_acl_arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/webacl/a/b"
  }

  expect_failures = [var.web_acl_arn]
}

run "client_certificates_fails" {
  command = plan

  variables {
    client_certificates = { bucket = "a" }
  }

  expect_failures = [var.client_certificates]
}

run "client_certificates_with_http3_fail" {
  command = plan

  variables {
    client_certificates = { trust_store = { id = "ts" } }
  }

  expect_failures = [var.client_certificates]
}

run "client_certificates_without_https_fail" {
  command = plan

  variables {
    http_version        = "http2"
    client_certificates = { trust_store = { id = "ts" } }
    behaviors           = [{ path = "/open", http = "allow" }]
  }

  expect_failures = [var.client_certificates]
}

run "connection_function_fails" {
  command = plan

  variables {
    connection_function = { code = "x" }
  }

  expect_failures = [var.connection_function]
}

run "connection_function_store_fails" {
  command = plan

  variables {
    http_version        = "http2"
    client_certificates = { trust_store = { id = "ts" } }
    connection_function = { code = "x", key_value_store = "x" }
  }

  expect_failures = [var.connection_function]
}

run "static_ips_fails" {
  command = plan

  variables {
    edge_locations = "all"
    static_ips     = { ip_count = 5 }
  }

  expect_failures = [var.static_ips]
}

run "static_ips_without_all_edge_locations_fails" {
  command = plan

  variables {
    static_ips = { ip_count = 21 }
  }

  expect_failures = [var.static_ips]
}

run "all_edge_locations" {
  command = plan

  variables {
    edge_locations = "all"
  }

  assert {
    condition     = aws_cloudfront_distribution.this[0].price_class == "PriceClass_All"
    error_message = "All edge locations when asked for."
  }
}

run "static_ips_of_an_existing_list_with_ipv6" {
  command = plan

  variables {
    edge_locations = "all"
    static_ips     = { existing = { id = "aip_1" } }
  }

  assert {
    condition     = length(aws_cloudfront_anycast_ip_list.this) == 0 && aws_cloudfront_distribution.this[0].anycast_ip_list_id == "aip_1" && aws_cloudfront_distribution.this[0].is_ipv6_enabled
    error_message = "A list with both kinds of addresses must work with IPv6."
  }
}

run "staging_fails" {
  command = plan

  variables {
    http_version = "http2"
    staging      = true
    rollout      = { staging_domain_name = "a" }
  }

  expect_failures = [var.staging]
}

run "staging_with_http3_fails" {
  command = plan

  variables {
    staging = true
  }

  expect_failures = [var.staging]
}

run "rollout_fails" {
  command = plan

  variables {
    http_version = "http2"
    rollout      = { staging_domain_name = "a", percent = 50 }
  }

  expect_failures = [var.rollout]
}

run "rollout_sticky_fails" {
  command = plan

  variables {
    http_version = "http2"
    rollout      = { staging_domain_name = "a", sticky_seconds = 1 }
  }

  expect_failures = [var.rollout]
}

run "rollout_with_http3_fails" {
  command = plan

  variables {
    http_version = "http3"
    rollout      = { staging_domain_name = "a" }
  }

  expect_failures = [var.rollout]
}

run "rollout_with_complete_seconds_fails" {
  command = plan

  variables {
    http_version = "http2"
    origins      = { a = { type = "web", domain_name = "a.example.com", complete_seconds = 60 } }
    rollout      = { staging_domain_name = "a" }
  }

  expect_failures = [var.rollout]
}

run "tenant_parameters_fails" {
  command = plan

  variables {
    tenant_parameters = { a = {} }
  }

  expect_failures = [var.tenant_parameters]
}

run "connection_groups_type_fails" {
  command = plan

  variables {
    connection_groups = { a = {} }
  }

  expect_failures = [var.connection_groups]
}

run "connection_groups_fails" {
  command = plan

  variables {
    type              = "multi_tenant"
    connection_groups = { A = {} }
  }

  expect_failures = [var.connection_groups]
}

run "tenants_type_fails" {
  command = plan

  variables {
    tenants = { a = { domains = ["a.example"] } }
  }

  expect_failures = [var.tenants]
}

run "tenants_domains_fails" {
  command = plan

  variables {
    type    = "multi_tenant"
    tenants = { a = { domains = [] } }
  }

  expect_failures = [var.tenants]
}

run "tenants_parameters_fails" {
  command = plan

  variables {
    type              = "multi_tenant"
    tenant_parameters = { a = {} }
    tenants           = { a = { domains = ["a.example"] } }
  }

  expect_failures = [var.tenants]
}

run "tenants_group_fails" {
  command = plan

  variables {
    type    = "multi_tenant"
    tenants = { a = { domains = ["a.example"], connection_group = "x" } }
  }

  expect_failures = [var.tenants]
}

run "logs_format_fails" {
  command = plan

  variables {
    logs = { format = "parquet" }
  }

  expect_failures = [var.logs]
}

run "logs_retention_fails" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "realtime_logs_fails" {
  command = plan

  variables {
    realtime_logs = { a = { stream_arn = "x" } }
  }

  expect_failures = [var.realtime_logs]
}

run "extra_metrics_fails" {
  command = plan

  variables {
    type          = "multi_tenant"
    extra_metrics = true
  }

  expect_failures = [var.extra_metrics]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { server_errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "what_is_off_is_sent_as_off" {
  command   = apply
  state_key = "off"

  assert {
    condition     = aws_cloudfront_distribution.this[0].continuous_deployment_policy_id == "" && !aws_cloudfront_distribution.this[0].default_cache_behavior[0].grpc_config[0].enabled && length(aws_cloudfront_distribution.this[0].default_cache_behavior[0].trusted_key_groups) == 0
    error_message = "Without a value the provider keeps an old rollout, gRPC and signed links."
  }
}

run "lambda_origin_without_function_fails" {
  command = plan

  variables {
    origins = { func = { type = "lambda", domain_name = "a.lambda-url.eu-central-1.on.aws" } }
  }

  expect_failures = [var.origins]
}
