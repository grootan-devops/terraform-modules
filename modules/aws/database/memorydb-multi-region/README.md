# AWS MemoryDB Multi-Region Cluster Module

Creates one MemoryDB multi-Region cluster (`aws_memorydb_multi_region_cluster`), the global object that
links Valkey clusters in two Regions. The module owns only that object. Each Region's regional cluster
is created by [database/memorydb](../memorydb/README.md), which joins the global object through its
`multi_region.cluster_name` input.

Design source: [discovery spec](../../../../docs/superpowers/specs/aws/database-memorydb-multi-region.md)
(plan row 6.20). Decision D3 and proposal O2 of the MemoryDB spec set the boundary.

### Architecture & Managed Resources

- Owned: `aws_memorydb_multi_region_cluster.this`, created through the `aws.primary` provider alias.
- Referenced, not owned: the regional member clusters (`database/memorydb`, one per Region), their KMS
  keys, networks and alarms.
- Two provider aliases are required (`configuration_aliases = [aws.primary, aws.replica]`). The caller
  maps both. A third Region needs a new alias and a new module version.
- Node type and engine version follow the Multi-Region prerequisites: `db.r7g.xlarge` or larger, no data
  tiering, Valkey 7.3 or later. Member clusters must use the same node type and engine version.

### Security & Compliance Guardrails

- Encryption at rest: each member cluster encrypts with its own Region's customer managed KMS key. The
  module takes both keys (`kms_key_arn` for the primary Region, `replica_kms_key_arn` for the replica
  Region), checks each inline in its own Region (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, enabled, customer
  managed, caller's account, partition and Region), and outputs them for the member modules. No key is
  created here. The provider's global object takes no key argument.
- TLS is always on (`tls_enabled = true`, not an input).
- Governance tags (Application, Environment, Name, ManagedBy) win over caller tags.
- The primary and replica Regions must differ (plan-time precondition).

### Operational notes

- Deletion order: delete every member cluster first, then this module. The CMK in each Region must stay
  valid until its regional cluster finishes deleting (AWS Multi-Region page). The module cannot order that
  across modules.
- The AWS-generated prefix of `multi_region_cluster_name` is not documented. The module outputs the full
  name, treats it as opaque, and does not parse it.
- Changing `node_type`, `multi_region_cluster_name_suffix` or `tls_enabled` replaces the global object,
  and therefore needs every member cluster to be removed first.
- Multi-Region has no automatic failover and no TTL support (AWS). Monitor
  `MultiRegionClusterReplicationLag` (the member module does not alarm on it).
- Quotas (Multi-Region clusters per account, shards per cluster, Regions per cluster) are not checked
  at plan time. See the MemoryDB quota page:
  https://docs.aws.amazon.com/memorydb/latest/devguide/quota-limits.html
- Source pages: https://docs.aws.amazon.com/memorydb/latest/devguide/multi-region.html and
  https://docs.aws.amazon.com/memorydb/latest/devguide/multi-region.prereq.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 (configuration aliases: `primary`, `replica`) |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| application | Application label (first part of the rendered name). | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| name | Workload name (second part of the rendered name). | `string` | **Required** | Yes |
| multi_region_cluster_name_suffix | Suffix AWS prefixes to the name. Null uses the rendered name. | `string` | `null` | No |
| cluster | `node_type` (db.r7g.xlarge or larger), `engine_version` (7.3+), `num_shards`, `description`, `multi_region_parameter_group_name`, `update_strategy`. | `object({...})` | **Required** | Yes |
| kms_key_arn | Customer managed KMS key ARN in the primary Region. | `string` | **Required** | Yes |
| replica_kms_key_arn | Customer managed KMS key ARN in the replica Region. | `string` | **Required** | Yes |
| tags | Caller tags (46 or fewer). | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| id | Provider ID of the multi-Region cluster. | No |
| arn | ARN of the multi-Region cluster (no Region in the ARN). | No |
| multi_region_cluster_name | Full name, AWS prefix included. Pass to `database/memorydb` `multi_region.cluster_name`. | No |
| status | Status as AWS reports it. | No |
| primary_region | Region of the primary alias. | No |
| replica_region | Region of the replica alias. | No |
| kms_key_arn | Primary-Region key ARN (read back by the inline check). | No |
| replica_kms_key_arn | Replica-Region key ARN (read back by the inline check). | No |
