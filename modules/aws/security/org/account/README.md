# AWS Organizations Account Module

Creates one member account in AWS Organizations, under a root or OU the caller names, and refuses an
email address that another account already uses. It is the only path to a member account in this
repository: no account is created by any other module or by hand in a stack.

Built against Terraform 1.17.3 and `hashicorp/aws` v6.75.0. Not validated in this change (see the
CHANGELOG).

### Architecture & Managed Resources

```text
management account (this stack's caller)
  data.aws_organizations_organization.this   read master account id and root email
  data.aws_caller_identity.current           read the caller's account
        |
        v
  aws_organizations_account.this             name <application>-<environment>-<name>
        |  parent_id (explicit input)
        v
  member account (root user at `email`, role `role_name` trusting the management account)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_organizations_account.this` | Owned | The only resource. Created through Organizations; AWS sends the root invitation email. |
| `data.aws_organizations_organization.this` | Read | Management account id and root email, for the refusal checks. |
| `data.aws_caller_identity.current` | Read | Compared with the management account id. |
| OUs and parent roots | Referenced | Created by `security/org/ou`, or already present. The module only reads `parent_id`. |
| Billing and payment settings | Not managed | `iam_user_access_to_billing` and payment methods are set outside this module. |
| Member account contents (IAM, VPCs, budgets) | Not managed | Other modules, applied to the new account. |

### Security & Compliance Guardrails

- **Organizations only.** The resource is `aws_organizations_account`. The module does not create
  accounts through Control Tower, Account Factory or a manual flow.
- **Management account only.** A precondition fails the plan unless the caller is in the management
  account (`master_account_id`).
- **No root email reuse.** A precondition fails the plan when `email` equals the management account's
  root email, or any address in `reserved_emails`. The comparison is case-insensitive. The module
  cannot read the root email of every existing account, so `reserved_emails` must list the root emails
  of accounts that live outside this stack. Those are the only ones it cannot see.
- **No billing settings.** `iam_user_access_to_billing` and payment methods are not inputs and are not
  set.
- **Explicit parent.** `parent_id` has no default. A change to it moves the account. That is the only
  move path, and it runs only when the caller changes the input.
- **Closing is opt-in.** `close_on_deletion` defaults to false. With it false, destroy only removes the
  account from the organization; it does not close it.
- **Tags.** Four governance tags are applied (`Application`, `Environment`, `Name`, `ManagedBy`). Caller
  tags cannot overwrite them or use the `aws:` prefix.
- **No secrets.** The module has no secret inputs and writes no secret to state.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

### Usage Examples

Both examples reference the public Git source with `?ref=<version>`. Replace `<version>` with the
release tag your stack pins (for example `aws/security/org/account/v1.0.0`).

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of the account name and the Application tag. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| `name` | Account name part. Rendered name is at most 50 characters. | `string` | **Required** | Yes |
| `email` | Root user email of the new account. Refused if it is the management root email or in `reserved_emails`. | `string` | **Required** | Yes |
| `parent_id` | Root ID (`r-xxxx`) or OU ID (`ou-xxxx-xxxxxxxx`). Changing it moves the account. | `string` | **Required** | Yes |
| `role_name` | IAM role AWS creates in the account for the management account to assume. | `string` | `"OrganizationAccountAccessRole"` | No |
| `close_on_deletion` | Close the account on destroy (90-day suspension first). | `bool` | `false` | No |
| `reserved_emails` | Root emails of accounts outside this stack. Compared case-insensitively. | `list(string)` | `[]` | No |
| `tags` | Caller tags, at most 46, no `aws:` keys. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `account_id` | ID of the member account. | No |
| `arn` | ARN of the member account. | No |
| `parent_id` | Root or OU ID the account sits under. | No |

### Ownership and lifecycle boundaries

- The module owns one account. It does not own the OU tree (`security/org/ou`) or any billing setting.
- Account creation is asynchronous in Organizations. A retry after a transient failure is expected.
- Changing `email` changes the account's root user. Check the plan before applying (see the CHANGELOG).
- Destroying the resource without `close_on_deletion` only removes the account from the organization.
- Organizations limits (accounts per organization, quotas on account creation) are not checked at plan
  time.

### Known caveats

- Plan-time root email checks cover only the management account and `reserved_emails`. A root email
  used by an existing account outside the list is refused by AWS at apply.
- Whether a change to `email` forces replacement must be confirmed on the first plan of a real
  organization. It is not confirmed here.
