# Changelog: `observability/cloudwatch/rum`

Releases are tagged `aws/observability/cloudwatch/rum/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one CloudWatch RUM app monitor (`aws_rum_app_monitor`) named
  `<application>-<environment>-<name>` for one domain, using a caller-supplied Cognito identity pool.
- The identity pool is given as its ARN; the module passes the pool ID to the provider.
- Output `id` is the app monitor ID the RUM snippet uses (the plan's `app_monitor_id`).
- No `kms_key_arn`: the app monitor resource has no customer managed key argument. RUM stores events in
  CloudWatch Logs managed by the service. Plan row 5.27 marked K; this is recorded as not supported.
- Alarms (standard 3.1) deferred: no alarms in this release.
- Backup (standard 3.2) not applicable: the module owns no data store.
