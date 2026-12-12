## 2. Consumer contract

Every module:

- **Requires** `application` and `environment`. The contract already enforces this.
- **Accepts** `environment` as one of `dev`, `staging` or `prod`. Other values fail validation
  with a message that says which values are allowed.
- **Exposes** `create = optional(bool, true)` at the top level. Setting it to `false` creates
  nothing, including alarms, backups and KMS keys owned by the module.
- **Groups** related settings into one typed object: `alarms`, `backup`, `kms`, `logging`,
  `ha`. Flat variables are for the primary identity only (`name`, `application`, `environment`).
- **Never** takes `region`. See [Region and providers](06-provider-terraform-secrets.md#region-and-providers).
- **Never** takes a secret as a plain string. Secrets use `ephemeral` inputs with `_wo` arguments
  and `_wo_version` (see [Secrets](06-provider-terraform-secrets.md#secrets)).

### Environment-driven defaults

`environment` sets defaults. Each default can be overridden by the caller:

| Setting | `dev` / `staging` | `prod` |
| --- | --- | --- |
| Deletion protection | Off | On |
| Multi-AZ or replicas where the service supports them | Single-AZ allowed | Required |
| Retention (backup, message, logs) | 7 days default, caller may change | 7 days default, caller may change; prod preconditions still apply |
| Alarm actions | Off unless `alarms.sns_topic_arn` is set | `alarms.sns_topic_arn` required |
| KMS key rotation | On | On (cannot be turned off) |
| TLS minimum | 1.2 | 1.3 where the service supports it |

Promotion is a change to `environment`, and a plan-time `precondition` fails with a fix-it
message if a prod-only control is missing. For example: "prod requires `alarms.sns_topic_arn`.
Create an SNS topic and pass its ARN."
