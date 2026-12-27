# AWS Resource Explorer Module

Finds your AWS resources by name, type or tag, like a search engine: in one Region, in all Regions, or in all accounts of the
organization. With only the required inputs it makes the resources of one Region searchable.

**Do you need it?** Since October 2025 AWS turns on a simple search by itself when somebody searches for the first time. Use this
module for more: all Regions in one place, all accounts, or saved searches.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account, or once for the organization |
| Price while idle | None |

## Connects to

Nothing: it takes no output of another module.

## Used by

No other module takes an output of this one yet.

## Values by environment

It finds the resources of every environment. A saved search in `views` with `tag:Environment=prod` shows one of them.

## Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph here[Region of the provider]
    index["aws_resourceexplorer2_index.this[0]"] --> view["aws_resourceexplorer2_view.this[label]"]
  end
  subgraph others[other_regions]
    local["aws_resourceexplorer2_index.other_region[Region]"]
  end
  local -->|copies, when index_type is AGGREGATOR| index
  view -->|view_arns| ram[security/ram] --> accounts[Other accounts]
  people[People] -->|search| view
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_resourceexplorer2_index.this[0]` | By default | `index_type` |
| `aws_resourceexplorer2_index.other_region["<Region>"]` | One per Region | `other_regions` |
| `aws_resourceexplorer2_view.this["<label>"]` | One per entry | `views` |
| `terraform_data.scope["<label>"]` | One per entry. It makes a new view when `scope` changes, because AWS cannot change it. Nothing in AWS | `views[*].scope` |

A view is named `<application>-<environment>-<name>-<label>`.

### Choosing inputs

| You need | Use |
| --- | --- |
| Search in one Region | Nothing more: that is the default |
| Search in all Regions, from one place | `index_type = "AGGREGATOR"` and the others in `other_regions` |
| Search in all accounts | A view with `scope`, see below |
| A saved search | `views` with `filter` |
| A view for a Region that has an index already | `index_type = null` |

`filter` uses the [search language of AWS](https://docs.aws.amazon.com/resource-explorer/latest/userguide/using-search-query-syntax.html):

| Finds | `filter` |
| --- | --- |
| Servers | `service:ec2 resourcetype:ec2:instance` |
| Everything of production | `tag:Environment=prod` |
| Everything without the tag `Application` | `-tag.key:Application` |
| Everything in one Region | `region:eu-west-1` |

**All accounts of the organization** need four things:

1. `resource-explorer-2.amazonaws.com` in `trusted_services` of the `organization` module.
2. An index in every account, with the `AGGREGATOR` in **the same Region** everywhere: one call of this module for each account.
3. A view with `scope`, in the management account or the delegated administrator.
4. That view shared with `security/ram`, as in the [complete example](examples/main.tf).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | A view with `scope`, shared with `security/ram`. People there also need `resource-explorer-2:Search` and `GetView` in IAM |
| Create it in another Region | `other_regions`. It needs no other provider |
| Copy it to other Regions | `index_type = "AGGREGATOR"` collects the other Regions here. The other way round is not possible |

### Argument coverage

Every argument of the two resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_resourceexplorer2_index` | `type` | `index_type`. Always `LOCAL` in `other_regions` |
| | `region` | `other_regions` |
| `aws_resourceexplorer2_view` | `name` | Built from the name and the label |
| | `filters`, `included_property`, `scope`, `default_view` | `filter`, `include_tags`, `scope`, `default` in `views` |
| Both | `tags` | `tags` |
| `aws_resourceexplorer2_index` | `timeouts` | Not an input: the defaults are enough |

### What Terraform does not show

- Indexes and views that AWS created by itself when somebody searched.
- How much is indexed already. A new index needs about two hours, sometimes longer, so the first searches may miss resources.

## Security & Compliance Guardrails

- **Who can use a view sees names, ARNs and tags of everything in it**, also without rights for the resources. Give
  `resource-explorer-2:Search` only for the ARN of a view.
- Tags can be left out with `include_tags = false`. A `filter` with `tag:`, `tag.key:` or `tag.value:` then fails at plan.
- A view with `scope` shows the resources of other accounts. Share it only with accounts that may see them.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | AWS encrypts the index with its own key. There is no KMS setting. |
| Deletion protection | AWS has no such switch. An index can be built again. |
| Backup | Not applicable: AWS builds the index again from your resources. |
| High availability | Managed by AWS in the Region. |
| Logging | The module creates no log group. CloudTrail records the calls, also searches. |
| Alarms | None. Resource Explorer publishes no CloudWatch metric. |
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
the resources was deprecated in the provider, the module used none of their deprecated arguments, and Resource Explorer
was on none of the AWS maintenance, sunset or shutdown lists.

Resource Explorer is free.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

The account in the example is the delegated administrator of the organization. It searches all Regions and all accounts, and
shares that view. The second call prepares one more account. All IDs are placeholders.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `-`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `index_type` | `LOCAL`, `AGGREGATOR`, or `null` for no index. | `string` | `"LOCAL"` | No |
| `other_regions` | More Regions that get a `LOCAL` index. | `set(string)` | `[]` | No |
| `views` | Label to `{ filter = null, include_tags = true, scope = null, default = false }`. At most 10. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `index_arn` | ARN of the index in this Region, or null. | No |
| `other_index_arns` | Region to the ARN of its index. | No |
| `view_arns` | Label to ARN. Used by `security/ram`, IAM policies and searches. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `index_type` | In place. **After an `AGGREGATOR` becomes `LOCAL`, AWS allows a new one only 24 hours later** |
| A label of `views`, or a part of the name | Replaces the view, with a new ARN. Share it again |
| `scope`, also taking it out | Replaces the view, with a new ARN. Share it again |
| Removing a Region from `other_regions` | Its resources disappear from the search |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ConflictException` for an index | AWS or somebody created one already | Import it: `terraform import 'module.search.aws_resourceexplorer2_index.this[0]' <ARN>` |
| A second `AGGREGATOR` is refused | The account has one in another Region, or changed one to `LOCAL` in the last 24 hours | Use that Region, or wait |
| A view with `scope` is refused | Not the management account or delegated administrator, or trusted access is off | See [Choosing inputs](#choosing-inputs) |
| An account is missing in the search | It has no index, or its `AGGREGATOR` is in another Region | Call the module there with the same Region |
| Somebody finds nothing | No rights for the view | Allow `resource-explorer-2:Search` and `GetView` |
| The Region has no default view after `default` moved to another view | Terraform changes both views at once, and the old one may come last | Apply once more |

### Sandbox test

`tests/sandbox` creates a local index, then two views with a filter. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use a Region without an index.** If somebody ever searched there, AWS has created one: delete it first.
- It costs nothing and leaves nothing behind. It does not test the `AGGREGATOR`, because AWS then blocks a new one for 24 hours.

## AWS References

- Immediate search: <https://docs.aws.amazon.com/resource-explorer/latest/userguide/manage-immediate-resource-discovery-experience.html>
- All Regions: <https://docs.aws.amazon.com/resource-explorer/latest/userguide/manage-aggregator-region.html>
- All accounts: <https://docs.aws.amazon.com/resource-explorer/latest/userguide/manage-service-multi-account.html>
- Quotas: <https://docs.aws.amazon.com/resource-explorer/latest/userguide/quotas.html>
