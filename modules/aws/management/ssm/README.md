# AWS Systems Manager Module (Parameter Store and Documents)

Creates Systems Manager Parameter Store entries and SSM documents for one application and
environment. Plain parameters (String and StringList) hold non-secret configuration. SecureString
parameters hold secrets, encrypted with the caller's customer managed KMS key, and their values are
write-only: they reach AWS but never the plan, state or outputs. SSM documents hold Command,
Automation and Session documents. Associations, maintenance windows and patching are out of scope.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0. Requires Terraform 1.10 or later.

### Architecture & Managed Resources

```text
parameters (String, StringList)  -> aws_ssm_parameter.this      /<application>/<environment>/<key>
secure_parameters + secure_values -> aws_ssm_parameter.secure   SecureString, key_id = kms_key_arn,
                                     value_wo (write-only, ephemeral input, never in state)
documents                        -> aws_ssm_document.this       <application>-<environment>-<key>
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_ssm_parameter.this` | Owned | One per `parameters` key. Plain values in state. |
| `aws_ssm_parameter.secure` | Owned | One per `secure_parameters` key. Write-only value, `value_wo_version` to rotate. |
| `aws_ssm_document.this` | Owned | One per `documents` key. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | The inline key check (standard 03 section 3.3). |
| KMS key and key policy | Referenced | Created by the caller with `security/kms`. Key policy must let the principals that read SecureString decrypt. |

Out of scope: associations, maintenance windows, patch baselines, activations, resource data sync.

### Security & Compliance Guardrails

- **Encryption at rest.** Every SecureString uses `kms_key_arn` (`key_id`). The key checks are the
  same as the other modules (enabled, customer managed, symmetric, encrypt and decrypt, same account).
- **Secrets stay out of state.** Put secrets in `secure_parameters` and pass the value through
  `secure_values`, an ephemeral variable. Do not put secrets in `parameters`: those values are in state.
- **Plan-time checks.** Parameter tier and value length, parameter types, document format and
  document JSON or YAML syntax are checked before apply.
- **Rotation.** Raise `value_wo_version` and supply the new value through `secure_values`.

### Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | >= 1.10.0 |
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
| application | Application name, part of parameter paths and document names. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| kms_key_arn | KMS key ARN or ID that encrypts SecureString parameters. | `string` | **Required** | Yes |
| parameters | Plain String or StringList parameters, keyed by path suffix. | `map(object({...}))` | `{}` | No |
| secure_parameters | SecureString parameters, keyed by path suffix: `description`, `tier`, `value_wo_version`. | `map(object({...}))` | `{}` | No |
| secure_values | Ephemeral values for `secure_parameters`, keyed the same way. | `map(string)` (ephemeral, sensitive) | `{}` | No |
| documents | SSM documents keyed by name part: `document_type`, `document_format`, `content`, `description`, `target_type`. | `map(object({...}))` | `{}` | No |
| tags | Caller tags, at most 46. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| parameter_arns | Map of path suffix to ARN, plain and SecureString together. | No |
| parameter_names | Map of path suffix to the full parameter path. | No |
| document_arns | Map of document key to ARN. | No |
| document_names | Map of document key to rendered name. | No |

### Known caveats

- Parameters are the Standard or Advanced tier. The Advanced tier costs money per parameter.
- Secure parameter tests run in a sandbox, because ephemeral inputs are not available in unit tests.
- The `aws_ssm_parameter` count limit per account and Region is an AWS quota and is not checked at plan time.
