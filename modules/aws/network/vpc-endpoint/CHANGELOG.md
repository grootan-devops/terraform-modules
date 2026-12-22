# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `network/vpc-endpoint` (plan row 6.19, new module), written from the spec
`docs/superpowers/specs/aws/network-vpc-endpoint.md`. Release it as the first minor version of a pre-1.0
module.

### Added

- `aws_vpc_endpoint` per entry of `endpoints` (`vpc_endpoint.tf`): `Interface` (private DNS required,
  security groups required, one subnet per Availability Zone) and `Gateway` (S3 and DynamoDB only,
  keyed to `network.route_table_ids`).
- Required endpoint policy per endpoint, validated as JSON, with a plan-time refusal of
  `Principal "*"` on `Resource "*"`.
- Outputs: `endpoint_ids`, `endpoint_arns`, `dns_entries`, `network_interface_ids`.

### Not included

- `GatewayLoadBalancer` endpoints (deferred to a follow-up release with the `network/gwlb` contract).
- Route 53 Resolver endpoints (Wave 1, `network/route53/resolver`).
