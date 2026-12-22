## 2. Consumer contract

Every module:

- **Requires** `application`, `environment` and `name`. Names are rendered from them (file 12).
- **Accepts** `environment` as one of `dev`, `staging` or `prod`. Other values fail validation
  with a message that says which values are allowed.
- **Treats `environment` as a label.** No default depends on it, no precondition checks it, and no
  flag such as `is_prod` derives from it.
  Promotion is not a switch: the caller sets every value for each stack, so a stack for prod
  passes its own settings (for example `alarms.sns_topic_arn`, `kms_key_arn`).
- Region: see [Region and providers](06-provider-terraform.md#region-and-providers) (file 06).
- Secrets: see [Security](08-design-considerations.md#83-security) (file 08).

### Defaults

Defaults are the same in every environment. A module documents each default in its README. The
module does not turn anything on or off because of `environment`.
