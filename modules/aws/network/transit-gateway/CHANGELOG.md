# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module `network/transit-gateway` (plan row 6.10). Keyed route tables, VPC attachments with explicit association and propagation, static routes and blackholes, optional RAM share.
- Default route table association and propagation are disabled. The module never uses the default route table.
- No `kms_key_arn`: Transit Gateway has no encryption-at-rest key option.
