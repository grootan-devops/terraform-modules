# Changelog

All notable changes to `modules/aws/analytics/kinesis` are recorded here, including breaking
changes and resource recreation. Each release has its own semver tag.

## 0.1.0 (unreleased)

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- Kinesis data stream `<application>-<environment>-<name>`, always encrypted with the caller's
  customer managed key (`kms_key_arn`, checked inline in `data.tf`).
- Capacity: on-demand by default, provisioned with `capacity.shard_count`.
- Retention fixed at 24 hours (`retention_period = 24`), not an input.
- `stream` settings: maximum record size, shard-level metrics, `enforce_consumer_deletion`.
- Enhanced fan-out consumers (`consumers`, at most 20), named
  `<application>-<environment>-<name>-<key>` (at most 128 characters, checked at plan).
- Stream and consumer resource policies from `producer_role_arns`, `consumer_role_arns` and
  `consumers[*].role_arns`, same account and partition only.
- Identity policy outputs: `producer_policy_json`, `consumer_policy_json`,
  `consumer_efo_policy_json`, scoped by the `aws:kinesis:arn` encryption context.
- Optional CloudWatch alarms through `observability/cloudwatch/alarm` (off by default). Lag
  alarms default to 43200000 ms, half the 24-hour retention.

### Removed (before the first release)

- `stream.retention_hours` (was 24 to 8760 hours). Retention above 24 hours is the paid
  extended-retention option, which the owner rule excludes. Terraform silently drops an unknown
  object attribute, so a caller that still sets `stream.retention_hours` gets no error and a
  24-hour stream: remove the attribute from the call.

### Changed (before the first release)

- Consumer names are `<application>-<environment>-<name>-<key>` instead of the bare `consumers`
  key (standard 12 sub-resource naming). The `Name` tag and the alarm `ConsumerName` dimension
  follow. Output maps stay keyed by the `consumers` key.

### Changed (before the first release)

- `tags` limit counts the caller's keys plus the 4 governance tags (union of keys) against 46,
  as standard 12 and `database/keyspaces` and `database/dsql` do. 43 or more caller keys that do
  not repeat a governance key now fail at plan (before: up to 46 were accepted, which could reach
  50 tags with the governance tags and leave no room for `default_tags`).
- Sandbox test: the `setup_rsa_key` run has `state_key = "rsa_key"`, so it no longer shares (and
  replaces) the state of the `setup_key` run; both call `security/kms`.

### Not included

- Extended and long-term retention, warm throughput and On-demand Advantage (owner rule: no
  paid or premium options).
