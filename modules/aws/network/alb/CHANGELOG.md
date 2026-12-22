# Changelog

All notable changes to `modules/aws/network/alb` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this module
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

- Breaking: needs Terraform `>= 1.17.0`.

### Changed

- **Breaking:** the module is rewritten to the AWS module standard. No input, output or state
  address of the previous version is kept, and no `moved` blocks are provided. Plan for the
  load balancer, its listeners, target groups and security group to be recreated; the load
  balancer gets a new `dns_name`, so update Route 53 records, CloudFront origins and WAF
  associations. With deletion protection on, set `load_balancer.deletion_protection = false` and
  apply before the replacement.
  - Requires Terraform `>= 1.9.0` and `hashicorp/aws >= 6.75.0`.
  - Inputs: `application`, `environment` (`dev`, `staging`, `prod`), `name`, `tags`, `network`,
    `security_group`, `load_balancer`, `access_logs` (required), `connection_logs`,
    `health_check_logs`, `target_groups`, `listeners`, `alarms`.
  - Outputs: `id`, `arn`, `name`, `dns_name`, `endpoint`, `zone_id`, `arn_suffix`,
    `security_group_id`, `target_group_arns`, `target_group_arn_suffixes`, `listener_arns`,
    `listener_rule_arns`, `access_logs_bucket_policy_statement_json`, `alarm_arns`.
  - Internal by default; access logs on by default; deletion protection on by default; HTTPS
    listeners default to `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`; HTTP listeners only
    redirect or return fixed responses.
  - Target group names always carry a 4-character hash of the attributes that force replacement,
    and target groups use `create_before_destroy`.
  - Alarms go through `observability/cloudwatch/alarm` and are off by default.
  - Plan-time checks include `health_check.matcher` ranges (200 to 499 for HTTP1 and HTTP2, 0 to
    99 for GRPC) and the 255-character limit on the security group name and description.
