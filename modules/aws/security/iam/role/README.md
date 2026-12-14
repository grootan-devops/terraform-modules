# AWS IAM Role Module

Creates one IAM role that AWS services assume, with a trust policy built from a set of AWS service
principals, and owns the role's inline policies and managed-policy attachments exclusively. Service
modules call it to get a role they hand to their service (Lambda, ECS tasks, EventBridge, and so on);
they pass the permission policies in and read the role's `arn` and `name`.

### Architecture & Managed Resources

| Resource | File | Created when |
| --- | --- | --- |
| `aws_iam_role.this` | `iam.tf` | Always |
| `aws_iam_role_policy.this[key]` | `iam.tf` | One per `inline_policies` key |
| `aws_iam_role_policy_attachment.this[key]` | `iam.tf` | One per `managed_policy_arns` key |
| `aws_iam_role_policies_exclusive.this` | `iam.tf` | Always (empty `policy_names` when no inline policy is passed) |
| `aws_iam_role_policy_attachments_exclusive.this` | `iam.tf` | Always (empty `policy_arns` when no ARN is passed) |
| `data.aws_partition.current` | `data.tf` | Always (partition checks) |

There is no top-level `create` and no per-object switch: every resource is either always created or
an empty collection. The role's deprecated `inline_policy` block and `managed_policy_arns` argument
are not used.

**Names.** The role name is the rendered name `<application>-<environment>-<name>` (standard 12).
AWS limits role names to 64 characters of `[\w+=,.@-]`; `application` and `name` exclude the comma because they are also tag values, and IAM tag values reject it. A rendered name of 64 characters or fewer
is used unchanged. A longer one becomes its first 58 characters, `-`, and the first 5 hex
characters of the MD5 of the full rendered name, which is exactly 64 characters. The hash covers
the full name, so two long names that share a 58-character prefix do not collide. The `Name` tag
always carries the full untruncated rendered name, which is limited to 256 characters. IAM role
names are not case-sensitive for uniqueness: `Orders-dev-worker` and `orders-dev-worker` collide in
one account. Renaming `application`, `environment` or `name` (or changing `path`) replaces the role,
and a new long name gets a new hash.

**Tags.** `local.tags` on the role: caller `tags` merged first, then the governance tags
`Application`, `Environment`, `Name` and `ManagedBy` last, so they cannot be overridden. The other
four resources have no `tags` argument in the provider.

**Trust policy.** Built with `jsonencode` from `trusted_services` and `trust_conditions`:

- Every statement is `Effect = "Allow"`, `Action = "sts:AssumeRole"`, a `Service` principal, and no
  `Sid`.
- Services without a `trust_conditions` entry share one statement; the list is sorted, so the JSON
  is deterministic.
- Each service with a `trust_conditions` entry gets its own statement with a `Condition`:
  `StringEquals aws:SourceAccount` when `source_accounts` is non-empty, `ArnLike aws:SourceArn` when
  `source_arns` is non-empty. Both together are ANDed; several values under one key are ORed.

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "Service": ["ecs-tasks.amazonaws.com", "lambda.amazonaws.com"] },
      "Action": "sts:AssumeRole"
    },
    {
      "Effect": "Allow",
      "Principal": { "Service": ["events.amazonaws.com"] },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": { "aws:SourceAccount": ["111122223333"] },
        "ArnLike": { "aws:SourceArn": ["arn:aws:events:us-east-1:111122223333:rule/*"] }
      }
    }
  ]
}
```

Source conditions are opt-in per principal. AWS recommends `aws:SourceArn` and `aws:SourceAccount`
on service-role trust policies to prevent the confused deputy problem; set them for every service
that passes those keys. Not every service passes them when it assumes a role, and a condition on a
service that does not pass the key blocks `AssumeRole` (see Known caveats).

Only AWS service principals (`*.amazonaws.com`, `*.amazonaws.com.cn`) are supported. Federated
(OIDC or SAML, and `cognito-identity.amazonaws.com`), AWS-account, role and cross-account
principals, and `*`, fail validation. They are
out of scope and may return as additive inputs later. `pods.eks.amazonaws.com` (EKS Pod Identity)
also needs `sts:TagSession`, which this module does not render.

**Defaults** (the same in every environment; `environment` is a label only):

| Setting | Default | Notes |
| --- | --- | --- |
| `path` | `/` | Part of the ARN. Changing it replaces the role. |
| `max_session_duration` | `3600` | Applies to sessions assumed through the CLI or API. It has no effect on sessions AWS services assume, and role chaining caps a session at one hour. |
| `permissions_boundary_arn` | `null` | No boundary. |
| `description` | `null` | No description. |
| `force_detach_policies` | `false` | Fixed, not an input. The per-policy resources remove their own policies on destroy. |
| `trust_conditions`, `inline_policies`, `managed_policy_arns`, `tags` | `{}` | |

**Alarms.** None, and no `alarms` object (standard 3.1 exemption). IAM is not in the CloudWatch
list of AWS services that publish metrics, so a role has no metric to alarm on. Monitoring failed
`AssumeRole` calls needs CloudTrail events, which belong to `management/cloudtrail`.

**Backup and recovery.** No backup vault (standard 3.2 exemption). AWS Backup's feature
availability page does not list IAM. Recovery is the Terraform code and state: re-apply recreates
the role, with a new `unique_id`.

**KMS.** Not applicable (standard 3.3). None of the five resources or `aws_partition` has a KMS
argument in provider 6.75.0, so there is no `kms_key_arn` input, no inline key check and no
`kms_key_arn` output. Policies a caller passes may grant `kms:*` actions; those belong to the
calling service module's README.

**High availability.** IAM is an AWS-managed global control plane with no AZ or Region setting, so
there is no `ha` object.

**Logging.** No log group (standard 3.7 not applicable). Role use is recorded by CloudTrail.

### Security & Compliance Guardrails

- **Least privilege is the caller's contract.** The module writes no permission policy. It passes
  `inline_policies` and `managed_policy_arns` through unchanged and does not check actions or
  resources for wildcards: an inline policy with `"Action": "*"` or an attachment of
  `AdministratorAccess` is accepted. Each service module that calls this one owns its own no-`*`
  check (plan baseline B7) on the JSON it generates. The trust policy the module writes has no `*`
  principal and only `sts:AssumeRole`.
- **Exclusive ownership.** The two exclusive resources remove any inline policy or managed
  attachment on the role that is not in the inputs, on every apply. Pass every policy the role
  needs through `inline_policies` and `managed_policy_arns`; another stack that attaches a policy to
  this role is reverted on its next apply. See Ownership and lifecycle boundaries for destroy.
- **Permissions boundary.** `permissions_boundary_arn` (standard 3.4) sets the role's boundary when
  not null. It is optional, not a guardrail. The module adds no SCP, RCP or deny statement.
- **Secrets.** Policy JSON, names and tags are stored in Terraform state and appear in plans. Do not
  put secrets in them. No input is marked sensitive because none carries a secret.
- **Plan-time validation** (standard 8.9). Every input has a validation with a message naming the
  bad value or key; see the input table. Cross-input checks: `trust_conditions` keys must be in
  `trusted_services`; each `trust_conditions` entry needs a non-empty list; the rendered name is at
  most 256 characters; `tags` keys must be unique ignoring case and must not be a case variant of a
  governance key; the same ARN must not appear under two `managed_policy_arns` keys; and
  (preconditions on `aws_iam_role.this`) every managed policy ARN, the boundary ARN and every
  `trust_conditions` source ARN must be in the provider's partition, and a `.amazonaws.com.cn`
  service principal needs the `aws-cn` partition. The partition preconditions are an inference: no
  AWS page read states that a cross-partition ARN or principal is rejected, and they never block a
  valid input. A plain `.amazonaws.com` principal is accepted in every partition.
- **Not validated** (AWS enforces at apply, and the adjustable quotas cannot be known per account):
  trust policy length, managed policies per role, the inline policy aggregate size, roles per
  account, wildcards in passed policies, and the `Version` field of passed policies.
- AWS IAM security best practices:
  <https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0**. The module declares no `provider` block and no
`region` input; IAM is global and the calling stack's provider is used. The unit tests do not use
`override_during` and run on the Terraform versions `terraform test` with `mock_provider` supports.

## Usage Examples

### Minimal Working Example

```hcl
module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "dev"
  name             = "worker"
  trusted_services = ["lambda.amazonaws.com"]
}
```

### Complete Production Example

```hcl
module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "worker"
  description = "Orders worker: consumes the orders queue."

  trusted_services = ["lambda.amazonaws.com", "scheduler.amazonaws.com"]
  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = [var.schedule_group_arn]
    }
  }

  inline_policies = {
    consume = data.aws_iam_policy_document.consume.json
  }

  managed_policy_arns = {
    lambda_basic_execution = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
  }

  permissions_boundary_arn = var.permissions_boundary_arn
  path                     = "/service-role/"
  max_session_duration     = 3600

  tags = {
    Team = "payments"
  }
}
```

Runnable copies live in `examples/minimal` and `examples/complete`. Replace `<version>` with the
release tag your stack pins.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label, part of the rendered name application-environment-name and the Application tag. Non-empty; letters, digits and _ + = . @ - only. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. A label only; no default or setting depends on it. | `string` | **Required** | Yes |
| `name` | Component name, part of the rendered name application-environment-name, which is the role name (above 64 characters: the first 58, -, and a 5-character MD5 hash) and the Name tag. Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 256 characters. | `string` | **Required** | Yes |
| `tags` | Additional tags for the role. At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws: in any case, must be unique ignoring case, and must not be a case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win. | `map(string)` | `{}` | No |
| `trusted_services` | AWS service principals allowed to assume the role, for example lambda.amazonaws.com. At least one; each service.amazonaws.com or service.amazonaws.com.cn. cognito-identity (a federated principal), account, role, OIDC and SAML principals and * are rejected. | `set(string)` | **Required** | Yes |
| `trust_conditions` | Optional confused-deputy conditions per service principal; each key is an entry of trusted_services. source_accounts (12-digit account IDs) renders StringEquals aws:SourceAccount and source_arns (ARNs in the current partition, wildcards allowed in Region and account) renders ArnLike aws:SourceArn; at least one must be non-empty, and both together are ANDed. | `map(object({...}))` | `{}` | No |
| `inline_policies` | Inline policies owned by the role: policy name (1 to 128 characters of letters, digits and _ + = , . @ -) to policy JSON object, for example from aws_iam_policy_document. Passed through unchanged with no action or resource check. Inline policies not listed are removed on apply. | `map(string)` | `{}` | No |
| `managed_policy_arns` | Managed policies attached to the role: stable key (^[a-z][a-z0-9_]{0,63}$) to IAM policy ARN (AWS managed or customer managed, 20 to 2,048 characters, in the current partition). No ARN under two keys. Attachments not listed are removed on apply. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | Optional IAM policy ARN (20 to 2,048 characters, in the current partition) set as the role's permissions boundary. null sets none. | `string` | `null` | No |
| `max_session_duration` | Maximum session duration in seconds for sessions assumed through the AWS CLI or API, 3600 to 43200. It does not limit sessions AWS services assume. | `number` | `3600` | No |
| `path` | IAM path for the role: / or /path/ of printable ASCII, at most 512 characters. Changing it replaces the role. | `string` | `"/"` | No |
| `description` | Optional role description: at most 1,000 characters of tab, line feed, carriage return, printable ASCII and U+00A1 to U+00FF. null sets none. | `string` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `arn` | Role ARN, including the path. | No |
| `name` | Role name as created: application-environment-name, truncated to 58 characters plus - and a 5-character hash when longer than 64. | No |
| `id` | Role ID (equals the role name). | No |
| `unique_id` | Stable unique ID of the role (AROA...). Changes when the role is recreated. | No |

There is no `role_arn` (this module is the role; `arn` is the role ARN), no `kms_key_arn` (no KMS
input), no `alarm_arns` (no alarms), no `endpoint` and no `backup_plan_arn`.

## Integrations

| Integration | What the caller provides |
| --- | --- |
| AWS service that assumes the role | Its principal in `trusted_services`, for example `lambda.amazonaws.com`. |
| Confused-deputy protection | A `trust_conditions` entry for the principal with `source_accounts` and, where the service passes it, `source_arns`. |
| Service modules (consumers) | Generated policy JSON through `inline_policies`, ARNs through `managed_policy_arns`, and `permissions_boundary_arn` passed through. They read `arn` and `name`. Wildcard checks on generated JSON are the service module's own test. |
| Handing the role to a service | The deployer needs `iam:PassRole` on this role. The module does not grant it. |
| EC2 instance profile | Not created here; `compute/ec2` creates it from this module's `name`. |
| KMS key policy naming the role | Put `module.<role>.arn` in the `security/kms` key policy only after the role exists (see Known caveats). |

**Deployer IAM actions** (from the provider source calls): `iam:CreateRole`, `iam:GetRole`,
`iam:UpdateRole`, `iam:UpdateAssumeRolePolicy`, `iam:UpdateRoleDescription`, `iam:DeleteRole`,
`iam:PutRolePermissionsBoundary`, `iam:DeleteRolePermissionsBoundary`, `iam:PutRolePolicy`,
`iam:GetRolePolicy`, `iam:DeleteRolePolicy`, `iam:ListRolePolicies`, `iam:AttachRolePolicy`,
`iam:DetachRolePolicy`, `iam:ListAttachedRolePolicies`, `iam:ListInstanceProfilesForRole`,
`iam:RemoveRoleFromInstanceProfile`. The tag actions `iam:TagRole`, `iam:UntagRole` and
`iam:ListRoleTags` are also needed but were not verified against the Service Authorization
Reference.

## Quotas and limits

From <https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html>. The module does
not enforce the adjustable quotas; AWS rejects the apply when one is exceeded.

| Limit | Value | Enforced at plan |
| --- | --- | --- |
| Role name | 64 characters | Yes (truncation with hash) |
| Path | 512 characters | Yes |
| Description | 1,000 characters | Yes |
| Tags per role | 50 (module allows 46 caller tags; provider `default_tags` count against the same 50) | Yes (46) |
| Trust policy length | 2,048 characters (adjustable to 8,192) | No |
| Managed policies per role | 20 (adjustable to 25) | No |
| Inline policies, aggregate per role | 10,240 characters | No |
| Roles per account | 1,000 (adjustable) | No |

## Ownership and lifecycle boundaries

Owned: the role, its inline policies and managed attachments, and the two exclusive-ownership
resources. Referenced: managed policies and the permissions boundary (ARNs). Not in this module:
managed policy creation (`aws_iam_policy`), instance profiles, service-linked roles, IAM users and
groups, access keys, and non-service trust types.

**Exclusive ownership and destroy.** The exclusive resources read the role on every plan, so an
out-of-band inline policy or attachment shows as drift and the next apply removes it. Their delete
is a no-op: on destroy they detach nothing. The per-policy resources (`aws_iam_role_policy`,
`aws_iam_role_policy_attachment`) remove their own policies before the role is deleted, which is
why the module uses them even though the attachments exclusive resource could attach ARNs itself.
With `force_detach_policies = false`, `DeleteRole` removes no policy, so a policy attached
out-of-band after the last apply makes `terraform destroy` fail with `DeleteConflict`. Run
`terraform apply` first (it removes the policy), or detach it by hand, then destroy.

**Recreation.** `name` (through `application`, `environment`, `name`) and `path` are ForceNew.
Renaming an `inline_policies` or `managed_policy_arns` key replaces that policy or attachment. No
`moved` blocks are provided (standard 05); record recreations in `CHANGELOG.md`. Renaming a managed_policy_arns key while keeping its ARN can leave the policy detached; remove the entry and apply, then add it under the new key, or run a second apply and confirm an empty plan.

## Known caveats

- **IAM eventual consistency** (standard 05). A role used right after it is created can fail with
  "cannot be assumed" or "invalid principal", for example when a `security/kms` key policy in the
  same apply names this role's `arn`. Reference the ARN only after the role exists and re-run the
  apply if the first one fails. The provider retries `CreateRole` and `UpdateAssumeRolePolicy` on
  "Invalid principal in policy".
- **Exclusive create ordering.** The inline exclusive resource lists the policy names from the
  `aws_iam_role_policy` resources, so it is created after them. If IAM returns a stale list right
  after create, the first apply can fail once; re-run it.
- **Source conditions.** A `source_arns` condition on a service that does not pass `aws:SourceArn`
  blocks `AssumeRole`. Check the service's documentation before adding one (sandbox check S6).
- **Service-linked role policies.** Attaching a policy under `policy/aws-service-role/` is expected
  to fail at apply with `PolicyNotAttachable`; it is not validated yet (sandbox check S7).
- **Tag keys differing only by case** are rejected at plan; whether `CreateRole` itself rejects them
  is not yet observed (sandbox check S8).
- **Trust policy form.** IAM may return the trust JSON in a different form; the provider suppresses
  equivalent-policy diffs. Sandbox check S1 asserts an empty plan after apply.
- **`max_session_duration`** has no effect on sessions AWS services assume.
- **Console Switch Role.** The AWS console's Switch Role can fail when the role's path plus its
  name is above 64 characters. Such a role can still be assumed through the CLI and API.

## Tests

- `tests/unit.tftest.hcl`: plan-only runs with `mock_provider "aws"` (no AWS calls) and two
  `apply` runs under the mock (`apply_mock` for the outputs, `managed_policy_key_rename_applied`
  for the key-rename fixture). Positive runs for defaults, tag merge and precedence,
  environment as a label, name truncation, trust policy rendering and conditions, inline and
  managed policies, exclusive resources, wildcard pass-through, the boundary, and `aws-cn` inputs
  accepted in the `aws-cn` partition; one `expect_failures` run per validation and per partition
  precondition. B6 (no KMS) and B8 (no alarms) are absences that `terraform test` cannot assert;
  they are checked by code search.
- `tests/sandbox/integration.tftest.hcl`: real AWS, sandbox account only, not run by plain
  `terraform test` (`terraform test -test-directory=tests/sandbox`). It creates and destroys a role
  and covers S1 (create), S4, S5, S10, S11 and S12. Manual checks in the same sandbox:
  - S1: `terraform plan -detailed-exitcode` after apply exits 0.
  - S2: add an inline policy and an attachment out-of-band; the next plan shows their removal and
    apply removes them.
  - S3: destroy with an out-of-band policy attached fails with `DeleteConflict`; apply, then destroy
    succeeds.
  - S6: a `source_arns` condition on a service that does not pass `aws:SourceArn` blocks
    `AssumeRole`.
  - S7: `managed_policy_arns` with a `policy/aws-service-role/` ARN returns `PolicyNotAttachable`.
  - S8: tag keys `name` and `Name` sent directly to `CreateRole`; record the behaviour.
  - S13: five roles with three inline policies each apply without an exclusive-resource failure.

## AWS references

- CreateRole, PutRolePolicy, AttachRolePolicy, DeleteRole, TagRole:
  <https://docs.aws.amazon.com/IAM/latest/APIReference/>
- IAM quotas: <https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html>
- Confused deputy prevention: <https://docs.aws.amazon.com/IAM/latest/UserGuide/confused-deputy.html>
- Permissions boundaries: <https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html>
- Tagging IAM resources: <https://docs.aws.amazon.com/IAM/latest/UserGuide/id_tags.html>
- Troubleshooting IAM (eventual consistency): <https://docs.aws.amazon.com/IAM/latest/UserGuide/troubleshoot.html>
- Security best practices: <https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html>
- CloudWatch services that publish metrics: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/aws-services-cloudwatch-metrics.html>
- AWS Backup feature availability: <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>
