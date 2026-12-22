# Changelog

All notable changes to `modules/aws/analytics/opensearch/serverless` are recorded here. Releases
are tagged per module with semver (standard 05).

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one Amazon OpenSearch Serverless NextGen collection encrypted with the caller's
  customer managed key through `encryption_config` (no encryption security policy).
- NextGen collection group with standby replicas and explicit capacity limits (AWS defaults min 0,
  max 96), owned by default; `collection_group.create = false` joins an existing NextGen group.
- Network security policy `<rendered>-net`, private by default, with `aoss-data` VPC endpoint and
  Bedrock sources; opt-in public access and Dashboards.
- Data access policy `<rendered>-data` with reader, writer and admin tiers for same-account roles.
- `data_plane_policy_json` output with `aoss:APIAccessAll` and, for Dashboards,
  `aoss:DashboardsAccessAll`.
- Seven CloudWatch alarm keys through `observability/cloudwatch/alarm`, off by default.
- Plan-time validations V1 to V5 and X1 to X10, and late checks L1 to L5, each with a negative
  unit test. V2 also rejects `aws:` tag keys; X9 also rejects an OCU alarm on a group maximum of 0
  unless its key is disabled; X10 limits role ARNs to IAM's path and name characters.

### Recreation and data loss to plan for

- A change to `name`, `application`, `environment`, `collection.type` or `kms_key_arn` replaces the
  collection and **deletes its data**. AOSS snapshots restore only into the original collection.
- Switching between an owned and an existing group (`collection_group.create`) replaces the
  collection.
- The provider has no deletion protection for collections (hashicorp/terraform-provider-aws#48570),
  so a destroy deletes the data.
- Do not import an existing collection: the provider does not read `encryption_config` back, so the
  next apply plans a replacement.
