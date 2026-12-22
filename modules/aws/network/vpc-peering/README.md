# AWS VPC Peering Module

Creates a peering connection between two VPCs, in the same or in different AWS accounts and in the same or in different Regions. The requester side is created with the stack's default provider; the accepter side is accepted through a caller-supplied `aws.accepter` provider. The module sets private DNS resolution per side and adds keyed routes on either side. Same-account peering is the default (`accepter.account_id` unset).

### Architecture & Managed Resources

| Resource | Key | Notes |
| --- | --- | --- |
| `aws_vpc_peering_connection` | singleton | Requester side, default provider. `peer_owner_id` set only when `accepter.account_id` names another account; `peer_region` set only for a cross-Region peering. `auto_accept = false`. |
| `aws_vpc_peering_connection_accepter` | singleton | Accepter side, through `aws.accepter`. `auto_accept = true`. |
| `aws_vpc_peering_connection_options` (requester) | singleton | Requester DNS option, default provider. Created after acceptance. |
| `aws_vpc_peering_connection_options` (accepter) | singleton | Accepter DNS option, through `aws.accepter`. Created after acceptance. |
| `aws_route` (requester) | `routes` key with `side = "requester"` | In the requester route table. |
| `aws_route` (accepter) | `routes` key with `side = "accepter"` | In the accepter route table, through `aws.accepter`. |

Referenced, not owned: both VPCs, both route tables, both accounts' credentials. A VPC's own route tables, its DNS attributes and its security groups belong to the VPC's stack.

Provider alias: the module declares `configuration_aliases = [aws.accepter]` and has no `provider` block (standard 06). The caller always passes an `aws.accepter` provider, even for a same-account, same-Region peering:

- Same account: the same credentials as the default provider, with `region = accepter.region`.
- Cross account: credentials for the accepter account (for example `assume_role` into a role there), with `region = accepter.region`, and `accepter.account_id` set to that account.

Two preconditions compare the alias with the inputs: its Region must equal `accepter.region`, and its account must equal `accepter.account_id` (or the requester's account when unset). A mismatch fails at plan, before the request is sent.

DNS options are managed by two `aws_vpc_peering_connection_options` resources, one per side and per account, because AWS lets each account modify only its own side's options once the peering is active. The accepter resource carries no option blocks, so the two never conflict.

### Security & Compliance Guardrails

- **Plan-time checks.** VPC IDs are `vpc-` plus 8 or 17 hex characters; `accepter.account_id` is 12 digits or unset; `requester.vpc_id` and `accepter.vpc_id` differ (no self-peering); CIDRs are canonical IPv4 and do not overlap; each route destination lies inside the peer's CIDR; the `aws.accepter` alias targets the right Region and account.
- **No peer phishing path.** The accepter resource accepts only the connection this module requested in the same plan, and only after the alias account check passes. The module never accepts a request by ID from outside.
- **DNS resolution is off by default** on both sides. Each side is enabled by its own account. AWS supports it for same-Region and cross-Region peerings; both VPCs need DNS hostnames and DNS resolution enabled.
- **No KMS.** A VPC peering connection has no encryption-at-rest key. Traffic between peered VPCs stays on the AWS network and is encrypted across Regions.
- **No IAM roles.** The module creates no roles or policies. The accepter-account principal behind `aws.accepter` needs `ec2:AcceptVpcPeeringConnection`, `ec2:DescribeVpcPeeringConnections`, `ec2:ModifyVpcPeeringConnectionOptions`, `ec2:CreateTags`, and `ec2:CreateRoute`/`ec2:DeleteRoute` on the accepter route tables. The requester principal needs `ec2:CreateVpcPeeringConnection`, `ec2:DeleteVpcPeeringConnection`, `ec2:ModifyVpcPeeringConnectionOptions`, `ec2:CreateTags` and the route actions on its tables.
- Route tables and VPCs are referenced by ID and validated for format; the module does not change VPC security groups or NACLs. Security groups that reference the peer account's groups are a VPC stack concern.

Official sources: [VPC peering basics](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-basics.html), [accept a peering connection](https://docs.aws.amazon.com/vpc/latest/peering/accept-vpc-peering-connection.html), [DNS resolution for a peering connection](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-dns.html), [peering routing](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-routing.html), [peering limitations](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-limitations.html); provider docs for `aws_vpc_peering_connection_accepter` and `aws_vpc_peering_connection_options` (cross-account usage).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0, with `configuration_aliases = [aws.accepter]` |

### Validating the module

`terraform validate` in the module root alone reports `Provider configuration not present` for `aws.accepter`: a module with `configuration_aliases` gets the aliased provider only from its caller, and the module may not declare a `provider` block (standard 06). Validate through the example wrappers, which pass both providers: `examples/minimal` and `examples/complete` validate cleanly with Terraform 1.17.3 and `hashicorp/aws` 6.75.0. No scratch provider override file is needed or supported. The unit tests declare one `mock_provider` per alias.

## Usage Examples

The examples reference the module at `?ref=<version>`; replace it with the release tag the stack pins.

### Minimal Working Example

See [`examples/minimal`](examples/minimal/main.tf): a same-account, cross-Region peering between two VPCs, no routes.

### Complete Production Example

See [`examples/complete`](examples/complete/main.tf): a cross-account peering (the `aws.accepter` alias assumes a role in the accepter account), routes on both sides, DNS resolution on both sides and a tag.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. Rendered name `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name within the application and environment. | `string` | **Required** | Yes |
| `tags` | Caller tags. Governance tags win on collision. | `map(string)` | `{}` | No |
| `requester` | `vpc_id`, `cidr_block` of the requester VPC (default provider's account and Region). | `object({ vpc_id, cidr_block })` | **Required** | Yes |
| `accepter` | `vpc_id`, `cidr_block`, `region` of the accepter VPC, and optional `account_id` (12 digits; unset means the requester's account). | `object({ vpc_id, cidr_block, region, account_id = optional(string) })` | **Required** | Yes |
| `dns_resolution` | `requester` and `accepter` booleans; each side set by its own account. | `object({ requester = bool, accepter = bool })` | `{ requester = false, accepter = false }` | No |
| `routes` | Keyed routes: `side` (`requester` or `accepter`), `route_table_id`, `destination_cidr_block`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Peering connection ID (`peering_connection_id`). | No |
| `name` | Rendered name. | No |
| `accept_status` | Acceptance status from the accepter side. | No |

No `arn` output: `aws_vpc_peering_connection` has no ARN attribute. No `kms_key_arn`: the module takes no key.

## Known caveats and recreation risks

- **Changing either VPC ID, the accepter Region or `accepter.account_id` replaces the connection.** Routes and options using it are recreated with it.
- **Routes and DNS options wait for acceptance.** They depend on the accepter resource, so they are created after the peering is active.
- **Deletion runs from the requester side.** Destroying the module deletes the connection through `aws_vpc_peering_connection`. Removing only the accepter resource from state would not delete the connection (provider behaviour).
- **Turning DNS resolution off is applied, not destroyed.** The options resources are always present and set the value explicitly; destroying an options resource does not reset the option in AWS.
- **`auto_accept` is not readable from AWS**, so an imported accepter shows a diff on it.
- **Overlapping CIDRs are refused.** Plan a non-overlapping address plan across all peered VPCs; AWS would reject an overlap at apply in any case.
- **Quotas.** Active peering connections per VPC and pending requests per account, and routes per route table, are AWS quotas. See the [VPC peering quotas](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-limits.html) page. Not checked at plan.

## Cost

Peering connections are free. Data transfer across Availability Zones and across Regions is billed per GB. See the [VPC pricing](https://aws.amazon.com/vpc/pricing/) page.
