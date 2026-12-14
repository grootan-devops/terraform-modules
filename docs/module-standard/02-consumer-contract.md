## 2. Consumer contract

Every module:

- **Requires** `application`, `environment` and `name`. Names are rendered from them (file 12).
- **Accepts** `environment` as one of `dev`, `staging` or `prod`. Other values fail validation
  with a message that says which values are allowed.
- **Treats `environment` as a label.** No default depends on it, no precondition checks it, and no
  flag such as `is_prod` derives from it.
  Promotion is not a switch: the caller sets every value for each stack, so a stack for prod
  passes its own settings (for example `alarms.sns_topic_arn`, `kms_key_arn`).
- **Has no top-level `create` switch.** Each optional owned resource has its own switch in its
  object, for example `alarms.create` (default `false`). A resource the service needs to work (for
  example the SQS dead-letter queue, which carries the recovery path) is always created. KMS has no
  switch (file 03 section 3.3).
- **Requires** `kms_key_arn` where the module's resources support encryption at rest (file 03
  section 3.3).
- **Groups** related settings into one typed object per concern: `alarms`, `dlq`, `queue`,
  `ha`. Flat variables are for the primary identity (`name`, `application`, `environment`), the
  required `kms_key_arn`, and, in a module whose only resource is one object (for example
  `security/iam/role`), that resource's own attributes. A module with several owned resources groups
  its settings.
- Region: see [Region and providers](06-provider-terraform-secrets.md#region-and-providers) (file 06).
- Secrets: see [Secrets](06-provider-terraform-secrets.md#secrets) (file 06).

### Defaults

Defaults are the same in every environment. A module documents each default in its README. The
module does not turn anything on or off because of `environment`.
