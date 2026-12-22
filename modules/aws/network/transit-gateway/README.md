# AWS Transit Gateway Module

Creates a regional AWS Transit Gateway with keyed route tables, VPC attachments, explicit route table associations and propagations, static routes (or blackholes), and an optional AWS RAM share. The module never uses the default route table: every attachment is associated and propagated explicitly.

### Architecture & Managed Resources

Owned resources:

| Resource | Key | Notes |
| --- | --- | --- |
| `aws_ec2_transit_gateway` | singleton | Default association and propagation set to `disable` (fixed). |
| `aws_ec2_transit_gateway_route_table` | `route_tables` key | Named `<rendered name>-<key>`. |
| `aws_ec2_transit_gateway_vpc_attachment` | `vpc_attachments` key | VPC and subnet IDs are referenced, not created. |
| `aws_ec2_transit_gateway_route_table_association` | `vpc_attachments` key | Only when `route_table` is set. |
| `aws_ec2_transit_gateway_route_table_propagation` | `<attachment>:<route table>` | From `propagate_to`. |
| `aws_ec2_transit_gateway_route` | `routes` key | One target: VPC attachment or blackhole. |
| `aws_ram_resource_share`, `aws_ram_resource_association`, `aws_ram_principal_association` | singleton / principal | Only when `ram.create = true`. |

Referenced, not owned: VPCs, subnets, and the principals of the RAM share.

Ownership boundary: the module owns the hub, its route tables, and the attachment and route wiring. A VPC's own route tables, which must send traffic for remote CIDRs to the transit gateway, belong to the VPC's stack (for example `network/vpc` `routes`).

### Security & Compliance Guardrails

- **No default route table.** `default_route_table_association` and `default_route_table_propagation` are `disable`, and each VPC attachment sets both to `false`. Routing is explicit.
- **RAM share off by default.** Principals must be 12-digit account IDs or AWS Organizations ARNs, and `ram.principals` requires `ram.create = true`. `allow_external_principals` defaults to `false`.
- **Plan-time checks.** Route destinations are canonical IPv4 CIDRs. Each route targets exactly one of a VPC attachment or a blackhole. Route table, attachment and association keys are checked with preconditions before apply.
- **No KMS.** Transit Gateway has no encryption-at-rest key option, so the module takes no `kms_key_arn`. Traffic between attachments is encrypted by the AWS network; Transit Gateway does not offer a customer key.
- **No IAM roles.** The module creates no roles or policies.

Official sources: [Transit Gateway](https://docs.aws.amazon.com/vpc/latest/tgw/what-is-transit-gateway.html), [route tables](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-route-tables.html), [RAM sharing](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-share.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

The examples reference the module at `?ref=<version>`; replace it with the release tag the stack pins.

### Minimal Working Example

See [`examples/minimal`](examples/minimal/main.tf): one hub, one route table, one VPC attachment.

### Complete Production Example

See [`examples/complete`](examples/complete/main.tf): production and shared route tables with propagation in both directions, a blackhole route, and a RAM share to an organization.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. Rendered name `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name within the application and environment. | `string` | **Required** | Yes |
| `tags` | Caller tags. Governance tags win on collision. | `map(string)` | `{}` | No |
| `description` | Transit gateway description. | `string` | `null` | No |
| `amazon_side_asn` | Amazon-side private ASN (64512 to 65534 or 4200000000 to 4294967294). | `number` | `64512` | No |
| `auto_accept_shared_attachments` | `enable` or `disable`. | `string` | `"disable"` | No |
| `dns_support` | `enable` or `disable` DNS resolution across attachments. | `string` | `"enable"` | No |
| `vpn_ecmp_support` | `enable` or `disable` ECMP for VPN attachments. | `string` | `"enable"` | No |
| `route_tables` | Route tables keyed by name. `tags` optional. | `map(object({ tags = optional(map(string), {}) }))` | `{}` | No |
| `vpc_attachments` | VPC attachments keyed by name: `vpc_id`, `subnet_ids`, `appliance_mode_support`, `dns_support`, `ipv6_support`, `route_table` (key), `propagate_to` (keys), `tags`. | `map(object({...}))` | `{}` | No |
| `routes` | Routes keyed by name: `route_table` (key), `destination_cidr_block`, `vpc_attachment` (key) or `blackhole = true`. | `map(object({...}))` | `{}` | No |
| `ram` | `create`, `allow_external_principals`, `principals`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Transit gateway ID. | No |
| `arn` | Transit gateway ARN. | No |
| `name` | Rendered name. | No |
| `route_table_ids` | Route table IDs keyed by `route_tables` key. | No |
| `vpc_attachment_ids` | VPC attachment IDs keyed by `vpc_attachments` key. | No |
| `ram_resource_share_arn` | RAM share ARN, or `null` when `ram.create` is `false`. | No |

No `kms_key_arn` output: the module takes no key.

## Known caveats and recreation risks

- **Keys are identity.** Renaming a key in `route_tables`, `vpc_attachments` or `routes` recreates that resource. Attachment recreation drops traffic for that VPC.
- **Attachments and tables are referenced by key.** A route that names a missing key fails at plan with a precondition message.
- **No alarms in v1.** Transit Gateway publishes metrics such as `BytesDropCountBlackhole`; alarms are a deferred addition, not a gap in routing.
- **No backup.** AWS Backup does not protect Transit Gateway configuration. The configuration lives in code and state; restore means re-applying the module.
- **Route propagation is off unless listed** in `propagate_to`.
- **IAM eventual consistency** does not apply: the module creates no roles.

## Cost

Transit Gateway bills per attachment-hour and per GB processed. See the [pricing page](https://aws.amazon.com/transit-gateway/pricing/).

## Quotas and limits

Attachments per gateway, routes per table and RAM principals per share are AWS quotas; see the [Transit Gateway quotas](https://docs.aws.amazon.com/vpc/latest/tgw/quotas.html) page. The module does not check them at plan time.
