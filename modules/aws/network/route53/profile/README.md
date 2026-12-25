# Amazon Route 53 Profile Module

One set of DNS settings for many VPCs, also in other accounts. You put private zones, Resolver rules, DNS Firewall rule groups, interface endpoints and query logs into one profile, and each VPC gets all of them with one connection.

With only the required inputs you get an empty profile. It changes nothing until you add settings and VPCs.

**It has a high fixed price per hour, from the first profile on.** For a few VPCs, connect the settings directly: `vpcs` of [`zone`](../zone/README.md), `rules[*].vpc_ids` of [`resolver`](../resolver/README.md) and `associations` of [`dns-firewall`](../dns-firewall/README.md) cost nothing extra.

### Architecture & Managed Resources

```mermaid
flowchart LR
  zone[network/route53/zone] -->|private_zones| res["aws_route53profiles_resource_association.this[kind/label]"]
  resolver[network/route53/resolver] -->|resolver_rules, query_log_configs| res
  endpoint[network/vpc-endpoint] -->|vpc_endpoints| res
  firewall[network/route53/dns-firewall] -->|firewall_rule_groups| fw["aws_route53profiles_resource_association.firewall[label]"]
  res --> profile["aws_route53profiles_profile.this"]
  fw --> profile
  profile --> assoc["aws_route53profiles_association.this[label]"]
  vpc[network/vpc] -->|vpcs| assoc
  profile -->|arn| ram[security/ram] -->|existing_profile| other[This module in another account]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_route53profiles_profile.this` | On | `existing_profile = null` |
| `aws_route53profiles_resource_association.this["<kind>/<label>"]` | One per entry, kind is `zone`, `rule`, `endpoint` or `logs` | `private_zones`, `resolver_rules`, `vpc_endpoints`, `query_log_configs` |
| `aws_route53profiles_resource_association.firewall["<label>"]` | One per entry | `firewall_rule_groups` |
| `terraform_data.firewall_priority["<label>"]` | One per rule group | Makes the connection again for a new priority |
| `aws_route53profiles_association.this["<label>"]` | One per VPC | `vpcs` |

VPCs are connected last and removed first, so they never see half a profile.

#### Choosing inputs

| You need | Use |
| --- | --- |
| The same DNS settings in many VPCs of this account | `vpcs` |
| The same in VPCs of other accounts | `arn` in [`security/ram`](../../../security/ram/README.md), then this module there with `existing_profile` |
| One endpoint for many VPCs | `vpc_endpoints`, and a network path to it, such as [`network/transit-gateway/hub`](../../transit-gateway/hub/README.md) |
| Another DNS answer in one VPC | Give that VPC its own zone or rule. It wins over the profile |

#### Which setting wins

| Setting | Rule |
| --- | --- |
| Zones and rules | The most specific domain wins. For the same domain the setting of the VPC wins over the profile |
| DNS Firewall | Rule groups of the VPC and of the profile together, lowest `priority` first. For the same priority the one of the VPC comes first |
| Query logs | Both write: the configurations of the VPC and of the profile |

Examples: [AWS table](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/profiles.html#profiles-priority).

#### One for many, or one each?

AWS takes one fixed price per hour for all profiles that an account owns in a Region, with 100 VPC connections in it, then a small price for each more. VPCs of other accounts count for the owner of the profile. So:

- **Make profiles in one account**, mostly the network account, and share them. Each account with an own profile pays the fixed price again.
- **A second profile in the same account costs nothing extra** until 100 connections. Make one for `prod` and one for `dev`, so that a mistake reaches only one of them.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Share `arn` with `security/ram`, and call this module there with `existing_profile = { id = ... }` and its `vpcs`. By default the other account may only connect VPCs. Removing the share takes the settings from its VPCs |
| Create it in another Region | `providers = { aws = aws.<alias> }`. Rules, rule groups, endpoints, logs and VPCs must be in the same Region. Private zones are global |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| A second profile for a VPC, with `priority` | `aws route53profiles associate-profile --priority 200 ...` ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/51201)) | Use one profile for each VPC. A second one through Terraform fails |
| DNSSEC check, reverse DNS and the failure mode of DNS Firewall for all VPCs of the profile | Route 53 console, "Configuration" of the profile ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/49290)) | Set them for each VPC with `vpc_settings` of `network/route53/resolver`, and the failure mode with `network/route53/dns-firewall` |

#### What Terraform does not show

The three settings of the console above, and VPCs that other accounts connect to a shared profile.

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name` | **A new profile. All VPCs lose the settings until the new one is connected, and accounts that use the old ID must change it** |
| `existing_profile` on or off | The VPCs leave one profile and join the other |
| `priority` of a rule group | The connection is made again. **The filter is off for that moment.** |
| A label | The connection is made again, with a short gap |
| An entry added or removed | Only this one, in all VPCs at once |

### Security & Compliance Guardrails

- A profile gives no network path. It only answers names. Security groups and routes still decide who reaches what.
- **All VPCs of the profile can resolve all its zones.** Do not mix zones that some teams must not see.
- One wrong rule reaches every VPC at once. Try it in a profile for `dev` first.
- In `security/ram`, leave `permissions` empty: the other account can then connect VPCs, but not change the profile.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A destroy removes the settings from all VPCs of the call. |
| Backup | Not needed: everything is in the code. |
| Encryption | Not offered by AWS: a profile holds only references. |
| Encryption in transit | DNS inside a VPC is not encrypted. |
| Logging | `query_log_configs`. Changes of the profile are in CloudTrail. |
| Alarms | AWS documents no metric for profiles. Use the alarms of `dns-firewall` and `resolver`. |
| IAM | The module makes no role. |
| Public access | None: only VPCs that are connected use it. |
| High availability | Regional by design. |
| Secrets | None. |
| Cost | A fixed price per hour and account, see [One for many](#one-for-many-or-one-each) and the [prices](https://aws.amazon.com/route53/pricing/). |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: Route 53 Profiles is on none of the AWS lists of ending services, and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "dns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"

  application   = "platform"
  environment   = "dev"
  name          = "dns"
  private_zones = { corp = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" }
  vpcs          = { shop = "vpc-0123456789abcdef0", tools = "vpc-0123456789abcdef1" }
}
```

### Complete Production Example

A network account with a private zone, forwarding to the data centre, a DNS filter, a shared endpoint and query logs in one profile, and another account that connects its VPC. The network path to the endpoint is not part of the example.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

provider "aws" {
  alias  = "workload"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "hub_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "hub"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
  }
}

module "shop_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.1.0.0/24", "eu-west-1b" = "10.1.1.0/24" }
    }
  }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "platform"
  environment = "prod"
  name        = "internal"
  domain_name = "internal.example.com"
  type        = "private"
  main_vpc    = { id = module.hub_vpc.id }

  records = {
    wiki = { description = "Wiki for all teams", name = "wiki", type = "A", values = ["10.0.0.20"] }
  }
}

module "outbound_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-outbound"
  vpc_id      = module.hub_vpc.id

  egress = {
    dns_udp = { cidr_ipv4 = "192.168.0.0/24", protocol = "udp", from_port = 53, to_port = 53, description = "DNS to the data centre" }
    dns_tcp = { cidr_ipv4 = "192.168.0.0/24", protocol = "tcp", from_port = 53, to_port = 53, description = "Large DNS answers of the data centre" }
  }
}

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"
  encryption  = "aws_key"
  query_logs  = { create = true }

  endpoints = {
    outbound = {
      direction          = "OUTBOUND"
      subnet_ids         = module.hub_vpc.subnet_ids["private"]
      security_group_ids = [module.outbound_security_group.id]
    }
  }

  rules = {
    corp = { domain_name = "corp.example.com", endpoint = "outbound", targets = [{ ip = "192.168.0.10" }, { ip = "192.168.0.11" }] }
  }
}

module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  rule_groups = {
    baseline = {
      rules = {
        blocked = { priority = 100, action = "ALERT", domains = ["example.net", "*.example.net"] }
      }
    }
  }
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shared"
  vpc_id      = module.hub_vpc.id
  subnet_ids  = module.hub_vpc.subnet_ids["private"]

  security_group = {
    allowed_cidr_blocks = { all = "10.0.0.0/8" }
  }

  endpoints = {
    ssm = { service = "ssm" }
  }
}

module "dns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"

  application       = "platform"
  environment       = "prod"
  name              = "dns"
  tags              = { Team = "network" }
  private_zones     = { internal = module.zone.arn }
  resolver_rules    = module.resolver.rule_arns
  vpc_endpoints     = module.endpoints.arns
  query_log_configs = { all = module.resolver.query_log_config_arn }
  vpcs              = { hub = module.hub_vpc.id }

  firewall_rule_groups = {
    baseline = { arn = module.dns_firewall.rule_group_arns["baseline"], priority = 200 }
  }
}

module "share" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  shares = {
    profile = {
      resource_arns = [module.dns.arn]
      share_with    = ["444455556666"]
    }
  }
}

module "shop_dns" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"
  providers = { aws = aws.workload }

  application      = "shop"
  environment      = "prod"
  name             = "dns"
  existing_profile = { id = module.dns.id }
  vpcs             = { main = module.shop_vpc.id }

  depends_on = [module.share]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. It starts with a letter and has only letters, digits, _ and -. **A change makes a new profile: all VPCs lose its DNS settings until the new one is there.** | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change makes a new profile. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new profile. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `existing_profile` | Use a profile that exists, as { id = "rp-..." }: one that another account shares with security/ram, or one of another call. The module then makes no profile and only connects the VPCs. It can also add settings, when you own the profile or the share allows it. Null (default) makes a profile. **Changing between the two removes the VPCs from the old one.** | `object({ id = string })` | `null` | No |
| `vpcs` | VPCs that use the profile, by a label: { shop = module.vpc.id }. Up to 1,000. The settings work at once. A VPC may have only one profile through Terraform. Settings that a VPC has itself win over the same ones of the profile. | `map(string)` | `{}` | No |
| `private_zones` | Private hosted zones that all VPCs can resolve, by a label, as ARNs: { corp = module.zone.arn } of network/route53/zone. | `map(string)` | `{}` | No |
| `resolver_rules` | Resolver rules, such as forwarding to your data centre, by a label, as ARNs. rule_arns of network/route53/resolver fits directly. | `map(string)` | `{}` | No |
| `firewall_rule_groups` | DNS Firewall rule groups that filter the queries, by a label: arn, from rule_group_arns of network/route53/dns-firewall, and priority from 100 to 9900, lowest first. At most 5. **A new priority takes the filter away for a moment**, because the provider cannot change it. | `map(object({...}))` | `{}` | No |
| `vpc_endpoints` | Interface endpoints that all VPCs find by their private DNS name, by a label, as ARNs. arns of network/vpc-endpoint fits, when it has only interface endpoints. The VPCs also need a network path to the endpoint, such as network/transit-gateway/hub. | `map(string)` | `{}` | No |
| `query_log_configs` | Resolver query log configurations that log the queries of all VPCs, by a label, as ARNs: { all = module.resolver.query_log_config_arn } of network/route53/resolver. At most 2. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the profile, rp-..., for existing_profile.id of another call or account. Ready when all settings are in it. | No |
| `arn` | ARN of the profile. Share it with resource_arns of security/ram. Null with existing_profile. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| `ValidationException` when a VPC is connected | The VPC already has a profile, maybe from another account | Remove that one first |
| The first apply in the other account does not find the profile | The share is not accepted or not ready | Accept it with `security/ram`, and add `depends_on` as in the example |
| `null value` in `private_zones` | The zone was called with `existing_zone` and has no `arn` output | Use `arn` of the call that made the zone |
| An endpoint ARN is refused by AWS | It is not an interface endpoint | Pass only the interface ones |
| The name of a private zone is not found | The VPC has DNS support or DNS host names off | Turn both on. `network/vpc` has them on |

[Quotas](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html#limits-api-entities-route53-profiles): 5 profiles in an account and Region, 1,000 VPCs, 1,000 rules and 5,000 zones in a profile (all can be raised). Fixed: 5 rule groups and 2 query log configurations in a profile.

### Sandbox test

`tests/sandbox` makes a VPC, a private zone, a rule group and query logs, puts them into a profile, connects the VPC and changes the priority. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `sandbox_zone` with `-var sandbox_zone=<zone>`.
- **The profile costs its price per hour while the test runs.**
- It does not test endpoints, rules, sharing or real DNS answers.

## AWS References

- What it is, and which setting wins: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/profiles.html
- Sharing: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/sharing-profiles.html
- Settings of the console: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/values-for-profile-configuration.html
