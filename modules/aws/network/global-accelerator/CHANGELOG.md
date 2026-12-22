# Changelog

All notable changes to `modules/aws/network/global-accelerator` are recorded here. Releases are
tagged `aws/network/global-accelerator/v<version>` (standard 05).

## Unreleased (0.1.0)

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one Global Accelerator standard accelerator (IPV4 or DUAL_STACK, optional BYOIP
  addresses), TCP and UDP listeners with port ranges and client affinity, one endpoint group per
  listener and Region with ALB, NLB, EC2 instance and Elastic IP endpoints given as ARNs, weights,
  client IP preservation, cross-account attachments, health checks, traffic dials and port
  overrides.
- Flow logs to a caller-owned S3 bucket, on by default (`flow_logs.enabled = false` opts out), and
  the `flow_logs_bucket_policy_json` output.
- Alarms through `observability/cloudwatch/alarm`, off by default: `unhealthy_endpoints`,
  `no_healthy_endpoints`, `tcp_aga_resets` and, for DUAL_STACK, `flows_dropped_no_endpoint`.
- Preconditions: the provider must be in `us-west-2` (aws partition); an endpoint in another account
  needs `attachment_arn`.
- Plan-time validation of every rule listed in the README, each with a negative unit test.
- No KMS input (the service has no encryption at rest); exception documented in the README.

### Recreation

- Changing a listener key, an endpoint group Region key or `accelerator.ip_addresses` replaces the
  affected resources. Replacing the accelerator releases its static IP addresses.
