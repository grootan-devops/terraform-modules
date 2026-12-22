# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module `network/vpc-peering` (plan row 6.11). Peering between two VPCs in the same or different accounts and Regions, through the caller-supplied `aws.accepter` alias (`configuration_aliases`), with plan-time CIDR overlap, self-peering, account ID and alias checks, and keyed routes on both sides.
- Cross-account peering: optional `accepter.account_id` (12 digits). When set to another account, the request carries `peer_owner_id` and the `aws.accepter` provider must authenticate to that account (precondition). Unset keeps same-account behaviour.
- DNS resolution moved from blocks on `aws_vpc_peering_connection_accepter` to two always-created `aws_vpc_peering_connection_options` resources, one per side and per account. The cross-Region restriction on `dns_resolution` is removed: AWS supports DNS resolution on cross-Region peerings. In-place change for an existing peering; no recreation.
- `terraform validate` runs through `examples/minimal` and `examples/complete`, which pass `aws.accepter`. The module root alone reports `Provider configuration not present` for the alias, by design; no provider override file is used.
- No `kms_key_arn`: a peering connection has no encryption-at-rest key.
