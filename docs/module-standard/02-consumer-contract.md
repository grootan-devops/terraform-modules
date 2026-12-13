## 2. Consumer contract

Every module:

- **Requires** `application`, `environment` and `name`. Names are rendered from them (file 12).
- **Accepts** `environment` as one of `dev`, `staging` or `prod`. Other values fail validation
  with a message that says which values are allowed.
- **Treats `environment` as a label.** No default depends on it and no precondition checks it.
  Promotion is not a switch: the caller sets every value for each stack, so a stack for prod
  passes its own settings (for example `alarms.sns_topic_arn`, `kms.key_id`).
- **Has no top-level `create` switch.** Each optional owned resource has its own switch in its
  object: `alarms.create` (default `false`), `kms.create` (default `true`). A resource the service
  needs to work (for example the SQS dead-letter queue, which carries the recovery path) is always
  created.
- **Groups** related settings into one typed object per concern: `alarms`, `kms`, `dlq`, `queue`,
  `ha`. Flat variables are for the primary identity only (`name`, `application`, `environment`).
- **Never** takes `region`. See [Region and providers](06-provider-terraform-secrets.md#region-and-providers).
- **Never** takes a secret as a plain string. Secrets use `ephemeral` inputs with `_wo` arguments
  and `_wo_version` (see [Secrets](06-provider-terraform-secrets.md#secrets)).

### Defaults

Defaults are the same in every environment. A module documents each default in its README. The
module does not turn anything on or off because of `environment`.
