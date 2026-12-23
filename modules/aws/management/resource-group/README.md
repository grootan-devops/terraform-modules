# AWS Resource Group Module

Gives a name to a set of resources, such as "everything of the orders app in production". You see them on one page in the console,
and services such as Systems Manager can work on the whole group, for example to patch all its servers.

**It is only a list, not a container like a resource group in Azure.** Resources can be in many groups or in none, and deleting a
group deletes no resource. With only the required inputs the module creates nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  tags[match_tags, resource_types] -->|query| group["aws_resourcegroups_group.this[label]"]
  config[configuration] --> group
  arns[resource_arns] --> member["aws_resourcegroups_resource.this[label/resource]"] --> group
  group -->|group_names| ssm[Systems Manager and others]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_resourcegroups_group.this["<label>"]` | One per entry | `groups` |
| `aws_resourcegroups_resource.this["<label>/<resource>"]` | One per resource | `groups[*].resource_arns` |

A group is named `<application>-<environment>-<name>-<label>`.

#### Choosing inputs

| You need | Set in an entry of `groups` |
| --- | --- |
| All resources of an app | `match_tags = { Application = ["orders"], Environment = ["prod"] }`. The modules of this repository set these tags |
| Resources of several apps | More values: `Application = ["orders", "payments"]` |
| Everything that has a tag, with any value | An empty list: `Patch = []` |
| Only some types | `resource_types = ["AWS::EC2::Instance"]` |
| A group that an AWS service uses, such as Dedicated Hosts for licenses | `configuration` instead of `match_tags`, and `resource_arns` for what is in it |

- A resource must have **every** tag of `match_tags`, with **one** of its values.
- New resources with the tags join by themselves.
- To **search** for resources use `management/resource-explorer`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Groups with `match_tags`: not supported by AWS. Host groups can be shared with `security/ram` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. A group sees only its own Region |
| Copy it to other Regions | Not supported by AWS. Call the module for each Region with the same inputs |

#### Argument coverage

Every argument of the two resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_resourcegroups_group` | `name`, `tags` | Built from the name, the label and `tags` |
| | `description` | `groups[*].description` |
| | `resource_query` | `groups[*].match_tags` and `.resource_types` |
| | `configuration` | `groups[*].configuration` |
| `aws_resourcegroups_resource` | `group_arn`, `resource_arn` | `groups[*].resource_arns` |
| Both | `region`, `timeouts` | Not an input: the Region of the provider and the defaults |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| A group of everything in a CloudFormation stack | Console or `aws resource-groups create-group` with `CLOUDFORMATION_STACK_1_0` |
| Criticality, owner and display name | Console or `aws resource-groups update-group` |

Not covered: messages when a group changes ("group lifecycle events"). AWS closed that feature to new customers.

#### What Terraform does not show

- Which resources are in a group with `match_tags`. Look in the console, or use
  `aws resource-groups list-group-resources --group <name>`.

### Security & Compliance Guardrails

- A group gives nobody access to the resources in it.
- **Whoever may change tags decides what is in a group.** Remember that before you patch or stop a whole group.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not applicable: a group stores no data of yours. |
| Deletion protection | Only for host groups: `deletion-protection = ["UNLESS_EMPTY"]` in `configuration`. Other groups can be made again. |
| Backup | Not applicable: the code is the only copy that is needed. |
| High availability | Managed by AWS in the Region. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | None. Resource Groups publishes no CloudWatch metric. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, the module used none of their deprecated arguments, and Resource Groups
itself was on none of the AWS maintenance, sunset or shutdown lists. Only its group lifecycle events are closed to
new customers.

Resource groups are free.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

module "groups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"

  groups = {
    all = { match_tags = { Application = ["orders"], Environment = ["prod"] } }
  }
}
```

### Complete Production Example

All resources of an app, its servers with a weekly time for patches, and a group of Dedicated Hosts. All IDs are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "groups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"
  tags        = { Team = "orders" }

  groups = {
    all = {
      description = "Everything of the orders app"
      match_tags  = { Application = ["orders"], Environment = ["prod"] }
    }

    servers = {
      description    = "Servers to patch"
      match_tags     = { Application = ["orders", "payments"], Patch = [] }
      resource_types = ["AWS::EC2::Instance"]
    }

    dedicated-hosts = {
      description = "Hosts for licenses that need them"

      configuration = {
        "AWS::EC2::HostManagement" = {
          allowed-host-families                = ["m7i"]
          any-host-based-license-configuration = ["true"]
          auto-allocate-host                   = ["true"]
          auto-release-host                    = ["true"]
        }

        "AWS::ResourceGroups::Generic" = {
          allowed-resource-types = ["AWS::EC2::Host"]
          deletion-protection    = ["UNLESS_EMPTY"]
        }
      }

      resource_arns = { first = "arn:aws:ec2:us-east-1:111122223333:dedicated-host/h-0123456789abcdef0" }
    }
  }
}

resource "aws_ssm_maintenance_window" "sunday" {
  name     = "orders-prod-patch"
  schedule = "cron(0 3 ? * SUN *)"
  duration = 3
  cutoff   = 1
}

resource "aws_ssm_maintenance_window_target" "servers" {
  window_id     = aws_ssm_maintenance_window.sunday.id
  name          = "orders-servers"
  resource_type = "RESOURCE_GROUP"

  targets {
    key    = "resource-groups:Name"
    values = [module.groups.group_names["servers"]]
  }
}

output "group_arns" {
  description = "ARN of each group."
  value       = module.groups.group_arns
}
```

`auto-allocate-host` starts Dedicated Hosts by itself, and **AWS charges for each one**.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `groups` | Label to `{ description = null, match_tags = {}, resource_types = ["AWS::AllSupported"], configuration = {}, resource_arns = {} }`. `match_tags` is a tag to its values, `configuration` a type to parameters to values. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `group_arns` | Label to ARN. | No |
| `group_names` | Label to name. Used by Systems Manager and other services. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| A label, or a part of the name | Replaces the group. The resources in it stay |
| Everything else | In place |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The group is empty | A tag or value is written differently, or the resources are in another Region | Compare with the tags in the console |
| AWS refuses `configuration` | A parameter is missing, or the second type is needed | See the AWS page on service configurations below |
| A host group cannot be deleted | Hosts are still in it | Release them first |

### Sandbox test

`tests/sandbox` creates two groups by tags and an empty host group. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs nothing, leaves nothing behind and works in any Region.
- It does not test `resource_arns`, which need a Dedicated Host.

## AWS References

- Resource groups: https://docs.aws.amazon.com/ARG/latest/userguide/resource-groups.html
- Service configurations: https://docs.aws.amazon.com/ARG/latest/userguide/about-slg-types.html
