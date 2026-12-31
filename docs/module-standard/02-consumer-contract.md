# 2. Consumer contract

Every module:

- **Requires** `application`, `environment` and `name`. Names are rendered from them (file 12).
- **Accepts** `environment` as one of `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Other values fail validation
  with a message that says which values are allowed.
- **Treats `environment` as a label.** No default depends on it, no precondition checks it, and no
  flag such as `is_prod` derives from it.
  Promotion is not a switch: the caller sets every value for each stack, so a stack for prod
  passes its own settings (for example `alarms.sns_topic_arn`, `kms_key_arn`).
- Region: see [Region and providers](06-provider-terraform.md#region-and-providers) (file 06).
- Secrets: see [Security](08-design-considerations.md#83-security) (file 08).

## Defaults

Defaults are the same in every environment. A module documents each default in its README. The
module does not turn anything on or off because of `environment`.

## Values by environment

Environments fall into four levels. **Architecture and security are the same in all of them. Only size, copies, retention and
protection against deletion differ.**

| Level | Environments | Idea |
| --- | --- | --- |
| `dev` | `sandbox`, `dev`, `test` | As cheap as possible: smallest size, Spot, scale to zero, short retention, easy to destroy |
| `uat` | `qa`, `uat`, `staging` | The same parts as prod, one copy of each, smallest size |
| `preprod` | `preprod` | The configuration of prod |
| `prod` | `prod` | One copy of each, smallest size, long backups, protection against deletion, alarms |

**High availability is off in every environment, also in prod:** one copy, no standby, the smallest size. A project turns it on only when
somebody asks for it, see [change a project](../change-a-project.md#fixed-prices).

- The README of a module lists good values for each level (file 11). They are a start, and the project sets them in its own files.
- Never list encryption, IAM, TLS, network exposure, WAF rules or logs on and off there: they are the same everywhere.
