# AWS Resilience Hub Module

Creates AWS Resilience Hub resiliency policies as code. A resiliency policy sets the tier and the
recovery point and time objectives (RPO and RTO) for each disruption type: Availability Zone,
hardware, software and, optionally, Region. Applications are registered with Resilience Hub outside
this module, because the provider does not expose an application resource in version 6.75.0.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
policies map (tier, RPO and RTO per disruption type)
        |  for_each
        v
aws_resiliencehub_resiliency_policy.this["<key>"]   name <application>-<environment>-<key>
        |
        v
Resilience Hub assesses registered applications against each policy (outside this module)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_resiliencehub_resiliency_policy.this` | Owned | One per key of `policies`. |
| Applications and assessments | Referenced | Registered outside Terraform. The provider 6.75.0 has no application resource. |

Out of scope: applications, assessments, recommendation templates and the v2 resources
(`aws_resiliencehubv2_*`).

### Security & Compliance Guardrails

- The service has no encryption-at-rest setting, so the module takes no KMS key.
- Policies carry no secret data.
- RPO and RTO format and tier values are checked at plan time.

### Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | >= 1.17.0 |
| hashicorp/aws | >= 6.75.0 |

### Usage Examples

Examples reference the public Git source with `?ref=<version>`.

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application name, part of the policy name and the Application tag. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| policies | Resiliency policies keyed by name part. See `variables.tf`. | `map(object({...}))` | `{}` | No |
| tags | Caller tags, at most 46. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| policy_arns | Map of policy key to ARN. | No |
| policy_names | Map of policy key to rendered name. | No |
| estimated_cost_tiers | Map of policy key to the estimated cost tier. | No |

### Known caveats

- Account quotas on resiliency policies are not checked at plan time.
- The `data_location_constraint` values are AnyLocation, SameContinent and SameCountry, from the AWS user guide.
