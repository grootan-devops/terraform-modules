# AWS Inspector Module

Turns on Amazon Inspector, which looks for known vulnerabilities in EC2 instances, container images and Lambda
functions. With only the required inputs it scans this account, in this Region. It can also scan the other accounts of
the organization, save filters or hide findings that you accept, and check servers against the CIS Benchmarks.

It uses only `aws_inspector2_*`. The older Inspector Classic (`aws_inspector_*`) is not used.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region, best for the whole organization from one account |
| Price while idle | None. You pay for each server, image and function that it scans, and for each server in each run of `cis_scans` |

## Connects to

Nothing: it takes no output of another module.

## Used by

No other module takes an output of this one yet.

## Values by environment

It scans every environment of the account. To leave out servers or functions of dev, tag them with `InspectorEc2Exclusion` or `InspectorExclusion`. Better scan them all: dev finds a weak spot first.

## Architecture & Managed Resources

```mermaid
flowchart LR
  types[scan_types] --> own["aws_inspector2_enabler.this"]
  membersin[members] --> assoc["aws_inspector2_member_association.this[account]"]
  own -->|first| assoc
  assoc -->|account_ids| menabler["aws_inspector2_enabler.member[account]"]
  newin[new_account_scan_types] --> orgconf[aws_inspector2_organization_configuration.this]
  adminin[delegated_admin_account_id] --> admin[aws_inspector2_delegated_admin_account.this]
  filtersin[filters] --> filter["aws_inspector2_filter.this[label]"]
  cisin[cis_scans] --> cis["aws_cloudcontrolapi_resource.cis_scan[label]"]
  own -->|first| cis
  cis --> results[CIS scan results]
  own --> findings[Findings]
  menabler --> findings
  findings --> hub[security/security-hub]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_inspector2_enabler.this[0]` | By default | `scan_types` |
| `aws_inspector2_delegated_admin_account.this[0]` | When asked | `delegated_admin_account_id` |
| `aws_inspector2_member_association.this["<account>"]` | One per `members` entry | `members` |
| `aws_inspector2_enabler.member["<account>"]` | One per `members` entry that has scan types | `members` |
| `aws_inspector2_organization_configuration.this[0]` | When asked | `new_account_scan_types` |
| `aws_inspector2_filter.this["<label>"]` | One per `filters` entry | `filters` |
| `aws_cloudcontrolapi_resource.cis_scan["<label>"]`, which is an `AWS::InspectorV2::CisScanConfiguration` | One per `cis_scans` entry. **Paid** | `cis_scans` |
| `terraform_data.cis_scan["<label>"]` | One per `cis_scans` entry. Nothing in AWS: it makes Terraform replace a scan when a list changes | `cis_scans` |

A filter or CIS scan is named `<application>-<environment>-<name>-<label>`. The module turns scanning on in this account before it
adds members and filters, and takes them away in the opposite order, because Inspector deletes the filters of an account
when its last scan type goes off.

### Choosing inputs

| You need | Use |
| --- | --- |
| To scan this account only | Nothing more: that is the default |
| To name the security account for the organization | In the management account: `delegated_admin_account_id`, with `scan_types = []` |
| To scan accounts that exist already | In the security account: `members` |
| To scan accounts that join later | In the security account: `new_account_scan_types` |
| To force scanning, so that no account can turn it off | An `INSPECTOR_POLICY` in the `organization` module, see [below](#force-scanning-with-an-organization-policy) |
| A saved view of findings | `filters` |
| To know if the settings of your servers are safe, for example for an audit | `cis_scans` |
| To hide findings that you accept | `filters` with `suppress = true` and a `reason` |

`LAMBDA_CODE` needs `LAMBDA`. Do not use `members` or `new_account_scan_types` for a scan type that an organization
policy sets: AWS refuses the call.

### Filter fields

`match` maps a field to a list of rules. Rules of one field are combined with OR, fields with AND.

| Rule | Fields |
| --- | --- |
| `{ value, comparison = "EQUALS" }`, or `PREFIX`, `NOT_EQUALS` | `aws_account_id`, `code_repository_project_name`, `code_repository_provider_type`, `code_vulnerability_detector_name`, `code_vulnerability_detector_tags`, `code_vulnerability_file_path`, `component_id`, `component_type`, `ec2_instance_image_id`, `ec2_instance_subnet_id`, `ec2_instance_vpc_id`, `ecr_image_architecture`, `ecr_image_hash`, `ecr_image_registry`, `ecr_image_repository_name`, `ecr_image_tags`, `exploit_available`, `finding_arn`, `finding_status`, `finding_type`, `fix_available`, `lambda_function_execution_role_arn`, `lambda_function_layers`, `lambda_function_name`, `lambda_function_runtime`, `network_protocol`, `related_vulnerabilities`, `resource_id`, `resource_type`, `severity`, `title`, `vendor_severity`, `vulnerability_id`, `vulnerability_source` |
| `{ min, max }` | `ecr_image_in_use_count`, `epss_score`, `inspector_score`, `port_range` |
| `{ start, end }`, one or both, such as `2026-01-31T00:00:00Z` | `ecr_image_last_in_use_at`, `ecr_image_pushed_at`, `first_observed_at`, `lambda_function_last_modified_at`, `last_observed_at`, `updated_at` |
| `{ key, value }` | `resource_tags` |

`packages` matches vulnerable packages: `name`, `version`, `release`, `epoch`, `architecture`, `file_path`,
`source_lambda_layer_arn` and `source_layer_hash`. Each one that you set must be equal.

### CIS scans

A CIS scan compares the settings of an operating system with the [CIS Benchmarks](https://docs.aws.amazon.com/inspector/latest/user/scanning-cis.html), such as password rules
and open services. It is another thing than the scan for vulnerabilities, which `scan_types` turns on.

- **It costs money for each server and each run**, and the free trial does not cover it: [prices](https://aws.amazon.com/inspector/pricing/). Begin with one tag and `every = "month"`.
- `instance_tags` chooses the servers by their tags. If values of several keys must all match or only one of them is not in the AWS docs, so try it with one key first.
- **A server is scanned only when** it is managed by Systems Manager, has the policies `AmazonSSMManagedInstanceCore` and `AmazonInspector2ManagedCisPolicy` on its
  role, and `EC2` scanning is on in its account, with `scan_types`, `members` or an organization policy. The module cannot see any of this: a server that lacks something is missing in the results.
- A private server needs VPC endpoints for `inspector2`, `s3`, `ssm` and `ssmmessages`.
- [Amazon Linux 2023, RHEL, Rocky Linux, SUSE, Ubuntu and Windows Server](https://docs.aws.amazon.com/inspector/latest/user/supported.html#supported-os-cis) work. The benchmarks are made for x86: on ARM some checks give no result.
- Level 1 has basic settings that seldom disturb an app. Level 2 has all of level 1 and strict ones for sensitive systems.
- `accounts`: a normal account can scan only itself (`SELF`). The administrator account can also take `ALL_ACCOUNTS` or IDs. Such a scan belongs to the organization, and AWS allows no tags on it, so the module sets none.
- With `every = "month"` AWS takes a weekday, not a date. In which week it runs is not in the AWS docs.
- Results stay for 90 days in the console under **On-demand scans**. They are not findings: Security Hub, `filters` and `alerts` do not see them.
- AWS allows 500 scan configurations. A scan that runs only once is not covered: start it in the console.

The provider has no resource for it, so the module uses Cloud Control. The role that runs Terraform needs `inspector2:` `CreateCisScanConfiguration`, `ListCisScanConfigurations`,
`UpdateCisScanConfiguration`, `DeleteCisScanConfiguration`, `TagResource`, `UntagResource` and `ListTagsForResource`, and `cloudformation:` `CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`,
`GetResourceRequestStatus` and `DescribeType`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call in the security account covers the others with `members` and `new_account_scan_types`. Without an organization, one call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | The delegated administrator sees the findings of all members. The management account names it with `delegated_admin_account_id` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. That includes naming the administrator |
| Copy it to other Regions | Not supported by AWS. To see findings of all Regions together, use `aggregation` of `security/security-hub` |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_inspector2_enabler` | `account_ids` | This account, or the keys of `members` |
| | `resource_types` | `scan_types`, or the values of `members` |
| `aws_inspector2_delegated_admin_account` | `account_id` | `delegated_admin_account_id` |
| `aws_inspector2_member_association` | `account_id` | The keys of `members` |
| `aws_inspector2_organization_configuration` | `auto_enable` | `new_account_scan_types` |
| `aws_inspector2_filter` | `name`, `tags` | Built from the name, the label and `tags` |
| | `action` | `filters[*].suppress` |
| | `description`, `reason` | Same name in `filters` |
| | `filter_criteria` | `filters[*].match` and `.packages` |
| `aws_cloudcontrolapi_resource` | `type_name`, `desired_state` | `cis_scans` |
| | `role_arn`, `schema`, `type_version_id` | Not an input: the role that runs Terraform makes the scan, with the current version of the type |
| All | `region`, `timeouts` | Not an input: the provider's Region and the defaults |

### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| EC2 scan mode, and how long ECR images are scanned again | `aws inspector2 update-configuration` | The defaults are fine to start with |
| Extra paths for EC2 deep inspection | `aws inspector2 update-ec2-deep-inspection-configuration` | |
| Connection to GitHub or GitLab for code scanning | Console, or `aws inspector2 create-code-security-integration` | Needed before `CODE_REPOSITORY` finds anything |
| Scanning of machine images (AMIs) | `ami_scanning` in an `INSPECTOR_POLICY` | |
| Your own KMS key for code findings | `aws inspector2 update-encryption-key` | |
| Filter fields for other clouds (`cloud*` in the API) | `aws inspector2 create-filter` | |

### What Terraform does not show

- Scanning that another account, the console or an organization policy turned on is not in the plan.
- A CIS scan that somebody changed by hand. Cloud Control does not compare it with your code.
- The module does not know whether an instance is really scanned. An EC2 instance without the SSM agent may be missing:
  look at "Account management" and "Resources coverage" in the console.

## Security & Compliance Guardrails

- **Hiding needs a reason.** `suppress = true` without `reason` fails at plan.
- Nothing here is secret, and the module creates no role. Inspector uses its own service-linked role.
- **It costs money.** AWS charges for each scanned resource. `LAMBDA_CODE` and `cis_scans` cost extra and are off by default.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not possible with the provider: findings are encrypted with a key that AWS owns. There is no KMS input. |
| Deletion protection | Inspector has no such switch. See [Lifecycle](#lifecycle-and-recreation). |
| Backup | Not supported. Applying again turns scanning on, and the next scan finds the open problems again. |
| High availability | Inspector is Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | None. Inspector publishes no CloudWatch metric. To get a message, use `alerts` of `security/security-hub`, which also gets the findings of Inspector. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each scan. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and Amazon Inspector was on none of the AWS maintenance,
sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

The management account names the security account, and the security account scans everybody. All IDs are placeholders.

`depends_on` is needed here: AWS accepts members only after the administrator is named.

### Force scanning with an organization policy

This replaces `members` and `new_account_scan_types`. New accounts get it by themselves, and nobody can turn it off.
Add it to your `organization` module call, and keep `delegated_admin_account_id` in this module:

```hcl
trusted_services = ["inspector2.amazonaws.com"]

policies = {
  inspector = {
    type = "INSPECTOR_POLICY"
    root = true
    json = jsonencode({
      inspector = {
        enablement = {
          ec2_scanning = {
            enable_in_regions  = { "@@assign" = ["us-east-1", "eu-west-1"] }
            disable_in_regions = { "@@assign" = [] }
          }
        }
      }
    })
  }
}
```

### Send findings to Security Hub

There is nothing to connect. When Inspector and `security/security-hub` are both on in an account and Region, findings
go there by themselves.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `delegated_admin_account_id` | Account that manages Inspector for the organization. Only in a call for the management account. | `string` | `null` | No |
| `scan_types` | What to scan in this account: `EC2`, `ECR`, `LAMBDA`, `LAMBDA_CODE`, `CODE_REPOSITORY`. | `set(string)` | `["EC2", "ECR", "LAMBDA"]` | No |
| `members` | Account ID to scan types. Only in the delegated administrator account. | `map(set(string))` | `{}` | No |
| `new_account_scan_types` | Scan types for accounts that join later. `[]` turns it off, `null` leaves it alone. | `set(string)` | `null` | No |
| `cis_scans` | Label to `{ instance_tags, level = 1, every = "week", on_weekdays, time = "03:00", time_zone = "UTC", accounts = ["SELF"] }`. **Paid.** See [CIS scans](#cis-scans). | `map(object({...}))` | `{}` | No |
| `filters` | Label to `{ description = null, reason = null, suppress = false, match = {}, packages = [] }`. See [Filter fields](#filter-fields). | `map(object({...}))` | `{}` | No |

`application`, `environment` and `name` together with a filter label have at most 64 characters.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `filter_arns` | Label to ARN of each filter. | No |

There is no `id` or `arn` output: turning Inspector on creates nothing that has one.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `scan_types`, the scan types of a member | In place |
| `scan_types = []`, or destroying the module | Turns Inspector off. **AWS deletes the findings and filters of the account.** |
| Removing a member | Stops its scanning and takes it out of the organization's Inspector |
| `application`, `environment`, `name`, a filter label | Replaces the filters |
| `accounts`, `instance_tags` or `on_weekdays` of a CIS scan, or its label | Makes the scan again. If its old results stay visible is not confirmed |
| Other fields of a CIS scan, `tags` | In place |
| `delegated_admin_account_id` | Replaces the administrator. The members must be added again. |
| `new_account_scan_types` back to `null` | Turns scanning off for new accounts. Existing ones do not change. |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `AccessDeniedException` for a member | This account is not the delegated administrator in this Region | Name it first, in the same Region |
| An error that the resource is managed by a policy | An `INSPECTOR_POLICY` sets this scan type | Remove it from `members` and `new_account_scan_types` |
| `Invalid for_each argument` | The IDs in `members` come from accounts created in the same apply | Create the accounts first, or write the IDs |
| The administrator cannot be removed | It still has members | Remove the members first |

### Sandbox test

`tests/sandbox` turns on real EC2 scanning, creates two filters and CIS scans with each kind of schedule, and changes one of them. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Use an account where Inspector is off. At the end the test turns Inspector off, and AWS deletes the findings.
- It costs very little and works in any Region with Inspector.
- The CIS scans look for the tag `inspector-sbx`. **Have no server with this tag**, then they cost nothing. So the test does not show that a server is found and checked.
- It does not test members or the administrator, which need an organization.

## AWS References

- Several accounts: <https://docs.aws.amazon.com/inspector/latest/user/managing-multiple-accounts.html>
- Suppression rules: <https://docs.aws.amazon.com/inspector/latest/user/findings-managing-supression-rules.html>
- Inspector policies: <https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_inspector.html>
