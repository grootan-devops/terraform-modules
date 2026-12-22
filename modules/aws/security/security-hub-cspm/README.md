# AWS Security Hub CSPM Module

Enables Security Hub CSPM (the classic `aws_securityhub_*` service, not Security Hub V2) in one
account and Region. It subscribes to the standards the caller names and sets control states
explicitly. From the right account, it also designates the organization's delegated administrator,
sets the organization configuration (`LOCAL` or `CENTRAL`), the cross-Region finding aggregator and
central configuration policies, and invites classic members.

### Architecture & Managed Resources

![security/security-hub-cspm architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

Owned resources:

| Resource | File | Created when | Key |
| --- | --- | --- | --- |
| `aws_securityhub_account` | `account.tf` | Always (the service must be on for every other resource) | Singleton |
| `aws_securityhub_standards_subscription` | `standards.tf` | `standards` is non-empty | Standards ARN |
| `aws_securityhub_standards_control` | `standards.tf` | `control_overrides` is non-empty | Control ARN |
| `aws_securityhub_organization_admin_account` | `organization.tf` | `organization.delegated_admin_account_id` is set | Singleton (`count`) |
| `aws_securityhub_finding_aggregator` | `organization.tf` | `organization.finding_aggregator` is set | Singleton (`count`) |
| `aws_securityhub_organization_configuration` | `organization.tf` | `organization.configuration` is set | Singleton (`count`) |
| `aws_securityhub_configuration_policy` | `configuration_policy.tf` | `organization.configuration_policies` is non-empty | Policy name |
| `aws_securityhub_configuration_policy_association` | `configuration_policy.tf` | `organization.policy_associations` is non-empty | Target ID |
| `aws_securityhub_member` | `member.tf` | `members` is non-empty | Account ID |

Each optional part has its own switch: it is off when its input is null or empty (standard 02).
There is no top-level `create`.

Referenced, not owned: AWS Organizations, its root, OUs and accounts; the AWS-managed standards and
controls; the AWS Config recorder that many controls need (spec OQ-8); the Security Hub
service-linked role, which AWS creates.

Organization placement (one module instance per account):

| Account | Set |
| --- | --- |
| Management account | `organization.delegated_admin_account_id` only (plus `standards` if the management account is itself checked). |
| Delegated administrator, home Region | `organization.configuration`, `finding_aggregator`, `configuration_policies`, `policy_associations`. |
| Member account (`LOCAL` configuration) or a standalone account | `standards`, `control_overrides`. Under `CENTRAL` configuration, members are configured by policy; do not run this module there. |
| Standalone administrator for accounts outside an organization | `members`. The member account accepts the invitation (outside this module, spec OQ-7). |

Ordering inside one instance: subscriptions wait for the account; control overrides wait for the
subscriptions; the organization configuration waits for the aggregator (required for `CENTRAL`);
policies and associations wait for the organization configuration.

Out of scope for this module (spec OQ-6, OQ-7, OQ-13): product subscriptions, insights, action
targets, classic automation rules and `aws_securityhub_security_controls` (no plan row asks for them;
each needs its own owner), `aws_securityhub_invite_accepter` (acceptance runs in the member account,
not here), and `security_control_custom_parameter` in configuration policies (each parameter needs a
typed value per control; adding it is a separate spec change). Manage them outside this module.

### Security & Compliance Guardrails

- **Encryption at rest (standard 03 section 3.3): not applicable.** None of the resources here has
  a KMS key argument in provider v6.75.0. Security Hub CSPM encrypts findings with an AWS owned key
  that the caller cannot replace. The module therefore takes no `kms_key_arn` input, runs no inline
  key check, has no `kms_key_arn` output, and needs no key policy statements from the caller.
- **Secrets (standard 06): none in state.** State holds ARNs, account IDs, control states and
  reasons, and member emails. Member emails are personal data, not secrets. They are stored in
  state and never output. Restrict access to the state backend accordingly.
- **Default standards are off.** `account.enable_default_standards` defaults to `false`, unlike
  the console and the provider (`true`). Name every standard in `standards`. A new account with no
  `standards` produces no standard findings.
- **Disabling a control hides its findings.** A `DISABLED` override needs a non-empty
  `disabled_reason` (validated). Keep overrides few and reviewed.
- **Removing an override does not restore the control.** The provider abandons the control in its
  current state. To restore one, set `control_status = "ENABLED"`, apply, then remove the key.
- **Central configuration constraints** (provider docs): `CENTRAL` needs `auto_enable = false`,
  `auto_enable_standards = "NONE"` and a finding aggregator. All three are checked at plan.
  `CENTRAL` also needs a delegated administrator that is not the management account. The module
  cannot tell which account it runs in, so that rule is documented, not checked (spec V11, OQ-3).
- **Policy scope.** A configuration policy applies to every account under each target it is
  associated with. There is no default association, and each target is an explicit map key.
- **Auto-enable for new accounts** (`auto_enable`) defaults to `false`.
- **Least privilege (standard 03 section 3.4).** No role, no IAM policy, no guardrail (SCP or deny)
  is created. `control_finding_generator` can only be changed in the administrator account for an
  organization member.
- **Logging, public exposure, encryption in transit (standard 08 section 8.3).** Security Hub has
  no public endpoint or TLS setting. API calls are recorded in CloudTrail.
- AWS security guidance: <https://docs.aws.amazon.com/securityhub/latest/userguide/security.html>,
  central configuration: <https://docs.aws.amazon.com/securityhub/latest/userguide/central-configuration-intro.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

| Provider | Version |
| --- | --- |
| aws | >= 6.75.0 |

No `provider` block and no `region` variable: the calling stack configures the provider in the
Region to enable (standard 06). Run one instance per Region where Security Hub CSPM is needed.

## Usage Examples

### Minimal Working Example

Four inputs: Security Hub CSPM on, with one standard.

```hcl
module "security_hub_cspm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub-cspm?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "cspm"

  standards = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
}
```

### Complete Production Example

The delegated administrator's instance: two standards, one disabled control, `CENTRAL`
configuration with an aggregator, two policies and three associations. This is
[examples/complete](examples/complete/main.tf) without its `terraform`, `provider` and `output`
blocks.

```hcl
locals {
  fsbp = "arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"
  cis  = "arn:aws:securityhub:us-east-1::standards/cis-aws-foundations-benchmark/v/3.0.0"
}

# Delegated administrator account instance. The management account runs its own instance with only
# organization.delegated_admin_account_id set (see the README).
module "security_hub_cspm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub-cspm?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "cspm"

  account = {
    enable_default_standards  = false
    auto_enable_controls      = true
    control_finding_generator = "SECURITY_CONTROL"
  }

  standards = [local.fsbp, local.cis]

  control_overrides = {
    "arn:aws:securityhub:us-east-1:210987654321:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6" = {
      control_status  = "DISABLED"
      disabled_reason = "Root user access is removed by centralized root access management."
    }
  }

  organization = {
    configuration = {
      configuration_type = "CENTRAL"
    }

    finding_aggregator = {
      linking_mode      = "SPECIFIED_REGIONS"
      specified_regions = ["eu-west-1", "us-west-2"]
    }

    configuration_policies = {
      workloads-baseline = {
        description                  = "FSBP and CIS for every workload account; all controls on."
        service_enabled              = true
        enabled_standard_arns        = [local.fsbp, local.cis]
        disabled_control_identifiers = []
      }
      sandbox-off = {
        description     = "Security Hub CSPM off in throwaway sandbox accounts."
        service_enabled = false
      }
    }

    policy_associations = {
      "ou-abcd-11111111" = "workloads-baseline"
      "ou-abcd-22222222" = "sandbox-off"
      "123456789012"     = "SELF_MANAGED_SECURITY_HUB"
    }
  }
}
```

The management account designates the administrator with its own instance:

```hcl
module "security_hub_cspm_management" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub-cspm?ref=<version>"

  application  = "security"
  environment  = "prod"
  name         = "cspm-management"
  organization = { delegated_admin_account_id = "210987654321" }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label, rendered into `application-environment-name`. Lowercase letters, digits, single hyphens. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name of this module instance, rendered into `application-environment-name`. Lowercase letters, digits, single hyphens. | `string` | **Required** | Yes |
| `account` | `enable_default_standards` (default `false`), `auto_enable_controls` (default `true`), `control_finding_generator` (`SECURITY_CONTROL`, `STANDARD_CONTROL` or `null`). | `object({...})` | `{}` | No |
| `standards` | Standards ARNs to subscribe to. | `set(string)` | `[]` | No |
| `control_overrides` | Control states keyed by control ARN: `control_status` (`ENABLED` or `DISABLED`), `disabled_reason` (required for `DISABLED`). | `map(object({...}))` | `{}` | No |
| `members` | Invitation members keyed by account ID: `email`, `invite` (default `true`). | `map(object({...}))` | `{}` | No |
| `organization` | `delegated_admin_account_id`; `configuration` (`configuration_type` default `LOCAL`, `auto_enable` default `false`, `auto_enable_standards` default `NONE`); `finding_aggregator` (`linking_mode`, `specified_regions`); `configuration_policies` keyed by name (`description`, `service_enabled`, `enabled_standard_arns`, exactly one of `enabled_control_identifiers` or `disabled_control_identifiers` when enabled); `policy_associations` (target ID to policy key, policy UUID, policy ARN or `SELF_MANAGED_SECURITY_HUB`). | `object({...})` | `{}` | No |

Plan-time validations (standard 08 section 8.9; each has a negative run in `tests/unit.tftest.hcl`):

| # | Input | Rule |
| --- | --- | --- |
| - | `application`, `name` | `^[a-z0-9]+(-[a-z0-9]+)*$` |
| - | `environment` | One of `dev`, `staging`, `prod` |
| V1 | `standards` | `^arn:aws[a-z-]*:securityhub:([a-z0-9-]+)?::(standards\|ruleset)/[a-z0-9-]+/v/[0-9.]+$` |
| V2 | Override's standard subscribed | Documented, not checked (see Deviations) |
| V3 | `control_overrides` keys | `^arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:control/[a-z0-9-]+(/v/[0-9.]+)?/[A-Za-z0-9._-]+$`. A bare control ID (`IAM.1`) fails. |
| V4 | `control_status` | `ENABLED` or `DISABLED` |
| V5 | `disabled_reason` | Non-empty when `DISABLED` |
| V6 | `account.control_finding_generator` | `SECURITY_CONTROL`, `STANDARD_CONTROL` or null |
| V7 | `members` | Keys `^[0-9]{12}$` (one block); `email` `^[^@\s]+@[^@\s]+\.[^@\s]+$` (one block) |
| V8 | `delegated_admin_account_id` | `^[0-9]{12}$` when set |
| - | `configuration` values | `configuration_type` `LOCAL` or `CENTRAL`; `auto_enable_standards` `NONE` or `DEFAULT` |
| V9 | `CENTRAL` | `auto_enable = false` and `auto_enable_standards = "NONE"` |
| V10 | `CENTRAL` | `finding_aggregator` set |
| V11 | `CENTRAL` | Delegated administrator is not the management account: documented, not checked |
| - | `LOCAL` | No `configuration_policies` and no `policy_associations` |
| V12 | `configuration_policies` | Enabled: at least one standard (block a); each standards ARN matches V1 (block b); exactly one control list (block c). Disabled: no standards and no control list (block d) |
| V13 | `policy_associations` | Keys: account ID, root `r-...` or OU `ou-...-...`. Values: a policy key, a policy UUID, a configuration policy ARN (`arn:<partition>:securityhub:<region>:<account>:configuration-policy/<UUID>`), or `SELF_MANAGED_SECURITY_HUB`. An ARN is sent to the provider as its UUID |
| V14 | `finding_aggregator.linking_mode` | `ALL_REGIONS`, `ALL_REGIONS_EXCEPT_SPECIFIED`, `SPECIFIED_REGIONS`, `NO_REGIONS` |
| V15 | `finding_aggregator.specified_regions` | Non-empty for `*_SPECIFIED*` modes, empty otherwise (block a); each `^[a-z]{2}(-[a-z]+)+-[0-9]$` (block b) |
| V16 | `configuration_policies` keys | `^[A-Za-z0-9 _.!*/-]{1,128}$` with at least one non-space character |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the account resource (the AWS account ID). | No |
| `arn` | ARN of the hub in this account and Region. | No |
| `name` | Rendered governance name `application-environment-name`. | No |
| `standards_subscription_arns` | Map of standards ARN to subscription ARN. | No |
| `control_override_ids` | Map of control ARN to the adopted control's ID. | No |
| `organization_admin_account_id` | Delegated administrator account ID designated here, or null. | No |
| `organization_configuration_type` | `LOCAL` or `CENTRAL` set here, or null. | No |
| `finding_aggregator_arn` | Finding aggregator ARN, or null. | No |
| `configuration_policy_ids` | Map of policy key to policy UUID. | No |
| `configuration_policy_arns` | Map of policy key to policy ARN. | No |
| `member_ids` | Map of member account ID to member resource ID. No emails. | No |

## Defaults

The same in every environment (standard 02).

| Setting | Default | Note |
| --- | --- | --- |
| `account.enable_default_standards` | `false` | Provider default is `true`; the module subscribes only to named standards (spec OQ-2). |
| `account.auto_enable_controls` | `true` | Provider default. |
| `account.control_finding_generator` | `null` | Keeps the AWS setting. |
| `standards`, `control_overrides`, `members` | empty | Nothing subscribed, overridden or invited. |
| `organization.configuration.configuration_type` | `LOCAL` | |
| `organization.configuration.auto_enable` | `false` | |
| `organization.configuration.auto_enable_standards` | `NONE` | Provider applies `DEFAULT` when unset; the module sets `NONE` (spec OQ-5). |
| `members[*].invite` | `true` | Provider default is `false` (spec OQ-14). |

## Baseline features that do not apply

| Standard | Status | Reason |
| --- | --- | --- |
| 03 section 3.1 Alarms | Not applicable | No CloudWatch metric is documented for these resources. Findings are the operational signal (spec OQ-11). No `alarms` input, no `alarm_arns` output. |
| 03 section 3.2 Backup | Exempt | AWS Backup does not support Security Hub. The recovery path is re-apply; findings are regenerated by the checks. |
| 03 section 3.3 KMS | Not applicable | No KMS argument (see Security). |
| 03 section 3.4 IAM role | Not applicable | No role; Security Hub uses its service-linked role. |
| 03 section 3.5 HA | Regional by design | No AZ setting. Cross-Region visibility is the finding aggregator. |
| 03 section 3.7 Logging | Not applicable | No log group. |
| 12 Tags | Not applicable | No resource here has a `tags` argument at provider v6.75.0, so there is no `tags` input (spec OQ-9). |

## Design decisions (spec open questions, recommended defaults taken)

The spec is DRAFT. Each open question takes its recommended default; the owner records acceptance.

| Spec OQ | Decision |
| --- | --- |
| OQ-1, OQ-4 Control ARN form | V3 accepts the provider docs form (`control/<standard>/v/<version>/<control>`) and the spec's shorter form. Confirm in the sandbox. |
| OQ-2 Default standards | `false`. |
| OQ-3 Delegated administrator check | Documented, not checked. |
| OQ-5 `auto_enable_standards` | `NONE`, set explicitly. |
| OQ-6 Excluded classic resources | Out of scope: product subscriptions, insights, action targets, classic automation rules and `aws_securityhub_security_controls` are not managed here. |
| OQ-7 Member-side acceptance | Out of scope: the member account accepts the invitation outside this module. |
| OQ-8 AWS Config dependency | Documented; not created. |
| OQ-9 Tags | No `tags` input. |
| OQ-10 Output shape | `id` and `arn` are the account resource; keyed maps elsewhere. |
| OQ-11 Alarms | None. |
| OQ-12 Coexistence with Security Hub V2 | Both may run in one account. Consumers choose which findings to read; enabling both can duplicate findings downstream. |
| OQ-13 Control custom parameters | Out of scope: `security_control_custom_parameter` is not exposed; adding it is a separate spec change. |
| OQ-14 Member `invite` default | `true` for listed members. |

## Ownership, lifecycle and caveats

- **Destroying the module disables Security Hub CSPM** in the account and Region
  (`aws_securityhub_account`). Findings history is lost.
- **Control overrides are adoptions.** See Security for the restore procedure.
- **Renaming a policy key replaces the policy**, and every association to it moves to the new one.
- **Changing an association's target recreates it** (`target_id` is ForceNew).
- **Linking mode changes** change which Regions' findings reach the aggregation Region.
- **Member invitations** must be accepted by the member account.
- **AWS Config**: controls that evaluate resource configuration need an AWS Config recorder in the
  account and Region. Without it they report no data.
- **IAM eventual consistency (standard 05)**: no role or key policy is created. Not applicable.

Quotas (not checked at plan, standard 08 section 8.9): configuration policies per organization,
members per administrator, and others. See <https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub_limits.html>.

## Deviations from the standard and the spec

Recorded for the module owner.

| Item | Deviation | Reason |
| --- | --- | --- |
| Standard 12 names | Configuration policy names are the `configuration_policies` keys, not `application-environment-name` | Spec V16 and B5: the key is the policy name. The rendered name is the `name` output only. |
| Standard 12 tags | No `tags` input | No taggable resource (spec OQ-9). |
| Standard 04 | `id`/`arn` are the account resource; no `kms_key_arn` | Spec OQ-10; no key input. |
| Spec section 4 `id` | `aws_securityhub_account.this.id`, never null | The account resource has no switch (always created), so the spec's `this[0]`/null form does not apply. |
| Spec V2 | Not checked at plan | A standard can be subscribed outside `standards` (`enable_default_standards = true` or another stack), so a plan-time check would reject valid input. The unit test's "V2 invalid control ID" run checks that a bare control ID is rejected (enforced by V3). |
| Spec V3 | Regex also accepts `/v/<version>/` | The spec's regex rejects the provider docs example `control/cis-aws-foundations-benchmark/v/1.2.0/1.10`. |
| Spec V12 | `enabled_control_identifiers` and `disabled_control_identifiers` default to `null`, not `[]` | With `[]` defaults, "exactly one set" could not express `disabled_control_identifiers = []` (all controls on), which the provider docs use. |
| Spec V13 | `SELF_MANAGED_SECURITY_HUB` is a value (policy ID), not a key | The provider docs list it for `policy_id`. A key of `SELF_MANAGED_SECURITY_HUB` fails. |
| Spec V13 | Values also accept a configuration policy ARN | `StartConfigurationPolicyAssociation` takes the ARN, the UUID or `SELF_MANAGED_SECURITY_HUB`. The provider reads `policy_id` back as the UUID, so the module sends an ARN as its UUID to avoid a change on every plan. |
| Spec V16 | Policy name characters are letters, digits, space and `_ . ! * / -` | The `CreateConfigurationPolicy` API reference permits alphanumerics and `- . ! * /` (pattern `.*\S.*`). Space and `_` are kept from the spec's pattern; the API reference does not list them, so a name with a space or `_` is accepted at plan but not confirmed by AWS (open; the sandbox tests do not cover it yet). The 128-character limit is the spec's (B5); the API reference states no maximum length. |
| Spec V14 | Adds `NO_REGIONS` | Listed in the provider v6.75.0 docs; takes no Regions. |
| Standard 09 section 8a (latest resources) | Control states use `aws_securityhub_standards_control`, not `aws_securityhub_standards_control_association` | The approved spec names `aws_securityhub_standards_control` keyed by control ARN (V3). The association resource exists at v6.75.0 (`standards_arn`, `security_control_id`, `association_status`, `updated_reason`) and adopts and abandons controls the same way (provider docs), but it is keyed by standard ARN plus security control ID, so switching changes the `control_overrides` key form and needs a spec change. Kept for this release; the owner decides on the switch. |
| Spec section 3 | Added validations: `configuration` value lists; `LOCAL` with policies; a disabled policy with standards or controls | Combinations that fail at apply (standard 08 section 8.9). |
| Spec B2, B3, B6 (unit test) | The test cannot assert that no `tags` or `kms_key_arn` variable exists | Terraform 1.17.3 only warns about an undeclared run variable. B6 is a plan with no key input; B2 and B3 have no run. |

## References

- Provider `hashicorp/aws` v6.75.0 docs: `r/securityhub_account`, `r/securityhub_standards_subscription`,
  `r/securityhub_standards_control`, `r/securityhub_organization_admin_account`,
  `r/securityhub_organization_configuration`, `r/securityhub_finding_aggregator`,
  `r/securityhub_configuration_policy`, `r/securityhub_configuration_policy_association`,
  `r/securityhub_member`, `r/securityhub_account_v2`.
- Central configuration: <https://docs.aws.amazon.com/securityhub/latest/userguide/central-configuration-intro.html>.
- CreateConfigurationPolicy (policy name characters): <https://docs.aws.amazon.com/securityhub/1.0/APIReference/API_CreateConfigurationPolicy.html>.
- StartConfigurationPolicyAssociation (policy ARN, UUID or `SELF_MANAGED_SECURITY_HUB`): <https://docs.aws.amazon.com/securityhub/1.0/APIReference/API_StartConfigurationPolicyAssociation.html>.
- Cross-Region aggregation: <https://docs.aws.amazon.com/securityhub/latest/userguide/finding-aggregation.html>.
- Quotas: <https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub_limits.html>.
- Well-Architected security pillar, detection:
  <https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/detection.html>.
