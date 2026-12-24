# AWS Route 53 Resolver Module

Connects the DNS of your VPCs with the DNS of your data centre: endpoints, forwarding rules, DNS query logs and DNS settings of a VPC. Each part
works alone, so a VPC can have query logs without a paid endpoint.

With only the required inputs it creates nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  dc[Data centre DNS] -->|asks endpoint_ip_addresses| inb["endpoint INBOUND"]
  vpc[network/vpc] -->|subnet_ids| inb
  vpc -->|subnet_ids| outb["endpoint OUTBOUND"]
  sg[network/security-group] -->|security_group_ids| inb
  sg --> outb
  inb --> zone[Private zone, network/route53/zone]
  rules[rules] --> rule["aws_route53_resolver_rule.this[key]"]
  rule -->|endpoint| outb
  outb -->|targets| dc
  rule -->|vpc_ids| vpc
  rule -->|rule_arns| ram[security/ram]
  ram -->|shared_rules| other[VPCs of other accounts]
  vpc --> logs["aws_route53_resolver_query_log_config.this"]
  logs --> group[Log group, bucket or Firehose]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_route53_resolver_endpoint.this["<key>"]` | One per entry | `endpoints` |
| `aws_route53_resolver_rule.this["<key>"]` | One per entry | `rules` |
| `aws_route53_resolver_rule_association.this["<rule>/<vpc>"]` | One per VPC | `rules[*].vpc_ids`, `shared_rules[*].vpc_ids` |
| `aws_route53_resolver_dnssec_config.this`, `aws_route53_resolver_config.this` | One per VPC | `vpc_settings` |
| `aws_route53_resolver_query_log_config.this` | Off | `query_logs.create` |
| `aws_route53_resolver_query_log_config_association.this["<key>/<vpc>"]` | One per VPC | `query_logs.vpc_ids`, `shared_query_logs` |
| Log group, by [`log-group`](../../../observability/cloudwatch/log-group/README.md) | With `query_logs`, not with `destination` | `query_logs` |
| Alarms, by [`alarm`](../../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |

DNS Firewall is its own module: [`network/route53/dns-firewall`](../dns-firewall/README.md).

#### Choosing inputs

| You need | Use |
| --- | --- |
| Your data centre finds names of a private zone | An endpoint with `INBOUND` in a VPC of that zone |
| Your data centre hands over a whole subdomain with NS records | An endpoint with `INBOUND_DELEGATION` |
| Your VPCs find names of your data centre | An endpoint with `OUTBOUND`, and a rule |
| A subdomain stays in AWS, although the domain goes to the data centre | A rule with `type = "SYSTEM"` |
| Other VPCs and accounts use the same rules | `vpc_ids`, and `security/ram` with `shared_rules` |
| To see every DNS query | `query_logs` |
| VPCs refuse false answers for signed domains | `vpc_settings` with `dnssec_validation = true` |

#### Connect it with your networks

- **Endpoint:** `subnet_ids = module.vpc.subnet_ids["private"]` in at least two zones, and `security_group_ids` from `network/security-group`. An inbound group
  needs UDP and TCP 53 from your data centre, an outbound group UDP and TCP 53 to your DNS servers. DoH needs TCP 443.
- **Route:** the data centre needs a way to the VPC: `network/vpn`, `network/transit-gateway/hub` or Direct Connect.
- **Private zone:** an inbound endpoint answers for every private zone that is joined to its VPC. Join the zone with `main_vpc` or `vpcs` of
  [`network/route53/zone`](../zone/README.md).
- **Other VPCs need no endpoint.** Give them the rule with `vpc_ids`; the queries go through the VPC of the endpoint, without a network connection.
- **No loops:** never forward a domain to a server that forwards it back to your inbound endpoint.
- A rule wins over a private zone with the same name.

#### One for many, or one each?

**One pair of endpoints serves all VPCs and accounts in a Region.** Each address is paid by the hour, also without queries. Make them once in the network
account and share the rules. Make a second pair only for networks that must never meet.

#### Protocols

`Do53` is plain DNS, and the default because most DNS servers speak only that. The queries travel inside your VPN or line. `DoH` encrypts them; the other side must
speak it. To change an inbound endpoint, first allow both, move your servers, then remove `Do53`. AWS refuses a direct change.

#### Query logs

- They hold each query, the VPC, the server that asked and the answer. That can show what people do, so say who may read them.
- `destination = { arn }` writes to a bucket, a Firehose stream or a log group of yours. For many queries AWS recommends a bucket.
- One configuration can log VPCs of many accounts: share `query_log_config_arn` with `security/ram`, and use `shared_query_logs` there.
- AWS adds a resource policy in CloudWatch Logs by itself, for names under `/aws/vendedlogs/`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Share `rule_arns` and `query_log_config_arn` with `security/ram`; the other account uses `shared_rules` and `shared_query_logs` |
| Create it in another Region | One call for each Region: everything here is Regional |
| Copy it to other Regions | Not supported by AWS. Call the module again |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Rules of type `DELEGATE` (hand a subdomain over to your DNS servers) | API `CreateResolverRule` with `DelegationRecord` | Use a `FORWARD` rule |
| Server name (SNI) of a DoH target | API | Only for servers that ask for it |
| DNS64 and IPv6 internet access of an endpoint | Console or API | |

#### What Terraform does not show

- Rules, VPCs and logs that somebody added by hand.
- A shared rule that its owner deleted: the next plan wants to join the VPC again, and that fails.

### Security & Compliance Guardrails

- The module opens no port: the rules are in your security groups.
- AWS refuses queries to an endpoint from the public internet over IPv6. The addresses are private.
- Wrong combinations fail at plan: a rule to an inbound endpoint, a target with a protocol that the endpoint does not speak, fixed addresses that do
  not fit the subnets.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. |
| Backup | Not applicable: the settings are in your code. |
| Encryption | The log group uses `kms_key_arn`, or the key of AWS. Nothing else is stored. |
| Encryption in transit | `DoH` is a choice, see [Protocols](#protocols). |
| Logging | Off. `query_logs`, 3 days. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The module creates no role. |
| Public access | None: endpoints have private addresses. |
| High availability | At least two subnets. Put them in different zones. |
| Secrets | None. |
| Cost | Each address of an endpoint per hour, each query through it, and the logs. `address_metrics` and `target_metrics` cost extra. |

#### Alarms

| Key | Default | Fires when |
| --- | --- | --- |
| `<endpoint>_unhealthy_addresses` | 1 | AWS repairs a network interface |
| `<endpoint>_healthy_addresses` | Number of subnets | Fewer addresses work than you have |
| `<endpoint>_capacity` | 1 | An address uses more than 50 percent (1) or 75 percent (2) of what it can answer |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0, and the Resolver (now "Route 53 VPC Resolver") is on none of the AWS maintenance,
sunset or shutdown lists. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "dns"

  vpc_settings = {
    main = { vpc_id = "vpc-0123456789abcdef0", dnssec_validation = true }
  }
}
```

### Complete Production Example

The network account has the endpoints in a hub VPC, a private zone that the data centre can use, and shares its rule and its query log with a workload account.

These cannot be combined: `endpoint` and `endpoint_id`; `SYSTEM` with `targets`; `DoH` and `DoH-FIPS`; `encryption = "aws_key"` and `kms_key_arn`.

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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/vendedlogs/route53resolver/platform-prod-*"] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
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

module "inbound_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-inbound"
  vpc_id      = module.hub_vpc.id

  ingress = {
    dns_udp   = { cidr_ipv4 = "192.168.0.0/16", protocol = "udp", from_port = 53, to_port = 53, description = "DNS from the data centre" }
    dns_tcp   = { cidr_ipv4 = "192.168.0.0/16", protocol = "tcp", from_port = 53, to_port = 53, description = "Large DNS answers for the data centre" }
    dns_https = { cidr_ipv4 = "192.168.0.0/16", protocol = "tcp", from_port = 443, to_port = 443, description = "DNS over HTTPS from the data centre" }
  }
}

module "outbound_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-outbound"
  vpc_id      = module.hub_vpc.id

  egress = {
    dns_udp   = { cidr_ipv4 = "192.168.0.0/24", protocol = "udp", from_port = 53, to_port = 53, description = "DNS to the data centre" }
    dns_tcp   = { cidr_ipv4 = "192.168.0.0/24", protocol = "tcp", from_port = 53, to_port = 53, description = "Large DNS answers of the data centre" }
    dns_https = { cidr_ipv4 = "192.168.0.0/24", protocol = "tcp", from_port = 443, to_port = 443, description = "DNS over HTTPS to the data centre" }
  }
}

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"
  kms_key_arn = module.kms.arn
  tags        = { Team = "network" }

  endpoints = {
    inbound = {
      direction          = "INBOUND"
      subnet_ids         = module.hub_vpc.subnet_ids["private"]
      security_group_ids = [module.inbound_security_group.id]
      protocols          = ["Do53", "DoH"]
      fixed_ips          = [{ ip = "10.0.0.10" }, { ip = "10.0.1.10" }]
      address_metrics    = true
    }
    outbound = {
      direction          = "OUTBOUND"
      subnet_ids         = module.hub_vpc.subnet_ids["private"]
      security_group_ids = [module.outbound_security_group.id]
      protocols          = ["Do53", "DoH"]
      target_metrics     = true
    }
  }

  rules = {
    corp = {
      domain_name = "corp.example.com"
      endpoint    = "outbound"
      targets     = [{ ip = "192.168.0.2" }, { ip = "192.168.0.3", protocol = "DoH" }]
      vpc_ids     = { hub = module.hub_vpc.id }
    }
    cloud = {
      domain_name = "cloud.corp.example.com"
      type        = "SYSTEM"
      vpc_ids     = { hub = module.hub_vpc.id }
    }
  }

  vpc_settings = {
    hub = { vpc_id = module.hub_vpc.id, dnssec_validation = true, reverse_dns = true }
  }

  query_logs = {
    create            = true
    vpc_ids           = { hub = module.hub_vpc.id }
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["inbound_unhealthy_addresses"]
    thresholds    = { outbound_capacity = 2 }
  }
}

module "private_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "platform"
  environment = "prod"
  name        = "cloud"
  domain_name = "cloud.corp.example.com"
  type        = "private"
  main_vpc    = { id = module.hub_vpc.id }

  records = {
    wiki = { description = "Wiki, also for the data centre through the inbound endpoint", name = "wiki", type = "A", values = ["10.0.0.50"] }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  shares = {
    dns = {
      resource_arns = [module.resolver.rule_arns["corp"], module.resolver.query_log_config_arn]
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
      cidr_blocks = { "eu-west-1a" = "10.1.0.0/24", "eu-west-1b" = "10.1.1.0/24" }
    }
  }
}

module "workload_resolver" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "dns"

  shared_rules = {
    corp = { rule_id = module.resolver.rule_ids["corp"], vpc_ids = { app = module.workload_vpc.id } }
  }

  shared_query_logs = {
    central = { config_id = module.resolver.query_log_config_id, vpc_ids = { app = module.workload_vpc.id } }
  }

  depends_on = [module.ram]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `endpoints` | Key to `{ direction, subnet_ids, security_group_ids, ip_type = "IPV4", protocols = ["Do53"], fixed_ips = [], address_metrics = false, target_metrics = false }`. | `map(object({...}))` | `{}` | No |
| `rules` | Key to `{ domain_name, type = "FORWARD", endpoint, endpoint_id, targets = [{ ip, ipv6, port, protocol = "Do53" }], vpc_ids = {} }`. | `map(object({...}))` | `{}` | No |
| `shared_rules` | Key to `{ rule_id, vpc_ids }`: rules of another account. | `map(object({...}))` | `{}` | No |
| `vpc_settings` | Key to `{ vpc_id, dnssec_validation = false, reverse_dns }`. | `map(object({...}))` | `{}` | No |
| `query_logs` | `{ create = false, vpc_ids = {}, retention_in_days = 3, destination = { arn } }`. | `object({...})` | `{}` | No |
| `shared_query_logs` | Key to `{ config_id, vpc_ids }`: logs of another account. | `map(object({...}))` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the log group. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the log group. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `endpoint_ids` | Key to ID. For `rules[*].endpoint_id` of another call. | No |
| `endpoint_ip_addresses` | Key to addresses. Enter them as DNS servers in your data centre. | No |
| `rule_ids` | Key to ID. For `shared_rules` of another account. | No |
| `rule_arns` | Key to ARN. For `security/ram`. | No |
| `query_log_config_id` | For `shared_query_logs` of another account. | No |
| `query_log_config_arn` | For `security/ram`. | No |
| `query_log_group_name` | For metric filters and dashboards. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `direction` or `security_group_ids` of an endpoint | **A new endpoint. Its addresses change**, unless you set `fixed_ips` |
| Rules inside your security group | In place, so prefer that |
| `domain_name` or `type` of a rule | A new rule. Other accounts lose it until they join again |
| `destination`, name of the query log | A new configuration, a short gap in the log |
| Removing `reverse_dns` | AWS sets it back to on |
| Changing `dnssec_validation` | Can take minutes, and queries can fail meanwhile |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Queries time out | The security group, the route or the firewall of the data centre | Allow UDP and TCP 53 both ways |
| `ResourceExistsException` for a rule and VPC | The VPC has another rule for the same domain | Remove one |
| The VPC has dedicated tenancy | AWS does not support endpoints there | Take another VPC |
| The endpoint is slow | Security group rules make AWS track each connection | See [endpoint scaling](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/best-practices-resolver-endpoint-scaling.html) |

AWS [quotas](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html) for each account and Region: 4 endpoints, 6 addresses per endpoint, 1,000 rules,
20 query log configurations with 100 VPCs. All can be raised. The module does not check them.

### Sandbox test

`tests/sandbox` makes a VPC with both kinds of endpoint, rules, settings and a log, then only the log. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var 'sandbox_zones=["<zone 1>", "<zone 2>"]'`, two zone names of the Region.
- The endpoints are billed by the hour while the test runs. It does not cover another account.

## AWS References

- Overview: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver.html
- Inbound settings: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-forwarding-inbound-queries-values.html
- Outbound settings: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-forwarding-outbound-queries-endpoint-values.html
- Rules: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-forwarding-outbound-queries-rule-values.html
- Query logs: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-query-logs-choosing-target-resource.html
- Metrics: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/monitoring-resolver-with-cloudwatch.html
