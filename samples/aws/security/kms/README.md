# KMS key module (sample)

A customer managed KMS key with rotation on, a least-privilege key policy, and an alias
named `alias/<application>-<environment>-<name>`. Callers pass extra data-plane access as
`grants`, each of which becomes one key-policy statement.

Used by [`integration/sqs`](../../integration/sqs). Administrators get key-management
actions only. They never get Encrypt or Decrypt.

## Inputs

| Name | Type | Default | Notes |
| --- | --- | --- | --- |
| `application` | string | required | Alias and `Application` tag |
| `environment` | string | required | `dev`, `staging` or `prod` |
| `name` | string | required | Alias suffix |
| `description` | string | `"Customer managed key"` | Shown in the console |
| `deletion_window_in_days` | number | `30` | 7 to 30 |
| `administrator_arns` | list(string) | `[]` | Empty means the account root |
| `grants` | list(object) | `[]` | `sid`, `aws_principals`, `service_principals`, `actions`, `condition` |
| `tags` | map(string) | `{}` | Governance tags are applied last |

## Outputs

`key_arn`, `key_id`, `alias_arn`.

## References

- [Key management](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-key-management.html)
- [Least-privilege key policy for SQS](https://aws.amazon.com/blogs/security/how-to-set-up-least-privilege-access-to-your-encrypted-amazon-sqs-queue/)
- Provider: `website/docs/r/kms_key.html.markdown`, `website/docs/r/kms_alias.html.markdown`
