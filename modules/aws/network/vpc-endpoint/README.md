# AWS VPC Endpoint Module

Creates VPC endpoints for AWS services and PrivateLink endpoint services: interface endpoints (ENIs in
the VPC subnets, private DNS on) and gateway endpoints for S3 and DynamoDB (prefix-list routes on the
route tables). Design source: [discovery spec](../../../../docs/superpowers/specs/aws/network-vpc-endpoint.md)
(plan row 6.19).

### Architecture & Managed Resources

- Owned: one `aws_vpc_endpoint` per entry of `endpoints`, keyed by a stable label.
- Referenced, not owned: the VPC, subnets and route tables (from [network/vpc](../vpc/README.md)), and
  the security groups that interface endpoints use. The module creates no security group and no route
  table.
- Interface endpoints take the module's `network.subnet_ids` (one per Availability Zone). Gateway
  endpoints take `network.route_table_ids`.
- Not built here: Gateway Load Balancer endpoints (deferred), Route 53 Resolver endpoints (Wave 1, DNS
  not PrivateLink).

### Security & Compliance Guardrails

- Private DNS is required on every interface endpoint (validated), so clients reach the service by its
  regional name without code changes.
- Endpoint policy is required and must parse as JSON. A statement that allows `Principal "*"` on
  `Resource "*"` fails at plan. Scope every policy to the principals and resources the workload needs.
- Interface endpoints require at least one security group. Gateway endpoints take none.
- Subnets must belong to `network.vpc_id` (data source postcondition), and an interface endpoint takes
  at most one subnet per Availability Zone.
- No KMS key: a VPC endpoint stores no data at rest, so standard 3.3 does not apply.
- Governance tags (Application, Environment, Name, ManagedBy) win over caller tags. Name is
  `<application>-<environment>-<name>-<label>`.

### Operational notes

- A gateway endpoint for S3 or DynamoDB adds prefix-list routes to every route table in
  `network.route_table_ids`. Route tables outside the VPC are not checked at plan time.
- Endpoint service names must match the provider's Region. The region match is not checked at plan time.
- Quotas (endpoints per VPC, ENIs per subnet, endpoint policy size) are listed on the AWS quota page,
  https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-limits-endpoints.html, and are not checked.
- Sources: https://docs.aws.amazon.com/vpc/latest/privatelink/create-interface-endpoint.html and
  https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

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
| network | `vpc_id`, `subnet_ids` (interface), `route_table_ids` (gateway). | `object({...})` | **Required** | Yes |
| endpoints | Map of endpoints keyed by label: `service_name`, `type`, `policy`, `private_dns_enabled`, `security_group_ids`, `tags`. | `map(object({...}))` | `{}` | No |
| tags | Caller tags for every endpoint (46 or fewer). | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| endpoint_ids | Endpoint IDs keyed by label. | No |
| endpoint_arns | Endpoint ARNs keyed by label. | No |
| dns_entries | DNS entries keyed by label (interface endpoints). | No |
| network_interface_ids | Network interface IDs keyed by label (interface endpoints). | No |
