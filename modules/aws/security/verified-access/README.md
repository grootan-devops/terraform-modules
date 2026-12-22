# AWS Verified Access Module

Creates an AWS Verified Access instance with identity and device trust providers, access groups with Cedar
policies, endpoints that front a load balancer or network interface, and instance access logs. Design source:
[discovery spec](../../../../docs/superpowers/specs/aws/security-verified-access.md) (plan row 6.18).

### Architecture & Managed Resources

- Owned: `aws_verifiedaccess_instance`, one `aws_verifiedaccess_trust_provider` per `trust_providers` entry and
  its instance attachment, one `aws_verifiedaccess_group` per `groups` entry, one `aws_verifiedaccess_endpoint`
  per `endpoints` entry, and the instance `aws_verifiedaccess_instance_logging_configuration`.
- Referenced, not owned: the load balancer or network interface behind each endpoint, the ACM certificate for
  each endpoint domain, the endpoint security groups, the log group or Firehose stream, and the KMS key.
- Identity: IAM Identity Center (`iam-identity-center`). Device: Jamf, CrowdStrike, JumpCloud.
- Not built: OIDC trust providers (the client secret would be stored in state, and standard 06 forbids that at
  the 1.9 Terraform floor), `cidr` and `rds` endpoints.

### Security & Compliance Guardrails

- Encryption at rest: `kms_key_arn` (required, ARN form) is checked inline (enabled, customer managed, symmetric,
  ENCRYPT_DECRYPT, caller's account and Region) and applied as `sse_specification` to every trust provider,
  group and endpoint. The module creates no key.
- Authorization is default-deny: an endpoint reaches only through a group, and each group needs a Cedar
  `permit` statement. Empty or `forbid`-only policies are not accepted as a group policy.
- At least one identity trust provider is required.
- Access logs are required (CloudWatch log group, Firehose stream, or both).
- `fips_enabled` is an input, off by default.
- Governance tags (Application, Environment, Name, ManagedBy) win over caller tags.

### Operational notes

- Point DNS for each `application_domain` at the matching `endpoint_domains` output (a CNAME to the generated
  endpoint domain). The generated domain is unknown until apply.
- Changing the `kms_key_arn` updates the sse settings of existing resources in place where the provider allows;
  check the plan before applying a key change.
- Quotas (instances, trust providers, groups and endpoints per instance) are listed on the Verified Access
  quotas page, https://docs.aws.amazon.com/verified-access/latest/ug/verified-access-quotas.html, and are not
  checked at plan time.
- Sources: https://docs.aws.amazon.com/verified-access/latest/ug/what-is-verified-access.html and
  https://docs.aws.amazon.com/verified-access/latest/ug/verified-access-policies.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.9.0 |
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
| kms_key_arn | Customer managed KMS key ARN (encrypts trust providers, groups and endpoints). | `string` | **Required** | Yes |
| description | Instance description. | `string` | `null` | No |
| fips_enabled | FIPS endpoints for the instance. | `bool` | `false` | No |
| trust_providers | Map of `type`, `policy_reference_name`, `device_tenant_id`, `device_signing_key_url`, `description`, `tags`. | `map(object({...}))` | **Required** | Yes |
| groups | Map of `policy_document` (Cedar), `description`, `tags`. | `map(object({...}))` | `{}` | No |
| endpoints | Map of endpoint settings (group, type, domains, certificate, port, protocol, target, security groups). | `map(object({...}))` | `{}` | No |
| logging | `cloudwatch_log_group_name`, `firehose_delivery_stream_name`, `include_trust_context`. | `object({...})` | **Required** | Yes |
| tags | Caller tags (46 or fewer). | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| instance_id | Verified Access instance ID. | No |
| trust_provider_ids | Trust provider IDs keyed by label. | No |
| group_ids | Group IDs keyed by label. | No |
| endpoint_ids | Endpoint IDs keyed by label. | No |
| endpoint_domains | Generated endpoint domains keyed by label. | No |
| kms_key_arn | KMS key ARN read back by the inline check. | No |
