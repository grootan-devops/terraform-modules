## 12. Naming and tagging

### Deterministic naming

Every module builds its base name the same way:

```hcl
locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
}
```

- A sub-resource adds a suffix, such as `-dlq` or `-public-${each.key}`.
- Never hardcode a name, or put a project, company or customer in one.

### Roles, alarms, alerts, dashboards

All start with the base name. Roles, alarms and alerts also have the `<service>`, which is the folder name of the module, so that two
modules with the same base name never use the same name:

| Resource | Name | Example |
| --- | --- | --- |
| IAM role | `<application>-<environment>-<name>-<service>-<purpose>-<region>` | `shop-prod-main-vpc-flow-logs-eu-central-1` |
| Policy in a role (inline) | What it allows, without the base name | `write-logs` |
| Policy of its own (`iam/role`) | `<application>-<environment>-<name>-<key>` | `shop-prod-orders-read-bucket` |
| Alarm | `<application>-<environment>-<name>-<service>-<alarm key>` | `shop-prod-main-vpc-address_usage` |
| Alert (EventBridge rule) | `<application>-<environment>-<name>-<service>-<label>` | `platform-prod-offices-vpn-replaced` |
| Dashboard | `<application>-<environment>-<name>-<label>` | `shop-prod-orders-overview` |

- The Region is in the name of a role because IAM is the same for all Regions. `security/iam/role` shortens a name above 64 characters.
- `transit-gateway/hub` uses `transit-gateway`, `ses/sending` uses `ses-sending` and `ses/receiving` uses `ses-receiving`, `storage/s3/files` uses `s3-files`, `analytics/opensearch/domain` uses `opensearch`, `analytics/opensearch/serverless` uses `opensearch-serverless`, `analytics/opensearch/ingestion` uses `opensearch-ingestion`, `storage/s3/express` uses `s3-express`, `ai/agentcore/gateway` uses `agentcore-gateway`, and `account-settings/bedrock` uses `bedrock-account`: the folder name alone would say too little. `security/iam/role` and `observability/cloudwatch/alarm` take the name as the caller gives it.

### Log groups

`/aws/<service>/<application>-<environment>-<name>/<log>`, such as `/aws/vpc/shop-prod-main/flow-logs`.

- The last part is always there, also when the module has only one log, so that a second one can follow.
- Use `/aws/vendedlogs/<service>/...` when AWS delivers the log itself through a resource policy. AWS then needs no long policy.
- Where AWS fixes the name, such as `/aws/lambda/<function>`, use that name.

### Length limits and deterministic truncation

AWS limits differ, and changing a name usually replaces the resource. Where the limit is short, shorten
the name and add a hash of the full name, so two long names cannot collide. Where no rule is listed here,
validate the length of the full name at plan.

| Resource | Limit | Valid characters | Mitigation |
| --- | :---: | --- | --- |
| `aws_lb`, `aws_lb_target_group` | 1–32 | `^[a-zA-Z0-9-]+$`, no leading or trailing hyphen | Truncate to 27 characters, then `-`, then a 4-character MD5 of the full name |
| `aws_s3_bucket` | 3–63 | lowercase, digits, hyphen, period | Global namespace. Use `bucket_name_override`, or append a deterministic account or region hash |
| `aws_iam_role` | 1–64 | `^[a-zA-Z0-9+=,.@_-]+$` | Truncate the name to 58 characters, then `-`, then a 5-character MD5 of the full name (64 characters in total) |
| `aws_db_instance` | 1–63 | starts with a letter; lowercase, digits, single hyphens, none at the end | No truncation: the name is in the address. The plan fails above 63, and the caller sets `instance_name` |
| `aws_rds_cluster`, `aws_neptune_cluster` | 1–63 | starts with a letter; lowercase, digits, single hyphens, none at the end | No truncation. The plan fails above 63, and the caller sets `cluster_name` |
| `aws_elasticache_replication_group`, `aws_elasticache_serverless_cache`, `aws_memorydb_cluster` | 1–40 | starts with a letter; lowercase, digits, single hyphens, none at the end | No truncation. The plan fails above 40, and the caller sets `cluster_name` |
| `aws_dax_cluster` | 1–20 | starts with a letter; lowercase, digits, single hyphens, none at the end | No truncation: the name is in the address and in public certificate logs. The plan fails above 20, and the caller sets `cluster_name` |
| `aws_keyspaces_keyspace` | 1–48 | letters, digits and `_`, not `_` first | `<application>_<environment>_<name>`, with each `-` as `_`. No truncation: a longer name fails at plan, and the caller sets `keyspace_name` |
| `aws_bedrockagent_knowledge_base`, `aws_bedrockagent_data_source` | 1–100 | letters, digits, single `-` or `_`, not at the start or end | No truncation: a longer name fails at plan. The name of a source is its label |
| `aws_bedrockagentcore_harness`, `aws_bedrockagentcore_agent_runtime`, `aws_bedrockagentcore_memory` | 1–40 for a harness, 1–48 for the others | starts with a letter; letters, digits and `_` | `<application>_<environment>_<name>`, with each `-` as `_`. No truncation: a longer name fails at plan, and the caller sets `agent_name` or `memory.name` |
| `aws_bedrockagentcore_gateway` | 1–48 in the module | letters, digits, single `-` | No truncation: a longer name fails at plan, and the caller sets `gateway_name` |
| `aws_s3_directory_bucket` | 3–63 with `--<zone_id>--x-s3` | lowercase, digits, hyphen | No truncation: a longer name fails at plan, and the caller sets `bucket_name`. An access point has at most 50 characters before `--<zone_id>--xa-s3` |
| `aws_s3control_multi_region_access_point` | 3–50 | lowercase, digits, hyphen, none at the start or end | No truncation: a longer name fails at plan, and the caller sets `access_point_name` |
| `aws_route53profiles_profile` | 1–64 | starts with a letter in the module; letters, digits, `_` and `-` | No truncation: a longer name fails at plan. Names of its connections are cut to 58 characters, then `-`, then a 5-character MD5 |
| `aws_kinesis_stream`, `aws_kinesis_stream_consumer` | 1–128 | letters, digits, `.`, `_`, `-` | No truncation: a longer name fails at plan |
| `aws_kinesis_firehose_delivery_stream` | 1–64 | letters, digits, `_`, `.`, `-` | No truncation: a longer name fails at plan, and the caller sets `stream_name` |
| `aws_opensearch_domain` | 3–28 | starts with a letter; lowercase, digits, `-` | No truncation: the name is in the address. The plan fails above 28, and the caller sets `domain_name` |
| `aws_opensearchserverless_collection` and its group and policies | 3–32 | starts with a letter; lowercase, digits, hyphen | No truncation: a longer name fails at plan, and the caller sets `collection_name` |
| `aws_osis_pipeline` | 3–28 | starts with a letter; lowercase, digits, hyphen | No truncation: a longer name fails at plan, and the caller sets `pipeline_name` |
| `analytics/redshift` | 1–63 | starts with a letter; lowercase, digits, single hyphens, none at the end | No truncation: a longer name fails at plan, and the caller sets `warehouse_name` |
| `aws_athena_workgroup` | 1–128 | letters, digits, `.`, `_`, `-` | No truncation: a longer name fails at plan |
| Pipeline of `analytics/pipeline` | 1–45 for the base name | lowercase, digits, `-` | No truncation: a longer name fails at plan, so that the names of triggers and roles fit |
| `aws_glue_catalog_database` | 1–255 | lowercase, digits, `_` | `<application>_<environment>_<name>_<label>`, with each `-` as `_`. The caller can set `databases[*].name` |
| `aws_kms_alias` | 1–256 including `alias/` | `^alias/[a-zA-Z0-9/_-]+$`; must not begin with `alias/aws/` | No truncation; validate the rendered alias at plan time. A rename replaces the alias (`name` is ForceNew), not the key, so consumers reference the key ARN |

```hcl
locals {
  alb_name_hash      = substr(md5(local.rendered_name), 0, 4)
  alb_truncated_name = length(local.rendered_name) > 32 ? "${substr(local.rendered_name, 0, 27)}-${local.alb_name_hash}" : local.rendered_name
}
```

### Mandatory tags

Every resource whose schema has a `tags` argument gets these four:

| Tag | Value |
| --- | --- |
| `Application` | `var.application` |
| `Environment` | `var.environment` |
| `Name` | `local.rendered_name`, or the sub-resource's own name |
| `ManagedBy` | `"Terraform"` |

Organization tags, such as cost centre or owner, come from the stack's provider `default_tags`. They are
not module inputs.

### Additional tags and merge order

Every module takes the `tags` variable from file 13 section 13.1. The mandatory tags are merged last, so
a caller cannot overwrite them:

```hcl
locals {
  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}
```

A sub-resource changes only `Name`:

```hcl
tags = merge(local.tags, { Name = "${local.rendered_name}-public-${each.key}" })
```

- AWS allows 50 tags on most resources, so a caller can add at most 46. The stack's `default_tags` count
  against the same 50.
- If a module tag and a `default_tags` key are the same, the module tag wins.

[Documentation index](../../README.md#documentation)
