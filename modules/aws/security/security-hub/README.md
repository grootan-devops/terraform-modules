# AWS Security Hub V2 Module

Enables Security Hub V2 (the unified Security Hub service) for one account and Region, and manages
its aggregator, opt-in features, automation rules and third-party connectors (Jira Cloud, ServiceNow
ITSM, Microsoft Azure). It is built on the `aws_securityhub_*_v2` resources. Security Hub CSPM is a
separate module (`security/security-hub-cspm`); both can run in the same account.

### Architecture & Managed Resources

![security/security-hub architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

One module instance per account, in the aggregation Region. The module declares no provider and no
`region` input; the calling stack's provider sets the Region.

| Resource | Owned or referenced | Switch | Notes |
| --- | --- | --- | --- |
| `aws_securityhub_account_v2` | Owned | `account.create` (default `false`) | Destroying it disables Security Hub V2 in the account and Region. |
| `aws_securityhub_aggregator_v2` | Owned | `aggregator.create` (default `false`) | Links Regions to this aggregation Region. Required before any connector. |
| `aws_securityhub_feature_v2` | Owned | one per `features` key | Only `NETWORK_SCANNING` exists at provider v6.75.0. Has no `tags` argument. |
| `aws_securityhub_automation_rule_v2` | Owned | one per `automation_rules` key | The key is the rule name. |
| `aws_securityhub_connector_v2` | Owned | one per `connectors` key | The key is the connector name. Encrypted with `kms_key_arn`. |
| KMS key (`kms_key_arn`) | Referenced, required | | Created by the caller with `security/kms`. Checked inline in `data.tf` on every plan. Encrypts the connectors. |
| ServiceNow credentials secret | Referenced (`service_now.secret_arn`) | | ARN only. Owned by `security/secrets-manager` or the caller. |
| AWS Config multi-cloud connector | Referenced (`azure.aws_config_connector_arn`) | | Owned by the caller. |
| Source integrations (Inspector, GuardDuty, Macie, Config, CloudTrail) | Not managed | | Each enables its own integration in its own module. |

There is no top-level `create` switch. With all defaults the module plans nothing: the caller turns
on each part explicitly.

Baseline features (standard 03):

| Feature | Decision |
| --- | --- |
| Alarms (03.1) | Not provided. No CloudWatch metric for Security Hub V2 was verified. Connector health is exposed as the `connector_health` output and is an operational check. There is no `alarms` input and no `alarm_arns` output. |
| Backup and recovery (03.2) | Exempt. Security Hub V2 configuration is not a resource type AWS Backup supports, and it holds no data the module owns. Recovery is a re-apply of this configuration. Connectors need the OAuth flow repeated after recreation. |
| KMS (03.3) | `kms_key_arn` is required and non-null, checked inline on every plan, and encrypts the connectors (the only resource here with a key argument). See Security & Compliance Guardrails. |
| HA (03.5) | Regional service with no AZ setting. Cross-Region coverage is the aggregator (`aggregator.region_linking_mode`). No `ha` input. |
| Logging (03.7) | No log group is created. API activity is recorded by CloudTrail in the caller's account. |

Defaults (the same in every environment):

| Input | Default |
| --- | --- |
| `account.create` | `false` |
| `aggregator.create` | `false` |
| `aggregator.region_linking_mode` | `ALL_REGIONS` |
| `aggregator.linked_regions` | `[]` |
| `features`, `automation_rules`, `connectors` | `{}` |
| `automation_rules.*.rule_status` | `ENABLED` (provider default) |
| `automation_rules.*.description` | `Security Hub automation rule <key> managed by <application>-<environment>-<name>` |

`kms_key_arn` has no default: it is required.

Names and tags (standard 12): the base name is `<application>-<environment>-<name>`, used in the
`Name` tag. AWS names come from the map keys: the automation rule name is its `automation_rules`
key, the connector name is its `connectors` key. Keys are validated and never truncated. Every
taggable resource gets `Application`, `Environment`, `Name` and `ManagedBy = "Terraform"`; caller
`tags` (and `connectors.*.tags`) merge first and cannot override them. The aggregator's `Name` is
`<base>-aggregator`; rules and connectors use `<base>-<key>`.

### Security & Compliance Guardrails

**KMS (standard 03.3).** `kms_key_arn` is a required, non-null input with no default, and the
`kms_key_arn` output is never null (standard 04). The connector (`aws_securityhub_connector_v2`) is
the only resource in this module with a key argument (`kms_key_arn`; AWS: "the ARN of KMS key used
to encrypt secrets for the connectorV2", `CreateConnectorV2`). The account, aggregator, feature and
automation rule resources have no key argument at provider v6.75.0. The key is required even when
`connectors` is empty: the inline check still runs, and a caller that adds a connector later does
not change the module's interface. This supersedes the spec's OQ-1 default (optional key, required
only with connectors), which was a deviation from standards 03.3 and 04.

- Accepted forms: key ARN or key ID (validated by the standard 03.3 pattern; aliases are rejected).
  The connector receives the key ARN read back from KMS, so a key ID input works.
- Inline key check (`data.tf`, every plan): the key must be enabled, customer managed, `key_spec` in
  `["SYMMETRIC_DEFAULT"]`, `key_usage == "ENCRYPT_DECRYPT"`, and in the caller's account. The role
  that runs Terraform therefore needs `kms:DescribeKey` on the key for every plan.
- `kms_key_arn` is ForceNew on the connector. A key change recreates every connector, and each new
  connector repeats the OAuth authorization. Rotate with KMS automatic rotation (on in
  `security/kms`), not by swapping keys.
- The module never creates a key, key policy, alias or grant, and cannot read the key policy, so it
  cannot check the statements below.

Key policy statements the caller adds when it creates the key with `security/kms`. "AWS-documented"
rows come from the AWS page
[KMS key policies for Security Hub ticketing integrations](https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub-v2-integrations-key-policy.html),
read on 2026-12-21. "Assumption" rows are not confirmed by an AWS page and are checked by the
sandbox test or left open.

| # | Status | Principal | `security/kms` input | Actions | Conditions |
| --- | --- | --- | --- | --- | --- |
| K1 | AWS-documented (Jira Cloud, ServiceNow) | Service principal `connector.securityhub.amazonaws.com` | `service_principals`, one entry per provider name | `kms:GenerateDataKey`, `kms:Decrypt`, `kms:ReEncrypt*` (AWS text). `security/kms` rejects wildcards, so list `kms:ReEncryptFrom` and `kms:ReEncryptTo`. | `aws:SourceArn` like `arn:<partition>:securityhub:<region>:<account>:connectorv2/*`; encryption context `aws:securityhub:providerName` = `JIRA_CLOUD` or `SERVICENOW`. AWS also matches `kms:EncryptionContext:aws:securityhub:connectorV2Arn` with `StringLike` on the same wildcard ARN; `security/kms` renders encryption context with `StringEquals`, so leave that key out (the `aws:SourceArn` condition already scopes to this account's connectors). |
| K2 | AWS-documented | Service principal `connector.securityhub.amazonaws.com` | `service_principals` | `kms:DescribeKey` | `aws:SourceArn` like `arn:<partition>:securityhub:<region>:<account>:connectorv2/*` |
| K3 | AWS-documented | The IAM role that runs Terraform for this stack (it calls `CreateConnectorV2`) | `key_user_arns` | AWS lists `kms:GenerateDataKey`, `kms:Decrypt`, `kms:ReEncrypt*` (with `kms:ViaService` = `securityhub.<region>.amazonaws.com` and the `providerName` encryption context) and `kms:DescribeKey` (with `kms:ViaService`). `key_user_arns` grants the key-user actions without those conditions, which covers them and also the direct `kms:DescribeKey` the inline check makes at plan. | None through `key_user_arns`. AWS also names `kms:ListAliases`; that is an IAM identity policy permission, not a key policy statement. |
| K4 | Assumption | `connector.securityhub.amazonaws.com` for an Azure connector | `service_principals` | Not documented. The AWS key policy page covers Jira Cloud and ServiceNow only. Whether an Azure connector uses the key, and its `providerName` value, are not confirmed. | Not proposed. Check in a sandbox before setting `connectors.*.connector_provider.azure` with a key whose policy has only K1 and K2. |

**Secrets (standard 06).** The ServiceNow connector takes `service_now.secret_arn`, the ARN of a
Secrets Manager secret. The secret value never passes through this module or its state. The secret's
owner (for example `security/secrets-manager`) handles its rotation. Whether the connector needs a
resource policy on the secret is open (OQ-7).

**OAuth URL.** A Jira Cloud connector stays in `PENDING_AUTHORIZATION` until a Jira administrator
completes the OAuth flow at its `auth_url`. The `connector_auth_urls` output is `sensitive = true`;
read it with `terraform output -json connector_auth_urls` and hand it over through a private channel.

**IAM (standard 03.4).** The module creates no role and writes no policy. It applies no guardrail.

**Destructive actions.** Destroying the module with `account.create = true` disables Security Hub V2.
Destroying the aggregator removes cross-Region linking. Automation rules change what other teams see
on findings; set `rule_status = "DISABLED"` for a trial run before enabling a rule.

AWS references (all read on 2026-12-21). The user guide covers both Security Hub and Security Hub
CSPM; the pages below are the Security Hub (V2) ones this module manages:
- Introduction to AWS Security Hub: https://docs.aws.amazon.com/securityhub/latest/userguide/what-is-securityhub-v2.html
  (automation rules and Jira Cloud and ServiceNow integrations at no extra charge; Azure and Google
  Cloud integrations need the paid Essentials plan).
- Security in AWS Security Hub: https://docs.aws.amazon.com/securityhub/latest/userguide/sh-security.html
  (shared responsibility overview; links to data protection, IAM, resilience and PrivateLink topics).
- Quotas for Security Hub: https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub_limits.html
  (no numbers on the page itself; it points to the General Reference endpoints and quotas page and
  the API reference). Quota values are not copied here.
- KMS key policies for ticketing integrations: https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub-v2-integrations-key-policy.html
- CreateConnectorV2: https://docs.aws.amazon.com/securityhub/1.0/APIReference/API_CreateConnectorV2.html
- CreateAutomationRuleV2: https://docs.aws.amazon.com/securityhub/1.0/APIReference/API_CreateAutomationRuleV2.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.9.0` |
| hashicorp/aws | `>= 6.75.0` (validated against 6.75.0) |

The module has no provider block and no provider aliases.

## Usage Examples

### Minimal Working Example

Five inputs: enable Security Hub V2 in the account and Region. `kms_key_arn` is required even
without connectors.

```hcl
module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "shub"
  account     = { create = true }

  # Required. A customer managed SYMMETRIC_DEFAULT key in this account, created with security/kms.
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
}
```

### Complete Production Example

Aggregator for two linked Regions, network scanning, one automation rule (disabled for a trial), and
Jira Cloud and ServiceNow connectors encrypted with a key from `security/kms` whose policy carries
the key policy statements K1 to K3. The full file is `examples/complete/main.tf`.

```hcl
module "connector_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "payments"
  environment = "prod"
  name        = "shub-connector"
  description = "Security Hub V2 connector encryption"

  # The role that runs Terraform calls CreateConnectorV2 with this key (K3).
  key_user_arns = {
    deployer = "arn:aws:iam::111122223333:role/terraform-deployer"
  }

  # Security Hub connector service principal (K1, K2). One entry per ticketing provider name.
  service_principals = {
    shub-connector-jira = {
      service            = "connector.securityhub.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      source_arns        = ["arn:aws:securityhub:eu-west-1:111122223333:connectorv2/*"]
      encryption_context = { "aws:securityhub:providerName" = "JIRA_CLOUD" }
    }
    shub-connector-servicenow = {
      service            = "connector.securityhub.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      source_arns        = ["arn:aws:securityhub:eu-west-1:111122223333:connectorv2/*"]
      encryption_context = { "aws:securityhub:providerName" = "SERVICENOW" }
    }
    shub-connector-describe = {
      service     = "connector.securityhub.amazonaws.com"
      actions     = ["kms:DescribeKey"]
      source_arns = ["arn:aws:securityhub:eu-west-1:111122223333:connectorv2/*"]
    }
  }
}

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "shub"

  account = { create = true }

  aggregator = {
    create              = true
    region_linking_mode = "SPECIFIED_REGIONS"
    linked_regions      = ["eu-central-1", "us-east-1"]
  }

  features = {
    NETWORK_SCANNING = { feature_status = "ENABLED" }
  }

  automation_rules = {
    "suppress-informational" = {
      description = "Mark informational findings as suppressed"
      rule_order  = 1
      rule_status = "DISABLED"
      criteria = {
        ocsf_finding_criteria_json = jsonencode({
          CompositeFilters = [{
            StringFilters = [{ FieldName = "severity", Filter = { Value = "Informational", Comparison = "EQUALS" } }]
          }]
        })
      }
      action = {
        type                  = "FINDING_FIELDS_UPDATE"
        finding_fields_update = { comment = "Informational finding suppressed by rule", status_id = 3 }
      }
    }
  }

  kms_key_arn = module.connector_key.arn

  connectors = {
    jira-security = {
      description        = "Security findings to Jira project SEC"
      connector_provider = { jira_cloud = { project_key = "SEC" } }
    }
    servicenow-itsm = {
      description = "Security findings to ServiceNow ITSM"
      connector_provider = {
        service_now = {
          instance_name = "example-instance"
          secret_arn    = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:servicenow-credentials-AbCdEf"
        }
      }
    }
  }

  tags = {
    CostCentre = "security"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label. Renders the base name and the `Application` tag. Lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Short name of this stack. Lowercase letters, digits, hyphens; the rendered base name is at most 64 characters. | `string` | **Required** | Yes |
| `tags` | Caller tags merged into every taggable resource. Mandatory tags win. At most 46 keys including the four mandatory tags. | `map(string)` | `{}` | No |
| `account` | Security Hub V2 enablement (`create`). | `object({...})` | `{}` | No |
| `aggregator` | Aggregator (`create`, `region_linking_mode`, `linked_regions`). | `object({...})` | `{}` | No |
| `features` | Opt-in features keyed by feature name (`feature_status`). | `map(object({...}))` | `{}` | No |
| `automation_rules` | Automation rules keyed by rule name (`description`, `rule_order`, `rule_status`, `criteria.ocsf_finding_criteria_json`, `action`). | `map(object({...}))` | `{}` | No |
| `connectors` | Connectors keyed by connector name (`description`, `connector_provider` with exactly one of `jira_cloud`, `service_now`, `azure`, `tags`). | `map(object({...}))` | `{}` | No |
| `kms_key_arn` | ARN or key ID of the customer managed key that encrypts the connectors. Non-null. | `string` | **Required** | Yes |

Object fields:

| Field | Type | Default |
| --- | --- | --- |
| `account.create` | `bool` | `false` |
| `aggregator.create` | `bool` | `false` |
| `aggregator.region_linking_mode` | `string` | `"ALL_REGIONS"` |
| `aggregator.linked_regions` | `set(string)` | `[]` |
| `features.<name>.feature_status` | `string` | required |
| `automation_rules.<name>.description` | `string` | `null` (rendered text) |
| `automation_rules.<name>.rule_order` | `number` | required |
| `automation_rules.<name>.rule_status` | `string` | `"ENABLED"` |
| `automation_rules.<name>.criteria.ocsf_finding_criteria_json` | `string` | required |
| `automation_rules.<name>.action.type` | `string` | required |
| `automation_rules.<name>.action.finding_fields_update` | `object({ comment, severity_id, status_id })` | `null` |
| `automation_rules.<name>.action.external_integration_configuration` | `object({ connector_arn })` | `null` |
| `connectors.<name>.description` | `string` | `null` |
| `connectors.<name>.connector_provider.jira_cloud` | `object({ project_key })` | `null` |
| `connectors.<name>.connector_provider.service_now` | `object({ instance_name, secret_arn })` | `null` |
| `connectors.<name>.connector_provider.azure` | `object({ aws_config_connector_arn, azure_regions, scope_configuration = object({ scope_type, scope_values }) })` | `null` |
| `connectors.<name>.tags` | `map(string)` | `{}` |

Plan-time validations (standard 08 section 8.9; each has an `expect_failures` test in `tests/unit.tftest.hcl`):

| Spec ID | Input | Rule |
| --- | --- | --- |
| | `application`, `name` | Lowercase letters, digits and hyphens; start and end with a letter or digit. Rendered base name at most 64 characters. |
| | `environment` | `dev`, `staging` or `prod`. |
| | `tags` | At most 46 keys including the four mandatory tags. |
| V1 | `aggregator.region_linking_mode` | `ALL_REGIONS`, `ALL_REGIONS_EXCEPT_SPECIFIED` or `SPECIFIED_REGIONS`. |
| V2 | `aggregator.linked_regions` | Region codes matching `^[a-z]{2}(-[a-z]+)+-[0-9]$`; non-empty for `SPECIFIED_REGIONS` and `ALL_REGIONS_EXCEPT_SPECIFIED`; empty for `ALL_REGIONS`. |
| V3 | `connectors` with `aggregator` | Non-empty `connectors` needs `aggregator.create = true`. |
| V4 | `features` keys | `NETWORK_SCANNING`. |
| V5 | `features.*.feature_status` | `ENABLED` or `DISABLED`. |
| V7 | `automation_rules` keys | `^[A-Za-z0-9 _.-]{1,128}$`. |
| | `automation_rules.*.description` | Non-empty when set. |
| V8 | `automation_rules.*.rule_order` | From 1.0 to 1000.0, fractional values allowed (AWS `RuleOrder` range). Uniqueness across rules is not checked. |
| V9 | `automation_rules.*.rule_status` | `ENABLED` or `DISABLED`. |
| V10 | `automation_rules.*.criteria`, `action` | Both set; `ocsf_finding_criteria_json` is valid JSON (checked only when `criteria` is set, so a null `criteria` trips only the "both set" rule); `action.type` is `FINDING_FIELDS_UPDATE` with only `finding_fields_update`, or `EXTERNAL_INTEGRATION` with only `external_integration_configuration`; `connector_arn` is a Security Hub ARN. |
| V11 | `connectors` keys | `^[A-Za-z0-9_-]{3,128}$`. Not truncated. |
| V12 | `connectors.*.connector_provider` | Exactly one of `jira_cloud`, `service_now`, `azure`. |
| V13 | `jira_cloud.project_key` | Non-empty. |
| V14 | `service_now` | `instance_name` non-empty; `secret_arn` matches `^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$`. |
| V15 | `azure` | `aws_config_connector_arn` is an ARN; `azure_regions` non-empty; `scope_type` `TENANT` with no `scope_values`, or `SUBSCRIPTION` with at least one. |
| | `connectors.*.tags` | `tags` plus connector tags plus the four mandatory tags at most 46 keys. |
| V17 | `kms_key_arn` | Key ARN or key ID (no alias, not empty), plus the inline key check in `data.tf`. |

V16 (key required when connectors are set) is retired: `kms_key_arn` is now required and
`nullable = false`, so Terraform itself rejects a null or missing key before any validation runs.
An empty key (`kms_key_arn = ""`) fails V17; the `kms_key_empty` unit test proves it. The `defaults`
unit test proves the key check and the `kms_key_arn` output are always present.

Not checked at plan: V6 (features need Security Hub V2 already on in the account when
`account.create = false`; the module cannot read that) and V18 (`connector_provider` changes force a
new connector; documented, not validated).

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ARN of the Security Hub V2 account resource when `account.create` is true, else `null`. The resource has no separate ID attribute. | No |
| `arn` | ARN of the Security Hub V2 account resource when `account.create` is true, else `null`. | No |
| `name` | Rendered base name `<application>-<environment>-<name>`. | No |
| `aggregator_arn` | ARN of the aggregator, or `null`. | No |
| `aggregation_region` | Aggregation Region read back from the aggregator, or `null`. | No |
| `feature_statuses` | Map of feature name to `feature_status`. | No |
| `automation_rule_arns` | Map of rule name to rule ARN. | No |
| `connector_arns` | Map of connector name to ARN. | No |
| `connector_ids` | Map of connector name to connector ID. | No |
| `connector_auth_urls` | Map of Jira Cloud connector name to its OAuth `auth_url`. | Yes |
| `connector_health` | Map of connector name to `health.connector_status`. | No |
| `kms_key_arn` | ARN of the caller's key (`kms_key_arn`) read back from KMS. Never null. | No |

There is no `alarm_arns`, `role_arn`, `endpoint` or `backup_plan_arn` output (no alarms, role,
endpoint or backup plan).

## Ownership and Lifecycle

- `name`, `connector_provider` and `kms_key_arn` are ForceNew on a connector. Recreation drops the
  OAuth authorization; plan connector changes with the Jira or ServiceNow administrator.
- Renaming a map key (rule or connector) recreates that object. Recreation is accepted (standard 05);
  it is recorded in `CHANGELOG.md` when a release causes it. There are no `moved` or `removed`
  blocks.
- Connectors depend on the aggregator in this Region. When the aggregator is created in the same
  apply, the module orders it before the connectors.
- Features and automation rules depend on Security Hub V2 being on. When `account.create = true`,
  the module orders the account first.

## Open Questions and Defaults Taken

The spec's open questions with the recommended default this module implements:

| OQ | Default taken |
| --- | --- |
| OQ-1 | Superseded. The spec default (key optional, required only with connectors, output null when unset) deviated from standards 03.3 and 04 and is replaced: `kms_key_arn` is required and non-null, the inline check always runs, and the `kms_key_arn` output is never null. Connector key spec `SYMMETRIC_DEFAULT`. Key policy statements K1 to K3 are taken from the AWS ticketing key policy page; K4 (Azure) is an open assumption. |
| OQ-2 | No organization variant. The provider has no `*_organization_*_v2` resource at v6.75.0. |
| OQ-3 | No "existing aggregator" input. Connectors need `aggregator.create = true` in this instance. |
| OQ-4 | Feature dependency on account enablement documented, not checked at plan. |
| OQ-5 | `criteria` and `action` follow the pinned provider schema as typed objects (see deviations). Rule order uniqueness not checked. |
| OQ-6 | `connector_auth_urls` is sensitive. |
| OQ-7 | No role or secret policy created; ServiceNow secret access is a sandbox check. |
| OQ-8 | No alarms. |

Spec deviations:
- OQ-1 is superseded by standards 03.3 and 04: `kms_key_arn` is required for every instance, with
  or without connectors (see Security & Compliance Guardrails). The spec's V16 is retired.
- `automation_rules.*.criteria` and `action` are typed objects from the pinned provider schema, not
  `any`. A `map(object({ criteria = any, action = any }))` needs every rule to have the same nested
  type, so two rules with different action blocks would fail type conversion.
- `automation_rules.*.description` stays optional, but a rendered description is sent when it is
  null, because the provider requires `description`.
- `automation_rule_arns` reads the resource's `arn` attribute. The provider docs name it `rule_arn`;
  the v6.75.0 schema has `arn` and `rule_id`, and the schema wins.
- `id` is the account resource ARN: the account resource has no `id` attribute at v6.75.0.
- V2 also requires `linked_regions` for `ALL_REGIONS_EXCEPT_SPECIFIED` (provider docs) and rejects
  `linked_regions` with `ALL_REGIONS`.
- V10 adds: valid JSON criteria, `action.type` values (`FINDING_FIELDS_UPDATE`, `EXTERNAL_INTEGRATION`
  from the provider docs) matched to their block, and a Security Hub ARN for `connector_arn`.

## Quotas and Failure Modes

| Failure | What happens | Operator action |
| --- | --- | --- |
| Connector without OAuth | `connector_health` stays `PENDING_AUTHORIZATION` | Complete the flow at the `connector_auth_urls` value. |
| Connector created without an aggregator | Rejected at plan (V3) | Set `aggregator.create = true` in the aggregation Region. |
| Key disabled or wrong type | Plan fails on the inline key check | Pass an enabled, customer managed `SYMMETRIC_DEFAULT` key from this account. |
| `kms_key_arn` null or missing | Plan fails (required input) | Pass the `arn` of a key from `security/kms`. |
| Key policy without K1 and K2 | Connector creation or token refresh fails at apply (not checked at plan) | Add the statements to the key policy. |
| Feature set while Security Hub V2 is off | Apply fails | Set `account.create = true` or enable Security Hub V2 first. |

Security Hub quotas (automation rules per Region and others) are not checked at plan; see the quotas
page above.

## Sources

Provider `hashicorp/aws` v6.75.0: `r/securityhub_account_v2`, `r/securityhub_aggregator_v2`,
`r/securityhub_feature_v2`, `r/securityhub_automation_rule_v2`, `r/securityhub_connector_v2`, and the
v6.75.0 provider schema (`terraform providers schema -json`). Spec:
`docs/superpowers/specs/aws/security-security-hub.md`.
