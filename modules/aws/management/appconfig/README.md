# AWS AppConfig Module

Creates one AWS AppConfig application with its environments, configuration profiles, custom
deployment strategies and deployments. A profile reads its content either from a hosted version
Terraform manages or from an SSM Parameter Store parameter, so this module depends on
`management/ssm` for SSM-backed configuration. Feature flags and freeform configuration are both
supported.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
management/ssm (parameter_names) ---> profiles[*].ssm_parameter_name
                                           |
hosted content -----------------> profiles[*].hosted
                                           v
+----------------------------------------------------+
| aws_appconfig_application.this  <app>-<env>-<name>  |
|   aws_appconfig_environment.this (monitors)         |
|   aws_appconfig_configuration_profile.this          |  kms_key_identifier = kms_key_arn
|   aws_appconfig_hosted_configuration_version.this   |
|   aws_appconfig_deployment_strategy.this            |
|   aws_appconfig_deployment.this                     |
+----------------------------------------------------+
        |  rollback when a monitor alarm fires (observability/cloudwatch/alarm)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_appconfig_application.this` | Owned | Singleton per module call. |
| `aws_appconfig_environment.this` | Owned | One per key of `environments`. |
| `aws_appconfig_configuration_profile.this` | Owned | One per key of `profiles`. |
| `aws_appconfig_hosted_configuration_version.this` | Owned | One per hosted profile. |
| `aws_appconfig_deployment_strategy.this` | Owned | Custom strategies only. |
| `aws_appconfig_deployment.this` | Owned | One per key of `deployments`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | The inline key check (standard 03 section 3.3). |
| SSM parameters | Referenced | Created by `management/ssm`. |
| Retrieval role | Referenced | Created by the caller. Trusts `appconfig.amazonaws.com`; allows `ssm:GetParameter` on the parameter and `kms:Decrypt` on the key. |
| Alarms and alarm role | Referenced | Created by `observability/cloudwatch/alarm`. |

Out of scope: extensions and extension associations.

### Security & Compliance Guardrails

- **Encryption.** Every configuration profile is encrypted with `kms_key_arn`. The key must be enabled,
  customer managed, symmetric, encrypt and decrypt, and in the caller's account.
- **No secrets in hosted content.** Hosted content is stored in Terraform state. Put secrets in SSM
  SecureString parameters and reference them with `ssm_parameter_name`.
- **Least privilege.** The retrieval role is the caller's. The module attaches nothing.
- **Rollback.** Environments take up to 5 CloudWatch alarms; AppConfig rolls back a deployment when one fires.
- **Plan-time checks.** One source per profile, retrieval role for SSM sources, strategy ranges, environment
  and profile references, and SSM deployments that name a version.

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

See [examples/complete/main.tf](examples/complete/main.tf). It reads an SSM parameter created by
`management/ssm`.

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application name, part of the AppConfig application name. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| name | Name part, so the application is `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| kms_key_arn | KMS key ARN or ID set on every profile. | `string` | **Required** | Yes |
| environments | AppConfig environments with optional monitors (up to 5 alarms). | `map(object({...}))` | `{}` | No |
| profiles | Configuration profiles with one hosted or SSM source. | `map(object({...}))` | `{}` | No |
| strategies | Custom deployment strategies. | `map(object({...}))` | `{}` | No |
| deployments | Deployments of a profile to an environment with a strategy. | `map(object({...}))` | `{}` | No |
| tags | Caller tags, at most 46. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| application_id | AppConfig application ID. | No |
| application_arn | AppConfig application ARN. | No |
| environment_ids | Map of environment name to ID. | No |
| profile_ids | Map of profile name to ID. | No |
| hosted_version_numbers | Map of hosted profile name to version number. | No |
| strategy_ids | Map of custom strategy key to ID. | No |
| deployment_numbers | Map of deployment key to number. | No |
| kms_key_arn | Key ARN read back from the key. | No |

### Known caveats

- Destroying an `aws_appconfig_deployment` does not roll back the configuration in the environment.
- Deployment and profile quotas are not checked at plan time.
