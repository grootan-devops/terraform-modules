# AWS Route 53 Resolver DNS Firewall Module

Blocks or reports DNS queries of your VPCs. You write rule groups and rules, and say which VPC each group filters. A
rule matches your own domains, a domain list that AWS manages, or a threat that AWS detects, such as DNS tunneling.

With only the required inputs it creates nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  groups[rule_groups] --> group["aws_route53_resolver_firewall_rule_group.this[group]"]
  groups --> list["aws_route53_resolver_firewall_domain_list.this[group/rule]"]
  groups --> rule["aws_route53_resolver_firewall_rule.this[group/rule]"]
  list -->|firewall_domain_list_id| rule
  group -->|firewall_rule_group_id| rule
  assocs[associations] --> assoc["aws_route53_resolver_firewall_rule_group_association.this[label]"]
  group -->|firewall_rule_group_id| assoc
  vpc[network/vpc] -->|vpc_id| assoc
  mode[fail_mode] --> config["aws_route53_resolver_firewall_config.this[label]"]
  vpc -->|resource_id| config
  group --> arns[rule_group_arns]
  arns -->|resource_arns| ram[security/ram]
  alarmsin[alarms] --> alarm["module.alarms"]
  alertsin[alerts] --> alert["aws_cloudwatch_event_rule.alert[label]"]
  alert -->|"aws_cloudwatch_event_target.alert[label]"| topic[Your SNS topic]
  alarm -->|alarm_actions| topic
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_route53_resolver_firewall_rule_group.this["<group>"]` | One per entry | `rule_groups` |
| `aws_route53_resolver_firewall_domain_list.this["<group>/<rule>"]` | One per rule with `domains` | `rule_groups[*].rules[*].domains` |
| `aws_route53_resolver_firewall_rule.this["<group>/<rule>"]` | One per rule | `rule_groups[*].rules` |
| `aws_route53_resolver_firewall_rule_group_association.this["<label>"]` | One per entry | `associations` |
| `aws_route53_resolver_firewall_config.this["<label>"]` | One per entry | `fail_mode` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | One alarm per threshold | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and `aws_cloudwatch_event_target.alert["<label>"]` | One per entry | `alerts` |

Names are `<application>-<environment>-<name>-<group>` for a rule group, `...-<group>-<rule>` for a rule and its domain
list, `...-<label>` for an association, and `...-dns-firewall-<label>` for an alert. AWS allows 64 characters, and the module says so at plan.

#### Choosing inputs

| You need | Use |
| --- | --- |
| To block or allow your own domains | A rule with `domains` |
| To block known bad domains | A rule with `domain_list_id` of an [AWS managed list](#aws-managed-domain-lists) |
| To catch DNS tunneling or generated domains | A rule with `threat` and `confidence`. Paid, see [Plans](#plans) |
| To filter a VPC | An entry in `associations` |
| To filter a VPC with the group of another account | `associations[*].rule_group_id`, and no `rule_groups` |
| Queries to pass when DNS Firewall does not answer | `fail_mode` with `mode = "open"` |
| Only the scope for resolved IP validation of Network Firewall | A rule group without rules, and its association |

Every field of a rule:

| Field | Meaning |
| --- | --- |
| `priority` | Order in the group, lowest first. The first match ends the check |
| `action` | `ALERT` lets the query pass and records it. `BLOCK` answers instead of the DNS server. `ALLOW` lets it pass |
| `domains` | Your list. `example.com` is that name only; `*.example.com` is every name below it; `*` is every name |
| `domain_list_id` | A list that exists. A list can be used once in a group |
| `threat`, `confidence` | `DGA`, `DICTIONARY_DGA` or `DNS_TUNNELING`, with `LOW`, `MEDIUM` or `HIGH`. No `ALLOW` |
| `block_response` | `NODATA` (default): no answer. `NXDOMAIN`: the name does not exist. `OVERRIDE`: another name |
| `block_override` | `{ domain, ttl }` for `OVERRIDE`. AWS answers with a CNAME to `domain` |
| `query_type` | Only one DNS type, such as `MX`. Without it, every type |
| `trust_redirection` | `true` checks only the first name of a CNAME or DNAME chain |

The module sends domains in lower case with a trailing dot, which is how DNS Firewall keeps them.

#### Start with ALERT, then BLOCK

A wrong `BLOCK` rule stops an application at once. So:

1. Write the rule with `action = "ALERT"`, turn on [query logs](#query-logs), and wait some days.
2. Look at what matched. Add an `ALLOW` rule with a lower priority for the domains that are good.
3. Change the action to `BLOCK`. That is the only change needed: the answer is `NODATA` unless you set another.

The module does not force this order. You can start with `BLOCK`.

#### Redirections and allow lists

A name can point to another name (CNAME, DNAME). By default DNS Firewall checks **every name in the chain** against the
rule. So an allow list of `app.example.com` plus `BLOCK` `*` also blocks the query when `app.example.com` points to a
content delivery network that is not listed. Then add those names to the allow list, or set `trust_redirection = true`
on the `ALLOW` rule. It trusts the chain only within one query: a later query for the target name is checked on its own.

#### AWS managed domain lists

Free of a charge per domain: malware, botnet command and control, the GuardDuty threat list, and the aggregate list that
has all of them. **Their IDs differ in every Region**, and neither AWS nor the provider finds them by name in Terraform,
so you pass the ID. To find it:

```bash
aws route53resolver list-firewall-domain-lists --region <region> \
  --query "FirewallDomainLists[?ManagedOwnerName].[Name,Id]" --output table
```

The IDs in the example are placeholders. To test a list, query its
[test domains](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-dns-firewall-managed-domain-lists.html).

#### When DNS Firewall does not answer

| `mode` | Effect | Good for |
| --- | --- | --- |
| `closed` (AWS default) | The query fails with `SERVFAIL`. Nothing passes unchecked, but applications stop | Security first |
| `open` | The query passes without a check. Applications go on, and a bad domain can get through | Availability first |

This is a setting of the VPC, not of a rule group. List a VPC in one call only. A VPC that you do not list is not
managed. Removing an entry sets the VPC back to `closed`, also if somebody opened it by hand before.

#### One group for many accounts

1. The network account creates the rule group and shares `rule_group_arns` with [`security/ram`](../../../security/ram/README.md).
2. Each app account calls this module with only `associations[*].rule_group_id` (and `fail_mode` if wanted).

The app account cannot change the rules and does not see the tags. It pays for its own queries. **When the owner deletes
or unshares the group, AWS removes the associations in the other accounts without a message**, and their VPCs are no
longer filtered. The group and the VPC must be in the same Region. Outside the organization, the share needs
`allow_outside_organization` and `accept_shares`.

#### Query logs

This module creates no log. Resolver query logs show each query, the VPC, the instance, the rule group, the list and the
action. [`network/route53/resolver`](../resolver/README.md) turns them on, with `logging`. It also creates or uses
resolver endpoints: today it needs at least one endpoint or one shared rule, so it cannot turn on logs alone.

#### Resolved IP validation with Network Firewall

Network Firewall can block a connection to an IP address that the VPC resolver never returned. It takes the ID of a DNS
Firewall rule group (`rule_group_ids`), and uses the answers of every VPC associated with it. A group without rules is
enough, and costs nothing. `network/network-firewall` has no input for this setting yet.
[AWS guide](https://docs.aws.amazon.com/network-firewall/latest/developerguide/route53-resolved-ip-validation.html).

#### Plans

AWS bills DNS Firewall by the kind of rule. There is no plan setting for the account: writing a rule with `threat` is the
choice of the paid tier.

| Feature | Input | Without `threat` (default) | DNS Firewall Advanced |
| --- | --- | --- | --- |
| Your domain lists | `domains` | Yes | Yes |
| AWS managed domain lists | `domain_list_id` | Yes | Yes |
| Tunneling and generated domains | `threat`, `confidence` | No | Yes |

- Without Advanced: each query from a filtered VPC, and each domain in your own lists per month. A group without rules
  costs nothing. Names found by following a CNAME are queries too.
- Advanced: an **hourly charge for each rule group with such a rule, for each VPC**, also without traffic. Put the
  threat rules in one group to pay it once per VPC.
- Back: remove the `threat` rules. Their protection stops.
- Prices: [Route 53 pricing](https://aws.amazon.com/route53/pricing/).

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Share `rule_group_arns` with `security/ram`; the other account uses `associations[*].rule_group_id` |
| Create it in another Region | One call for each Region, with a provider of that Region |
| Copy it to other Regions | Not supported by AWS: rule groups and lists are Regional. Call the module again. Managed list IDs differ |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `..._firewall_rule_group` | `name`, `tags` | Built from the name, the key and `tags` |
| `..._firewall_domain_list` | `name`, `tags` | Built from the name, the keys and `tags` |
| | `domains` | `rules[*].domains` |
| `..._firewall_rule` | `action`, `priority` | `rules[*].action`, `.priority` |
| | `firewall_domain_list_id` | `rules[*].domain_list_id`, or the list of `.domains` |
| | `firewall_domain_redirection_action` | `rules[*].trust_redirection` |
| | `q_type` | `rules[*].query_type` |
| | `dns_threat_protection`, `confidence_threshold` | `rules[*].threat`, `.confidence` |
| | `block_response` | `rules[*].block_response` |
| | `block_override_domain`, `block_override_ttl` | `rules[*].block_override` |
| | `block_override_dns_type` | Always `CNAME`, the only value AWS takes |
| `..._firewall_rule_group_association` | `vpc_id`, `priority`, `mutation_protection` | `associations[*]` |
| | `firewall_rule_group_id` | `associations[*].rule_group` or `.rule_group_id` |
| `..._firewall_config` | `resource_id`, `firewall_fail_open` | `fail_mode[*].vpc_id`, `.mode` |
| All | `region` | Not an input: the Region of the provider |

Not covered here: query logs (`network/route53/resolver`), sharing (`security/ram`) and putting a rule group into a
Route 53 Profile.

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Advanced rules for content and threat categories, such as phishing or gambling | Console or `CreateFirewallRule` with `FirewallRuleType` | |
| Rules of partners (Palo Alto Networks, Infoblox) | Console, after a subscription in AWS Marketplace | |
| Automated allow lists | Console | |
| Domains from a file in S3 | Console or `aws route53resolver import-firewall-domains` | Use your own list outside this module and pass `domain_list_id`: the module would remove imported domains |

#### What Terraform does not show

- Rules or associations that somebody added by hand.
- The fail mode of a VPC that is not in `fail_mode`.
- A shared rule group that its owner deleted: the next plan of the app account wants to create the association again,
  and that fails.

### Security & Compliance Guardrails

- **Nothing is filtered until you write it.** There are no built-in rules.
- **Fail closed** is the AWS default and stays unless you set `open`.
- **DNS Firewall checks only queries to the VPC resolver.** An instance that asks another DNS server, or uses DNS over
  HTTPS or TLS, passes it by. Block outbound ports 53 and 853 to other servers with security groups or
  `network/network-firewall`, which can also filter HTTPS names. Cached answers are not checked again.
- Wrong rules fail at plan: `ALLOW` with a threat, a confidence without a threat, the same priority twice.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | `associations[*].mutation_protection`, on by default, so that nobody takes the filter off a VPC by mistake. |
| Backup | Not applicable: the domains and rules live in the code. |
| Encryption | Not supported: DNS Firewall has no encryption setting, so there is no KMS input. |
| Encryption in transit | All calls to AWS use HTTPS. The module does not change how instances ask the resolver. |
| Logging | No log in this module. See [Query logs](#query-logs), off unless you turn them on there. |
| Alarms | Off by default: `alarms` for query counts, `alerts` for matched domains. See [Alarms](#alarms). |
| IAM | The module creates no role or policy. |
| Public access | Not applicable: nothing is exposed. |
| High availability | Regional, managed by AWS. `fail_mode` decides what happens when it does not answer. |
| Secrets | None. Domain names are stored as they are. |
| Cost | Per query and per own domain; `threat` rules per hour. See [Plans](#plans). Alarms and events are billed by CloudWatch and EventBridge. |

#### Alarms

Off by default. The metrics only count queries, so no alarm has a good default: **each one exists only with an entry in
`thresholds`**. It fires when the queries in 5 minutes reach the threshold.

| Key | Metric (`AWS/Route53Resolver`) | Counts |
| --- | --- | --- |
| `<group>_queries` | `FirewallRuleGroupQueryVolume` | Queries that match the rule group, in every VPC |
| `<group>_<rule>_matches` | `FirewallRuleQueryVolume` | Queries that match the domain list of the rule. Not for `threat` rules |
| `<association>_vpc_queries` | `FirewallRuleGroupVpcQueryVolume` | Queries of one VPC that match its group |

A good first alarm is `<group>_<rule>_matches = 1` for a malware or botnet list.

#### Alerts

AWS sends an EventBridge event for a `BLOCK` or `ALERT` match, with the domain, the VPC and the instance. Each entry of
`alerts` sends these events of the rule groups of this call to an SNS topic.

- One event for the same domain in 6 hours. It is a signal, not a count, and not an audit log: that is the query log.
- The events arrive in the account of the VPC. An app account needs its own `alerts`.
- The topic must not be FIFO. Its policy and its key must allow `events.amazonaws.com`. In the key use only
  `aws:sns:topicArn` as the condition. CloudWatch alarms need `cloudwatch.amazonaws.com` in the key. The complete example
  has all of it.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of the resources was deprecated in the provider, and DNS Firewall was on none of
the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "dns"

  rule_groups = {
    baseline = {
      rules = {
        blocked = { priority = 100, action = "ALERT", domains = ["example.com", "*.example.com"] }
      }
    }
  }

  associations = {
    app = { vpc_id = "vpc-0123456789abcdef0", rule_group = "baseline", priority = 101 }
  }
}
```

### Complete Production Example

The network account creates the rule groups, filters its own VPC and shares one group. The workload account uses it.

- `baseline` has one rule of every kind. `allowlist` blocks every name that is not allowed. `resolved-ip` has no rules.
- `hub-central` uses a group that exists already, shared by another account.
- The IDs of managed lists, of the group that exists and of the second VPC are placeholders.

These cannot be combined: `domains`, `domain_list_id` and `threat` in one rule; `rule_group` and `rule_group_id` in one
association; `block_override` without `block_response = "OVERRIDE"`; `ALLOW`, `query_type` or `trust_redirection` with
`threat`.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  managed_domain_lists = {
    aggregate = "rslvr-fdl-0123456789abcdef1"
    malware   = "rslvr-fdl-0123456789abcdef2"
    botnet    = "rslvr-fdl-0123456789abcdef3"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-alerts"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-dns-alerts" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-dns-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "hub"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.0.0.0/24", "us-east-1b" = "10.0.1.0/24" }
    }
  }
}

module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"
  tags        = { Team = "network" }

  rule_groups = {
    baseline = {
      rules = {
        company = {
          priority          = 100
          action            = "ALLOW"
          domains           = ["corp.example.com", "*.corp.example.com"]
          trust_redirection = true
        }
        malware = {
          priority       = 200
          action         = "BLOCK"
          domain_list_id = local.managed_domain_lists.malware
          block_response = "NXDOMAIN"
        }
        botnet = {
          priority       = 210
          action         = "BLOCK"
          domain_list_id = local.managed_domain_lists.botnet
        }
        aggregate = {
          priority       = 220
          action         = "ALERT"
          domain_list_id = local.managed_domain_lists.aggregate
        }
        sinkhole = {
          priority       = 300
          action         = "BLOCK"
          domains        = ["old.example.com"]
          block_response = "OVERRIDE"
          block_override = { domain = "blocked.example.com", ttl = 60 }
        }
        mail = {
          priority   = 310
          action     = "BLOCK"
          domains    = ["mail.example.com"]
          query_type = "MX"
        }
        tunneling = { priority = 400, action = "ALERT", threat = "DNS_TUNNELING", confidence = "HIGH" }
        dga       = { priority = 410, action = "ALERT", threat = "DGA", confidence = "MEDIUM" }
        words     = { priority = 420, action = "BLOCK", threat = "DICTIONARY_DGA", confidence = "HIGH" }
      }
    }

    allowlist = {
      rules = {
        aws  = { priority = 100, action = "ALLOW", domains = ["*.amazonaws.com"] }
        rest = { priority = 200, action = "BLOCK", domains = ["*"] }
      }
    }

    resolved-ip = {}
  }

  associations = {
    hub-baseline = {
      vpc_id              = module.vpc.id
      rule_group          = "baseline"
      priority            = 200
      mutation_protection = true
    }
    hub-central = {
      vpc_id        = module.vpc.id
      rule_group_id = "rslvr-frg-0123456789abcdef0"
      priority      = 101
    }
    hub-resolved-ip = {
      vpc_id     = module.vpc.id
      rule_group = "resolved-ip"
      priority   = 900
    }
    restricted = {
      vpc_id     = "vpc-0123456789abcdef1"
      rule_group = "allowlist"
      priority   = 101
    }
  }

  fail_mode = {
    hub        = { vpc_id = module.vpc.id, mode = "open" }
    restricted = { vpc_id = "vpc-0123456789abcdef1", mode = "closed" }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["allowlist_queries"]
    thresholds = {
      baseline_queries         = 10000
      allowlist_queries        = 10000
      baseline_malware_matches = 1
      baseline_botnet_matches  = 1
      allowlist_rest_matches   = 100
      hub-baseline_vpc_queries = 5000
    }
  }

  alerts = {
    blocked = {
      sns_topic_arn = module.alerts.arn
      actions       = ["BLOCK"]
    }
    every-match = {
      sns_topic_arn = module.alerts.arn
      enabled       = false
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  shares = {
    dns-firewall = {
      resource_arns = [module.dns_firewall.rule_group_arns["baseline"]]
      share_with    = ["444455556666"]
    }
  }
}

module "workload_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "app"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.1.0.0/24", "us-east-1b" = "10.1.1.0/24" }
    }
  }
}

module "workload_dns_firewall" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "dns"

  associations = {
    app = {
      vpc_id        = module.workload_vpc.id
      rule_group_id = module.dns_firewall.rule_group_ids["baseline"]
      priority      = 101
    }
  }

  fail_mode = {
    app = { vpc_id = module.workload_vpc.id }
  }

  depends_on = [module.ram]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `rule_groups` | Label to `{ rules = {} }`. A rule is `{ priority, action, domains, domain_list_id, threat, confidence, query_type, trust_redirection = false, block_response, block_override = { domain, ttl } }`. | `map(object({...}))` | `{}` | No |
| `associations` | Label to `{ vpc_id, priority, rule_group, rule_group_id, mutation_protection = true }`. `priority` 100 to 9900, unique per VPC; 101 to 9899 is safe. | `map(object({...}))` | `{}` | No |
| `fail_mode` | Label to `{ vpc_id, mode = "closed" }`. `mode` is `closed` or `open`. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, actions = ["ALERT", "BLOCK"], enabled = true }`. See [Alerts](#alerts). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `rule_group_ids` | Key of `rule_groups` to ID. For `associations[*].rule_group_id` of another call and for Network Firewall. | No |
| `rule_group_arns` | Key to ARN. For `resource_arns` of `security/ram`. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. For the policy of the SNS topic. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Domains of a list, `action`, `priority`, `block_response` | In place, within seconds |
| `domain_list_id`, `threat`, `confidence`, or a change between these and `domains` | Replaces the rule. Its domains are not filtered for a moment |
| Removing `query_type` from a rule | The provider does not send it. Remove the rule, apply, and add it again |
| Two rules or two associations that swap priorities | AWS refuses the same number twice. Go over a free number in two applies |
| `vpc_id`, `rule_group` or `rule_group_id` of an association | Replaces the association. The VPC is not filtered for a moment |
| `application`, `environment`, `name`, a key of `rule_groups` | Replaces groups, rules and lists. **Shared groups lose their associations in other accounts** |
| Removing or changing an association while `mutation_protection` is on, which is the default | Fails. First set it to `false` and apply |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `SERVFAIL` for every name | DNS Firewall does not answer and the VPC is closed | `fail_mode`, or remove the association |
| An allowed name is blocked | A name in its CNAME chain matches a `BLOCK` rule | See [Redirections and allow lists](#redirections-and-allow-lists) |
| `ConflictException` on an association | Another one has that priority in the VPC | Take a free number |
| The association of a shared group fails | The share is not there yet, or it is in another Region | Share first, then `depends_on` the share |
| A blocked name still resolves | It is cached on the instance, or the instance asks another DNS server | Wait for the TTL; block other DNS servers |

AWS [quotas](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html#limits-api-entities-resolver-dns-firewall)
for each account and Region: 5 rule groups per VPC, 100 rules per group, 1,000 rule groups, 1,000 domain lists and
100,000 domains. All but the first can be raised. The module does not check them.

### Sandbox test

`tests/sandbox` creates a VPC, a key and a topic, then every kind of rule, two associations, alarms and an alert. Then it
turns a `BLOCK` rule into `ALERT`. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_zone=<zone name>` and `-var sandbox_managed_domain_list_id=<ID of an AWS managed list in the Region>`.
- The `threat` rules are billed by the hour while the test runs.
- The KMS key stays in "Pending deletion" for 7 days. The test does not cover sharing with another account.

## AWS References

- How it works: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-dns-firewall-overview.html
- Fail open or closed: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-dns-firewall-vpc-configuration.html
- Sharing rule groups: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-dns-firewall-rule-group-sharing.html
- Metrics: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/monitoring-resolver-dns-firewall-with-cloudwatch.html
- Events: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-firewall-eventbridge-integration.html
