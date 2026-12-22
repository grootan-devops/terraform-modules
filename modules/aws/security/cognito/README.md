# AWS Cognito Module

Creates an Amazon Cognito user pool with email sign-in, app clients, user groups, an optional
hosted UI domain, optional identity pools, and user pool logs in a KMS-encrypted CloudWatch log
group. The module creates no KMS key, and it creates no IAM role: role ARNs are inputs.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (unit tests use `mock_provider`).

Specification: [`docs/superpowers/specs/aws/security-cognito.md`](../../../../docs/superpowers/specs/aws/security-cognito.md).

## Managed resources

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_cognito_user_pool.this` | Owned | Name `<application>-<environment>-<name>`. Always created. |
| `aws_cognito_user_pool_client.this` | Owned, `for_each` on `clients` | Name `<rendered name>-<key>`. |
| `aws_cognito_user_group.this` | Owned, `for_each` on `groups` | Group name is the map key. |
| `aws_cognito_user_pool_domain.this` | Owned, set when `domain` is set | Prefix or custom domain. |
| `aws_cognito_identity_pool.this` | Owned, `for_each` on `identity_pools` | Name `<rendered name>-<key>`. |
| `aws_cognito_identity_pool_roles_attachment.this` | Owned, one per identity pool with a role | |
| `aws_cloudwatch_log_group.this` | Owned, on by default | `/aws/cognito/<rendered name>`, encrypted with `kms_key_arn`. |
| `aws_cognito_log_delivery_configuration.this` | Owned, with the log group | User notification and auth event logs. |
| IAM roles for identity pools and groups | Referenced | Created by the caller. |
| KMS key | Referenced | Created by the caller with `security/kms`. |

## Defaults

| Setting | Default | Note |
| --- | --- | --- |
| `user_pool.tier` | `ESSENTIALS` | Advanced security needs `PLUS`. |
| `user_pool.mfa_configuration` | `ON` | Software token MFA. |
| `user_pool.deletion_protection` | `ACTIVE` | |
| `user_pool.allow_admin_create_user_only` | `true` | Self sign-up is off. |
| `user_pool.allowed_first_auth_factors` | `PASSWORD`, `EMAIL_OTP` | |
| `user_pool.password_policy.minimum_length` | `12` | |
| `clients[*].generate_secret` | `false` | Public client by default. |
| `clients[*].explicit_auth_flows` | refresh token and SRP | |
| Token validity | 60 minutes (access and ID), 30 days (refresh) | |
| `cloudwatch_logs.enabled` | `true` | 30 days retention, `ERROR` level. |

## Inputs

| Name | Type | Default | Rule |
| --- | --- | --- | --- |
| `application`, `environment`, `name` | string | required | `environment` is dev, staging or prod. `name` is letters, digits, `-` and `_`. The rendered name is at most 128 characters. |
| `kms_key_arn` | string | required, not nullable | Standard KMS block (standard 03 section 3.3). KMS key ARN or key ID only. |
| `tags` | map(string) | `{}` | At most 46. Governance tags win. |
| `user_pool` | object | `{}` | Tier, MFA, advanced security, deletion protection, password policy, invitation and verification messages. |
| `email` | object | `{}` | `COGNITO_DEFAULT` or `DEVELOPER`. `DEVELOPER` needs `ses_arn`. |
| `lambda_triggers` | object | `{}` | Function ARNs. `custom_email_sender` is encrypted with `kms_key_arn`. |
| `clients` | map(object) | `{}` | Keys are lowercase, 41 characters at most. |
| `groups` | map(object) | `{}` | Optional `role_arn` (referenced). |
| `domain` | object | `null` | Prefix, or custom domain with a us-east-1 ACM certificate. |
| `identity_pools` | map(object) | `{}` | `client_keys` must exist in `clients`. Unauthenticated role needs `allow_unauthenticated`. |
| `custom_schema_attributes` | list(object) | `[]` | Added as `custom:<name>`. Cannot be removed later. |
| `cloudwatch_logs` | object | `{}` | `enabled`, `log_level`, `retention_in_days`. |

## Outputs

`user_pool_id`, `user_pool_arn`, `user_pool_endpoint`, `domain`, `client_ids` (map), `group_names`,
`identity_pool_ids` (map), `identity_pool_arns` (map), `log_group_name`, `kms_key_arn`. No output is
sensitive. Client secrets are never output.

## Security

- **Encryption at rest.** Cognito encrypts the user pool data itself, so that data is not a KMS
  input. The module encrypts what it creates with `kms_key_arn`: the log group and the custom email
  sender payloads. The key is checked inline in `data.tf`.
- **Secrets in state.** With `generate_secret = true`, the client secret is stored in Terraform
  state (provider behaviour). Keep `generate_secret = false` unless a server-side client needs it,
  and read the secret from the API, not from outputs.
- **Advanced security** (`user_pool.advanced_security_mode`) needs tier `PLUS`. The check is
  plan-time.
- **Public exposure.** Hosted UI and callback URLs are inputs. Nothing is public by default; the
  identity pool denies unauthenticated identities unless `allow_unauthenticated` is set.
- **Deletion protection** is on by default. Turning it off is a deliberate input change.

## Caller key policy

The module changes no key policy. For `kms_key_arn` the caller grants the Cognito and CloudWatch
Logs services what they need. Put these statements in the key policy created with `security/kms`:

- **KP1** `logs.<region>.amazonaws.com`: `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`,
  `kms:GenerateDataKey*`, `kms:Describe*`, conditioned on
  `kms:EncryptionContext:aws:logs:arn` equal to the log group ARN
  (`arn:<partition>:logs:<region>:<account>:log-group:/aws/cognito/<rendered name>`).
- **KP2** The Cognito custom email sender uses the key through the pool's Lambda configuration.
  Grant `kms:Decrypt` and `kms:GenerateDataKey` to the sender's Lambda execution role, and the
  Lambda role's key-user actions are the caller's choice.

Module roles need no key-policy statement because the key policy root delegates to IAM. A key
without the root statement needs the role ARNs added after they exist (retry on the first apply,
standard 05).

## Deferred and gaps

- **Risk configuration** (compromised credentials and account takeover, `aws_cognito_risk_configuration`)
  is not in this version. Add it with `user_pool.advanced_security_mode`.
- **SES identity policy** (`aws_ses_identity_policy`) is not created. The caller grants
  `cognito-idp.amazonaws.com` the `ses:SendEmail` and `ses:SendRawEmail` actions on the identity.
- **Alarms.** Cognito publishes no per-pool alarm metric the module can set safely in this version.
  The module states this exemption; alarms on `SignInThrottles` and `UserAuthentication` metrics
  are a follow-up.
- **Identity pool roles** are referenced, not created. The role trust and policies are the caller's.
- **Quotas.** User pool, client and group quotas are listed by AWS (Cognito quotas page). They are not
  checked at plan time.
- **Backup.** Cognito has no AWS Backup integration. User data is restored by export and import
  through the Cognito API. Retention is not a module input.

## Examples

- `examples/minimal`: one pool with defaults.
- `examples/complete`: advanced security on `PLUS`, DEVELOPER email, custom sender, a client with
  OAuth, a group with a role, a custom domain, an identity pool and a custom attribute.

## Tests

`tests/unit.tftest.hcl` uses `mock_provider` with `mock_data` for the caller identity and the key.
It checks defaults, the name and tag rules, clients, groups, domain, identity pool roles and the
custom email sender key. Each validation has a negative `expect_failures` run.

## Sources

- Cognito developer guide: user pools, app clients, identity pools, log delivery, custom email sender,
  advanced security (Plus tier), quotas.
- `hashicorp/aws` v6.75.0 resources: `aws_cognito_user_pool`, `aws_cognito_user_pool_client`,
  `aws_cognito_identity_pool`, `aws_cognito_log_delivery_configuration`.
- Module standard files 02, 03 (3.1, 3.3), 05, 06, 08, 12.
