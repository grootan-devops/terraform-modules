# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `database/memorydb-multi-region` (plan row 6.20, new module), written from the spec
`docs/superpowers/specs/aws/database-memorydb-multi-region.md`. Release it as the first minor version of
a pre-1.0 module.

### Added

- One `aws_memorydb_multi_region_cluster` (`multi_region_cluster.tf`), engine `valkey`, TLS on, created
  through the `aws.primary` alias.
- `configuration_aliases = [aws.primary, aws.replica]`. The caller maps both Regions.
- Required `kms_key_arn` (primary) and `replica_kms_key_arn` (replica), each checked inline in its own
  Region (`data.tf`), and outputs for the member modules.
- Node type (`db.r7g.xlarge` or larger), engine version (7.3 or later) and shard count validation at plan
  time.
- Plan-time precondition that the two aliases resolve to different Regions.
- Outputs: `id`, `arn`, `multi_region_cluster_name`, `status`, `primary_region`, `replica_region`,
  `kms_key_arn`, `replica_kms_key_arn`.

### Notes

- Member clusters are not created here. `database/memorydb` joins each Region through
  `multi_region.cluster_name`.
- The exact AWS-generated name prefix is not documented, so the full name is opaque.
