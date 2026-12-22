# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `database/dynamodb` to the AWS module standard. Bump the major version (the
minor version while the module is pre-1.0). No `moved` or `removed` blocks are provided. The table
keeps its address `aws_dynamodb_table.this`, so state keeps the table; read the recreation notes
below before upgrading.

### Breaking changes

- Provider floor `hashicorp/aws >= 6.75.0`, no upper bound (was `>= 6.0.0, < 7.0.0`).
- `main.tf` is replaced by `dynamodb.tf` (table), `policy.tf`, `kinesis.tf`, `insights.tf`,
  `alarms.tf` and `data.tf`. The table address is unchanged.
- `name` is required and the table name is always `<application>-<environment>-<name>`. The old
  fallback to `<application>-<environment>` when `name` was empty is gone: a caller who relied on
  it must set `name`, or the table is replaced (the name is ForceNew; deletion protection blocks
  the destroy, so the apply fails safely until protection is lifted).
- `application` and `name` accept 1 to 64 characters from `A-Z a-z 0-9 _ . -`. `environment`
  accepts only `dev`, `staging` or `prod` (the old pattern accepted any lowercase string).
- `hash_key`, `range_key` and `attributes` are replaced by one required `key` object
  (`hash = { name, type }`, optional `range`). `attributes` is gone: the module derives the
  attribute definitions from the table and index keys.
- `billing_mode`, `read_capacity`, `write_capacity`, `on_demand_throughput` and `warm_throughput`
  move into `capacity` (`mode` = `on_demand` (default, was required with no default) or
  `provisioned`; `read_units`, `write_units`, `on_demand_max_read_units`,
  `on_demand_max_write_units`, `warm_read_units`, `warm_write_units`).
- `table_class` (was required), `pitr_recovery_period_in_days` (was required) and
  `deletion_protection_enabled` move into `table` (`table_class` default `STANDARD`,
  `pitr_recovery_days` default 35, `deletion_protection` default `true`).
- `global_secondary_indexes` changes from a list to a map keyed by index name; `hash_key` and
  `range_key` become `hash_keys` and `range_keys` lists (multi-attribute keys through
  `key_schema`). A GSI no longer inherits the table's capacity: in provisioned mode every GSI sets
  its own `read_units` and `write_units`. `projection_type` defaults to `ALL`.
- `local_secondary_indexes` changes from a list to a map keyed by index name, with
  `range_key = { name, type }`.
- `stream` keeps its meaning with a default `view_type` of `NEW_AND_OLD_IMAGES`, sent only when
  `enabled = true`.
- `enable_contributor_insights` (was required) and `contributor_insights_index_name` become
  `contributor_insights` (`enabled` default `false`, `mode`, `gsi_names`). The insights resource
  moves from `count` to `for_each` (key `table` or the index name): an existing insights resource
  is recreated.
- `kms_key_arn` accepts a KMS key ARN only (the old module accepted any string). The new inline key
  check fails the plan for a disabled, AWS managed, asymmetric, other-account, other-Region or
  other-partition key.
- `replicas` changes shape: the map is keyed by Region name (the `region_name` attribute is
  gone), `kms_key_arn` is required and non-null (a customer managed key ARN in that Region),
  `deletion_protection_enabled` becomes `deletion_protection` (default `true`),
  `point_in_time_recovery` defaults to `true` (was unset, so the provider's `false`), and
  `consistency_mode` is removed (fixed `EVENTUAL`; multi-Region strong consistency is not offered).
  Replicas now need `stream.enabled = true` with `NEW_AND_OLD_IMAGES` and on-demand capacity.
  `global_table_witness` is removed (the witness block could never plan: it read `region_name`
  from an object that only declared `consistency_mode`). A replica whose key or consistency mode
  changes is deleted and recreated by the provider (not the table).
- `tags` is capped at 42 caller entries (46 total with the 4 governance tags). The tag merge order flips: governance tags (`Application`,
  `Environment`, `Name`, `ManagedBy = "Terraform"`) now win over caller tags; `ManagedBy` is new.
- Outputs: `table_name` becomes `name`, `table_arn` becomes `arn`.

### Added

- `reader_role_arns` and `writer_role_arns`: same-account role maps that generate the table
  resource-based policy (`aws_dynamodb_resource_policy.this`). A policy attached out of band is
  overwritten on the first apply that sets either map. Cross-account roles fail at plan.
- `kinesis = { enabled, stream_arn }`: Kinesis Data Streams destination
  (`aws_dynamodb_kinesis_streaming_destination.this`). `enabled` is a static switch, so the
  destination plans when `stream_arn` comes from a stream created in the same apply (the spec's
  flat `kinesis_stream_arn` would fail that case with "Invalid count argument").
- `ttl` (`attribute_name`, `enabled`). `enabled` (default `true`) is not in the discovery spec:
  AWS needs the attribute name to disable TTL, so a live TTL is turned off with
  `attribute_name` kept and `enabled = false`.
- `alarms` through `observability/cloudwatch/alarm`, off by default: `read_key_range_throttle`,
  `write_key_range_throttle`, `read_provisioned_throttle`, `write_provisioned_throttle`,
  `read_capacity_utilization`, `write_capacity_utilization`, `read_max_on_demand_throttle`,
  `write_max_on_demand_throttle`.
- Outputs `id`, `kms_key_arn`, `stream_arn`, `index_arns`, `alarm_arns`. `stream_arn` is new: it is
  null while the stream is off and changes every time the stream is turned off and on (event-source
  mappings on it are replaced).
- Validations beyond the discovery spec: GSI and LSI names are unique, and
  `contributor_insights.gsi_names` may not contain `table`. Cross-variable rules sit on one
  variable each (README section Validation placement and spec deviations).
- Plan-time validations V1 to V18 and late checks L1 to L4 and L6 (README). Each has a test,
  except the V2 rendered-name length rule (3 to 255 characters), which cannot fail. L4 is tested
  for account, Region and partition (`arn:aws-cn` stream).
- V11 now also rejects `local_secondary_indexes` on a table without a sort key (`key.range`
  null); the rule sits on `key`.
- `examples/minimal`, `examples/complete`, compositions `dynamodb-key` and `dynamodb-lambda`, and a
  sandbox test (written, not run).
- Global tables (version 2019.11.21, multi-Region eventual consistency) through `replicas`, a map
  keyed by Region of `{ kms_key_arn, deletion_protection, point_in_time_recovery }`, default `{}`.
  Replicas are inline `replica` blocks on `aws_dynamodb_table.this` (no new resource address, no
  provider alias) with `propagate_tags = true`, so the table's tags, governance tags included,
  reach every replica. With `replicas = {}` the plan is the same as before.
- Inline key check for each replica key (`data.aws_kms_key.replica`, read in the replica's Region
  with the data source's `region` argument): enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, caller's account.
- Outputs `replica_arns` (Region to replica ARN, known at plan) and `replica_stream_arns` (Region
  to that replica's stream ARN); both `{}` without replicas.
- Plan-time validations V19 to V25 on `replicas` (Region format, no Region twice, stream on with
  `NEW_AND_OLD_IMAGES`, on-demand capacity, `kms_key_arn` non-null, key ARN form, key in the
  replica's Region) and late checks L7 (no replica in the table's Region) and L8 (replica key
  partition), each with a negative unit test, plus negative tests for each replica key check.
- `docs/architecture.svg`, the architecture diagram the README shows.

### Not in this release

- **Autoscaling.** `management/auto-scaling` does not exist yet, so there is no `autoscaling`
  input. Do not attach Application Auto Scaling to the table outside the module: the next apply
  resets the capacity. The additive path (a later minor release, no change for existing callers):
  a nullable `autoscaling` object for table read and write targets through
  `management/auto-scaling`; validation that it needs provisioned mode; `autoscaling.tf` and the
  outputs `autoscaling_target_ids` and `autoscaling_policy_arns`; a second table address
  `aws_dynamodb_table.autoscaled` with `ignore_changes` on capacity, reached by a documented
  `terraform state mv`; index-level targets only once the standalone GSI resource is stable. See
  the README section Capacity and autoscaling.
- Multi-Region strong consistency (MRSC) and witness Regions; per-replica table class and tags
  (the provider's inline `replica` block has neither); provisioned global tables (they need write
  auto scaling); restore and S3 import; cross-account principals (Wave 6).

### Migration notes

1. Rename inputs as listed above. Move `hash_key`, `range_key` and `attributes` into `key`; list
   only key attributes, the module derives the rest.
2. Give every provisioned GSI its own `read_units` and `write_units`.
3. Pass the key ARN, not an alias or key ID, and make sure the key passes the inline check.
4. Set `name` if you relied on the empty-name fallback, or plan for a replacement.
5. Run `terraform plan` and check: the table should update in place (tags, `ManagedBy`); the
   Contributor Insights resource is replaced; a resource policy appears if you set a role map;
   replicas not listed in `replicas` are removed.
   Replicas: key `replicas` by Region (`{ "us-west-2" = { kms_key_arn = ... } }`), give each the
   key ARN it already uses (a different ARN recreates that replica), rename
   `deletion_protection_enabled` to `deletion_protection`, and drop `region_name` and
   `consistency_mode`. A replica that had PITR unset gets PITR turned on.
6. Update references from `table_name` and `table_arn` to `name` and `arn`.
7. TTL: to turn TTL off on a live table, keep `ttl.attribute_name` and set `ttl.enabled = false`.
   Setting `attribute_name = null` on a table with TTL on fails at apply (AWS needs the name to
   disable TTL).
8. `stream_arn`: wiring it into `compute/lambda` `event_sources` takes two applies today. On the
   first apply the stream ARN is unknown and `compute/lambda` cannot plan with an unknown stream
   ARN (its generated role policy set becomes unknown); create the table with the stream on first,
   then add the event source.
9. Kinesis: use `kinesis = { enabled = true, stream_arn = <arn> }`.
