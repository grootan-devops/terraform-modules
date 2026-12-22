# Changelog: `compute/batch`

Releases are tagged `aws/compute/batch/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Breaking rewrite of the partial module. Standard layout, `for_each` throughout (the `count`
  switches for the scheduling policy and the EventBridge resources are removed), and the flat
  `kms_key_arn` input with the standard inline key check.
- Fargate only. EC2 compute environments are removed.
- New typed inputs: `logs`, `compute_environments` (map), `scheduling_policies` (map), `job_queues`
  (map), `job_definitions` (map). The partial flat inputs (`create_scheduling_policy`,
  `custom_ecs_*_policies`, `cloudwatch_logs`, `eventbridge_*`) are removed.
- Job definitions take typed fields and build `containerProperties` in the module. Container
  properties no longer come in as a JSON string. Secrets are ARNs only.
- The module creates one execution role for all job definitions, with scoped permissions. The
  partial's `Resource = "*"` EventBridge policy is removed.
- EventBridge rules and targets are deferred (see README).
- Recreation: changing `name`, `environment` or `application` replaces every Batch resource.
