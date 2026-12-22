# AWS License Manager Module

Creates AWS License Manager license configurations and associates them with resources (for example
AMIs and instances), so License Manager counts licence use against each configuration. One module
instance per account and Region.

### Architecture & Managed Resources

![management/license-manager architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

| Resource | Owned or referenced | Switch | Notes |
| --- | --- | --- | --- |
| `aws_licensemanager_license_configuration` | Owned | one per `configurations` key | Primary resource. The key is the configuration name. |
| `aws_licensemanager_association` | Owned | one per `associations` key | Associates a configuration (by key) with a resource ARN. Has no `tags` argument. |
| Associated resources (AMIs, instances, launch templates) | Referenced (`associations.*.resource_arn`) | | Owned by their modules, for example `compute/ec2`. |
| Grants and grant accepters (`aws_licensemanager_grant`, `aws_licensemanager_grant_accepter`) | Not managed | | Cross-account distribution is out of scope (OQ-1). |
| Organization-wide License Manager settings | Not managed | | The provider has no resource for them at v6.75.0 (OQ-2). |

There is no top-level `create` switch. With all defaults the module plans nothing; each
configuration and association is created only when the caller names it.

Baseline features (standard 03):

| Feature | Decision |
| --- | --- |
| Alarms (03.1) | Not provided. No CloudWatch metric for these resources is described in the provider docs, and none was verified. Usage against the count is visible in the License Manager console. There is no `alarms` input and no `alarm_arns` output. |
| Backup and recovery (03.2) | Exempt. License configurations are configuration, not data, and are not an AWS Backup resource type. Recovery is a re-apply. |
| KMS (03.3) | Not applicable. License configurations and associations have no KMS argument in the provider docs at v6.75.0. The module has no `kms_key_arn` input and no `kms_key_arn` output, and creates nothing that stores data at rest under a caller key. |
| HA (03.5) | Regional service with no AZ setting. No `ha` input. |
| Logging (03.7) | No log group is created. API activity is recorded by CloudTrail in the caller's account. |

Defaults (the same in every environment):

| Input | Default |
| --- | --- |
| `configurations`, `associations` | `{}` |
| `configurations.*.license_count` | `null` (no count) |
| `configurations.*.license_count_hard_limit` | `false` |
| `configurations.*.license_rules` | `[]` |
| `configurations.*.description` | `null` |

Names and tags (standard 12): the base name is `<application>-<environment>-<name>`. The AWS
configuration name is its `configurations` key, validated and never truncated. Each configuration
gets `Application`, `Environment`, `Name = <base>-<key>` and `ManagedBy = "Terraform"`; caller `tags`
and `configurations.*.tags` merge first and cannot override them.

### Security & Compliance Guardrails

- **Encryption at rest (standard 03.3):** not applicable, see above. No key policy statements are
  needed.
- **Secrets (standard 06):** the module takes no secret and stores none in state.
- **IAM (standard 03.4):** the module creates no role and writes no policy. It applies no guardrail.
- **Hard limit:** with `license_count_hard_limit = true`, License Manager blocks a launch that would
  exceed `license_count` (provider description of the hard limit; the exact launch behaviour is a
  sandbox check). The default is `false`, and a hard limit without a count fails at plan.
- **Licence terms:** the module does not know the terms of a licence. The owner records the terms
  and sets the counting type, count and rules to match them.
- **Rules:** `license_rules` use `#ruleName=value`. Each counting type allows only the rule names
  below (the `LicenseRules` parameter of `CreateLicenseConfiguration`). Names are case-sensitive.
  The module checks the form, the name against the counting type and the value, at plan.

  | `license_counting_type` | Allowed rule names |
  | --- | --- |
  | `Core` | `allowedTenancy`, `licenseAffinityToHost`, `minimumCores`, `maximumCores` |
  | `Instance` | `allowedTenancy`, `minimumVcpus`, `maximumVcpus` |
  | `Socket` | `allowedTenancy`, `licenseAffinityToHost`, `minimumSockets`, `maximumSockets` |
  | `vCPU` | `allowedTenancy`, `honorVcpuOptimization`, `minimumVcpus`, `maximumVcpus` |

  | Rule | Allowed value | Source |
  | --- | --- | --- |
  | `allowedTenancy` | A comma-separated list of `EC2-Default`, `EC2-DedicatedHost`, `EC2-DedicatedInstance` | API reference (values); provider docs (comma-delimited list) |
  | `licenseAffinityToHost` | Whole number of days, 1 to 180 | API reference |
  | `honorVcpuOptimization` | `True` or `False` (case-sensitive) | API reference |
  | `minimumVcpus`, `minimumCores`, `minimumSockets` | Whole number, 1 or more | Provider docs (default 1) |
  | `maximumVcpus`, `maximumCores`, `maximumSockets` | Whole number, 1 to 10000 | Provider docs (limit 10000) |
- **Association scope:** an association applies to a resource in the same account (OQ-9). Accepted
  resource ARNs are any ARN; the resource types used by the owner are AMIs
  (`arn:aws:ec2:<region>::image/ami-...`) and instances (`arn:aws:ec2:<region>:<account>:instance/i-...`)
  (OQ-7).

AWS references (the `CreateLicenseConfiguration` API reference was read on 2026-12-21; confirm the
others when the module is validated):
- License Manager user guide: https://docs.aws.amazon.com/license-manager/latest/userguide/license-manager.html
- Security in License Manager: https://docs.aws.amazon.com/license-manager/latest/userguide/security.html
- Quotas: https://docs.aws.amazon.com/general/latest/gr/licensemanager.html
- CreateLicenseConfiguration (rules per counting type): https://docs.aws.amazon.com/license-manager/latest/APIReference/API_CreateLicenseConfiguration.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| hashicorp/aws | `>= 6.75.0` (validated against 6.75.0) |

The module has no provider block and no provider aliases.

## Usage Examples

### Minimal Working Example

Four inputs: one license configuration counted per socket.

```hcl
module "license_manager" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "licenses"

  configurations = {
    windows-server = { license_counting_type = "Socket", license_count = 4 }
  }
}
```

### Complete Production Example

Two configurations (one with a hard limit) and an association of each with a golden AMI. The full
file is `examples/complete/main.tf`.

```hcl
module "license_manager" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "licenses"

  configurations = {
    windows-server = {
      description           = "Windows Server Datacenter, counted per socket"
      license_counting_type = "Socket"
      license_count         = 8
      license_rules         = ["#minimumSockets=1", "#allowedTenancy=EC2-DedicatedHost"]
      tags                  = { Vendor = "microsoft" }
    }
    sql-enterprise = {
      description              = "SQL Server Enterprise, counted per vCPU with a hard limit"
      license_counting_type    = "vCPU"
      license_count            = 64
      license_count_hard_limit = true
      license_rules            = ["#minimumVcpus=4"]
    }
  }

  associations = {
    windows-golden-ami = {
      license_configuration_key = "windows-server"
      resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
    }
    sql-golden-ami = {
      license_configuration_key = "sql-enterprise"
      resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0fedcba9876543210"
    }
  }

  tags = {
    CostCentre = "licensing"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label. Renders the base name and the `Application` tag. Lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Short name of this stack. Lowercase letters, digits, hyphens; the rendered base name is at most 64 characters. | `string` | **Required** | Yes |
| `tags` | Caller tags merged into every configuration. Mandatory tags win. At most 46 keys including the four mandatory tags. | `map(string)` | `{}` | No |
| `configurations` | License configurations keyed by name (`description`, `license_counting_type`, `license_count`, `license_count_hard_limit`, `license_rules` with the names the counting type allows, `tags`). | `map(object({...}))` | `{}` | No |
| `associations` | Associations keyed by association key (`license_configuration_key`, `resource_arn`). | `map(object({...}))` | `{}` | No |

Object fields:

| Field | Type | Default |
| --- | --- | --- |
| `configurations.<name>.description` | `string` | `null` |
| `configurations.<name>.license_counting_type` | `string` | required |
| `configurations.<name>.license_count` | `number` | `null` |
| `configurations.<name>.license_count_hard_limit` | `bool` | `false` |
| `configurations.<name>.license_rules` | `list(string)` | `[]` |
| `configurations.<name>.tags` | `map(string)` | `{}` |
| `associations.<key>.license_configuration_key` | `string` | required |
| `associations.<key>.resource_arn` | `string` | required |

Plan-time validations (standard 08 section 8.9; each has an `expect_failures` test in `tests/unit.tftest.hcl`):

| Spec ID | Input | Rule |
| --- | --- | --- |
| | `application`, `name` | Lowercase letters, digits and hyphens; start and end with a letter or digit. Rendered base name at most 64 characters. |
| | `environment` | `dev`, `staging` or `prod`. |
| | `tags`, `configurations.*.tags` | At most 46 keys including the four mandatory tags. |
| V1 | `configurations` keys | `^[A-Za-z0-9 _.-]{1,128}$`. Not truncated. |
| V2 | `configurations.*.license_counting_type` | `vCPU`, `Instance`, `Core` or `Socket` (case-sensitive). |
| V3 | `configurations.*.license_count` | When set, a whole number of 0 or more. |
| V4 | `configurations.*.license_count_hard_limit` | `true` needs `license_count`. |
| V5 | `configurations.*.license_rules` | Each matches `^#[A-Za-z][A-Za-z0-9]*=[^=\s]+$`. |
| | `configurations.*.license_rules` with `license_counting_type` | Each rule name is allowed for the counting type (table under Security & Compliance Guardrails). |
| | `configurations.*.license_rules` values | Each value is in range for its rule (table under Security & Compliance Guardrails). |
| V6 | `configurations.*.description` | Non-empty when set. |
| V7 | `associations` keys | `^[A-Za-z0-9_-]{1,128}$`. |
| V8 | `associations.*.license_configuration_key` | A key of `configurations`. |
| V9 | `associations.*.resource_arn` | An ARN: `^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$`. |
| V10 | `associations` | No repeated `license_configuration_key` and `resource_arn` pair. |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `name` | Rendered base name `<application>-<environment>-<name>`. | No |
| `license_configuration_arns` | Map of configuration name to license configuration ARN. | No |
| `license_configuration_owner_account_ids` | Map of configuration name to owner account ID. | No |
| `association_resource_arns` | Map of association key to the associated resource ARN. | No |

There is no single `id` or `arn` output: the module manages a map of configurations, not one
primary object (spec OQ-8, recorded deviation from standard 04). The association resource's `id`
is `<resource_arn>,<license_configuration_arn>` (provider source and import format; the provider
docs page says it is the configuration ARN). It is not exported: `association_resource_arns`, keyed
by association key, covers the same data. There is no
`kms_key_arn`, `alarm_arns`, `role_arn`, `endpoint` or `backup_plan_arn` output.

`license_configuration_arns` is the input for sharing a configuration to other accounts with
`security/ram` (optional wire, OQ-3).

## Ownership and Lifecycle

- Renaming a configuration key recreates the configuration and its associations. Treat a change of
  `license_counting_type` as a replacement until the sandbox test confirms the provider behaviour
  (OQ-11); review the plan before apply.
- Deleting an association stops License Manager from tracking that resource against the
  configuration.
- Recreation is accepted (standard 05) and recorded in `CHANGELOG.md` when a release causes it.
  There are no `moved` or `removed` blocks.

## Open Questions and Defaults Taken

| OQ | Default taken |
| --- | --- |
| OQ-1 | No grants or grant accepters. |
| OQ-2 | Single account and Region; no organization-level settings (no provider resource at v6.75.0). |
| OQ-3 | Optional wire to `security/ram` through `license_configuration_arns`; no default share. |
| OQ-4 | Configuration name pattern V1 as written. |
| OQ-5 | Hard limit requires a count (V4). |
| OQ-6 | Rule form (V5), rule name per counting type and rule value checked at plan, from the `CreateLicenseConfiguration` API reference (counts from the provider docs). |
| OQ-7 | Any ARN accepted (V9); AMIs and instances documented. |
| OQ-8 | Keyed maps, no `id` or `arn`. |
| OQ-9 | Associations are same-account only (documented). |
| OQ-10 | No alarms. |
| OQ-11 | Counting type change treated as a replacement until confirmed. |

Spec deviations:
- V9 makes the account field optional (`([0-9]{12})?`). The spec pattern requires 12 digits, which
  rejects AMI ARNs (`arn:aws:ec2:<region>::image/ami-...`), the spec's own positive test case.
- V3 also rejects fractional counts.
- The spec's `vcpu_hard_limit` test rule `#minimumVCPUs=4` is written `#minimumVcpus=4`, the name in
  the provider docs.
- Tag count checks on `tags` and `configurations.*.tags` are added (standard 12).
- Rule names are checked against the counting type, and rule values against their range (standard
  08 section 8.9). The spec checked the form only.

## Quotas and Failure Modes

| Failure | What happens | Operator action |
| --- | --- | --- |
| Launch exceeds a hard limit | The launch is blocked | Raise `license_count` or stop instances that use the licence. |
| Rule name not allowed for the counting type, or value out of range | Rejected at plan | Use a rule and value from the tables above. |
| Association to a resource in another account | Apply fails (not verified) | Associate from the account that owns the resource. |

License Manager quotas (configurations per account and others) are not checked at plan; see the
quotas page above.

## Sources

Provider `hashicorp/aws` v6.75.0: `r/licensemanager_license_configuration` (counting types, rules
section, attributes `arn`, `owner_account_id`), `r/licensemanager_association` (provider source:
`id` is `resource_arn,license_configuration_arn`), and the v6.75.0 provider schema. AWS:
`CreateLicenseConfiguration` API reference (`LicenseRules`). Spec:
`docs/superpowers/specs/aws/management-license-manager.md`.
