# AWS Route 53 Zone Module

Creates a DNS zone, public or private, with its records, health checks and DNSSEC. Every record needs a `description` that says why
it exists. The module can also add records and VPCs to a zone that exists already, for app teams and other accounts.

With only the required inputs you get an empty public zone, or a private zone in one VPC. Records, logs, alarms and everything paid are off.

### Architecture & Managed Resources

```mermaid
flowchart LR
  vpc[network/vpc] -->|main_vpc, vpcs| zone["aws_route53_zone.this"]
  partner[VPC of another account] -->|authorized_vpcs| auth["aws_route53_vpc_association_authorization.this"]
  auth --> zone
  records[records] --> record["aws_route53_record.this[label]"]
  record --> zone
  records -->|description| notes["terraform_data.descriptions"]
  checks[health_checks] --> check["aws_route53_health_check"]
  check -->|health_check_id| record
  arc[network/arc] -->|routing_control_arns, health_check_ids| check
  cidr[cidr_collections] --> collection["aws_route53_cidr_collection.this"]
  collection -->|ip_based| record
  key[security/kms] -->|kms_key_arn| ksk["aws_route53_key_signing_key.this"]
  ksk --> zone
  zone --> log["aws_route53_query_log.this"]
  zone -->|id| acm[security/acm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_route53_zone.this` | Once, not with `existing_zone` | `domain_name`, `type`, `comment`, `main_vpc` |
| `aws_route53_zone_association.this["<label>"]` | One per entry | `vpcs` |
| `aws_route53_vpc_association_authorization.this["<label>"]` | One per entry | `authorized_vpcs` |
| `aws_route53_record.this["<label>"]` | One per entry | `records` |
| `terraform_data.descriptions` | With records | `records[*].description` |
| `aws_route53_records_exclusive.this` | Off | `exclusive_records` |
| `aws_route53_health_check.this`, `.calculated` | One per entry | `health_checks` |
| `aws_route53_cidr_collection.this`, `aws_route53_cidr_location.this` | One per entry | `cidr_collections` |
| `aws_route53_traffic_policy.this`, `aws_route53_traffic_policy_instance.this` | One per entry | `traffic_policies` |
| `aws_route53_delegation_set.this` | Off | `delegation_set.create` |
| `aws_route53_key_signing_key.this`, `aws_route53_hosted_zone_dnssec.this` | Off | `dnssec` |
| `aws_route53_query_log.this` and [`log-group`](../../../observability/cloudwatch/log-group/README.md) | Off | `query_logs` |
| Alarms, by [`alarm`](../../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Names for the internet | `type = "public"`, then put `name_servers` at your registrar |
| Names only inside your VPCs | `type = "private"` with `main_vpc` and `vpcs` |
| A private zone in a VPC of another account | `authorized_vpcs` here, then a call there with `existing_zone` and `vpcs` |
| Records of an app in the zone of a central team | `existing_zone` with `records` |
| A load balancer, CloudFront or API Gateway behind a name | A record with `alias` |
| A spare Region that takes over | `routing = { failover = ... }` with a health check |
| A plan that moves a whole app to another Region | [`network/arc`](../../arc/README.md) |
| Private names from your data centre | An inbound endpoint of [`network/route53/resolver`](../resolver/README.md) in a VPC of the zone |

#### Records and their descriptions

AWS has no field for a note on a record. So `description` is **required**, and the module keeps it in the Terraform state:

- A plan shows a new or changed description, next to the change of the record.
- `terraform state show 'module.<name>.terraform_data.descriptions[0]'` lists every record with its reason.
- It is not in the AWS console, and nothing is written to DNS. **Do not put anything secret in it.**

| Field | Meaning |
| --- | --- |
| `name` | The part before the domain, such as `www`, or the full name. Left out: the domain itself |
| `type` | `A`, `AAAA`, `CAA`, `CNAME`, `DS`, `HTTPS`, `MX`, `NAPTR`, `NS`, `PTR`, `SRV`, `SSHFP`, `SVCB`, `TLSA`, `TXT`. SPF belongs in `TXT` |
| `values`, `ttl` | The answers, and how many seconds others may keep them: 300. The module splits long `TXT` values |
| `alias` | `{ name, zone_id, evaluate_target_health = false }` in place of `values`. Without `zone_id`: a record of this zone |
| `routing` | Exactly one kind, see below |
| `health_check`, `health_check_id` | A key of `health_checks`, or an ID from another module |
| `set_identifier` | The label, unless you set it. A change makes the record again |
| `allow_overwrite` | `true` takes over a record that exists already |

Modules such as [`integration/ses/sending`](../../../integration/ses/sending/README.md) give a map of records. Add the descriptions like this:

```hcl
records = {
  for key, record in module.email.dns_records : key => {
    description = "Email of the shop: ${key}"
    name        = record.name
    type        = record.type
    ttl         = record.ttl
    values      = record.records
  }
}
```

#### Routing

Records with the same `name` and `type` need the same kind of `routing`.

| `routing` | Who gets which answer | In a private zone |
| --- | --- | --- |
| `weight` | A share of all visitors, from 0 to 255 | Yes |
| `failover` | `PRIMARY` while it is healthy, else `SECONDARY` | Yes |
| `latency_region` | The Region with the fastest answer | Yes |
| `geolocation` | By `continent`, or `country` with `subdivision`. `country = "*"` is everybody else | Yes |
| `geoproximity` | The nearest `aws_region`, `local_zone_group` or `coordinates`. `bias` from -99 to 99 changes the area | Yes |
| `ip_based` | By the address range of the visitor, from `cidr_collections`. `location = "*"` is everybody else | No |
| `multivalue` | Up to eight healthy answers at random | Yes |

#### Health checks

| Kind | Checks |
| --- | --- |
| `endpoint` | A **public** address, from at least three Regions. HTTPS by default. Open your firewall for the [addresses of Route 53](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/route-53-ip-addresses.html) |
| `alarm` | A CloudWatch alarm. **Use this for private servers**: Route 53 is outside your VPC |
| `calculated` | Other health checks: healthy when `healthy_threshold` of them are |
| `routing_control` | A switch of `network/arc` that a person turns on and off |

A disabled health check counts as healthy. After you change an alarm, change `triggers` too, or Route 53 keeps the old settings.

#### Private zones and networks

- `main_vpc` is the first VPC. AWS never leaves a private zone without one, so **it cannot change later**: the plan stops. Add every other
  VPC in `vpcs`.
- A VPC needs DNS support and DNS host names. `network/vpc` turns both on.
- A VPC of another account: name it in `authorized_vpcs`, then call this module in that account with `existing_zone` and `vpcs`, as in the
  complete example. Then you can remove the entry in `authorized_vpcs`; the VPC stays, and nobody can join it again without you.
- A rule of `network/route53/resolver` for the same domain wins over the private zone.
- For more than 300 VPCs AWS recommends Route 53 Profiles, which this repository does not have yet.

#### DNSSEC

1. Make a key with `security/kms`: `key_spec = "ECC_NIST_P256"`, `key_usage = "SIGN_VERIFY"`, in us-east-1, as in the complete example.
2. Set `dnssec` and apply. Every TTL in the zone must be one week or less.
3. Put `ds_records` at your registrar, or as a `DS` record in the parent zone.

**To turn it off, first remove the DS record and wait until its TTL is over.** Then set `signing_status = "NOT_SIGNING"` and apply, and only
then remove `dnssec`. In another order the domain stops working for many visitors. The same is true if you delete the KMS key.

#### Plans

Route 53 has no plans, but some choices cost more than others:

| Feature | Price |
| --- | --- |
| Zone, queries | Per zone and month, and per query. Alias records to AWS targets are free |
| `health_checks` | Per check and month. HTTPS, `search_string`, `interval_seconds = 10`, `measure_latency` and endpoints outside AWS cost extra |
| `traffic_policies` | **A high fixed price for each entry in `records`, per month** |
| `dnssec` | Nothing at Route 53, but the KMS key and its calls |

Prices: [Route 53 pricing](https://aws.amazon.com/route53/pricing/).

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias>, aws.us_east_1 = aws.<alias in us-east-1> }` |
| Use it from another account | `authorized_vpcs` for a private zone. Records from another account need a role in this one |
| Create it in another Region | Global: one zone answers everywhere. `vpcs[*].region` joins a VPC of another Region |
| Copy it to other Regions | Not needed. `accelerated_recovery` keeps a copy of a public zone in Oregon, so that records can still be changed |

The module always needs the provider `aws.us_east_1`: Route 53 keeps logs, signing keys and metrics only there.

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Health checks of private addresses (health check sources) | Console or API | Use `alarm` until then |
| Routing by Availability Zone (AZ affinity) in private zones | Console or API | |
| Record set protection, which stops the deletion of single records | API `CreateResourceRecordSetProtections` | Good for records that must never go, such as `MX` |

#### What Terraform does not show

- Records that somebody added by hand. `exclusive_records = true` deletes them at the next apply, **also the records of other stacks**, such as
  those of `security/acm`.
- VPCs that somebody joined to the zone by hand.

### Security & Compliance Guardrails

- A zone with records that this module did not make cannot be deleted, unless `force_destroy = true`.
- Checks that would fail in silence stop the plan: a `PRIMARY` record without a health check, an address inside your network as an `endpoint`,
  the same record twice, `ip_based` in a private zone.
- The log group accepts logs only from Route 53 and only for this account.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS for a zone. `force_destroy` is `false`, so a zone with other records stays. The records of this module do go. |
| Backup | Not supported by AWS Backup. The records are in your code. |
| Encryption | DNS data is public by nature or managed by AWS. The query log uses `kms_key_arn`, or the key of AWS. |
| Encryption in transit | DNS is not encrypted. Health checks use HTTPS by default. DNSSEC protects against false answers. |
| Logging | Off. `query_logs` for public zones, 3 days. For private zones: `query_logs` of the resolver module. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The module creates no role. |
| Public access | `type` has no default: you say `public` or `private`. |
| High availability | Global, run by AWS. `accelerated_recovery` is off. |
| Secrets | None. Records and descriptions can be read by everybody with access to DNS or the state. |
| Cost | See [Plans](#plans). |

#### Alarms

Off by default. The alarms are in us-east-1, and so must be the topic.

| Key | Fires when |
| --- | --- |
| `<health check>_unhealthy` | The health check is unhealthy for one minute |
| `dnssec_internal_failure` | DNSSEC has an internal failure |
| `dnssec_key_needs_action` | Route 53 cannot use the KMS key any more |
| `dns_queries` | More queries in 5 minutes than your entry in `thresholds`. Public zones only |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0`, with the alias `aws.us_east_1` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0, and no part of Route 53 used here is on the AWS maintenance, sunset or shutdown
lists. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "dev"
  name        = "public"
  domain_name = "example.com"
  type        = "public"

  records = {
    www = { description = "Website of the shop", name = "www", type = "A", values = ["203.0.113.10"] }
  }
}
```

### Complete Production Example

A public zone with every kind of record, and a private zone for two VPCs and a VPC of another account. The IDs, addresses and the alarm are
placeholders. A real zone needs far less.

These cannot be combined: `values` and `alias`; two kinds of `routing` in one record; `exclusive_records` and `traffic_policies`; `existing_zone`
and the settings of a new zone; `main_vpc` and `type = "public"`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

provider "aws" {
  alias  = "partner"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner_us_east_1"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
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
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/route53/shop-prod-*"] }]
    }
  }
}

module "signing_key" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "dnssec"
  key_spec    = "ECC_NIST_P256"
  key_usage   = "SIGN_VERIFY"

  service_principals = {
    dnssec = {
      service         = "dnssec-route53.amazonaws.com"
      actions         = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:CreateGrant"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:route53:::hostedzone/*"]
    }
  }
}

module "alerts" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "dns-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "public_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application          = "shop"
  environment          = "prod"
  name                 = "public"
  domain_name          = "example.com"
  type                 = "public"
  comment              = "Public names of the shop"
  accelerated_recovery = true
  kms_key_arn          = module.kms.arn
  tags                 = { Team = "network" }

  delegation_set = { create = true }

  health_checks = {
    ireland = {
      endpoint = {
        domain_name       = "ireland.example.com"
        path              = "/health"
        search_string     = "ok"
        interval_seconds  = 30
        failure_threshold = 3
        regions           = ["eu-west-1", "us-east-1", "us-west-2"]
      }
    }
    database = { alarm = { name = "shop-prod-orders-aurora-cpu", region = "eu-west-1", when_no_data = "LastKnownStatus" } }
    shop     = { calculated = { health_checks = ["ireland", "database"], healthy_threshold = 2 } }
  }

  cidr_collections = {
    networks = { locations = { office = ["203.0.113.0/24", "2001:db8::/32"] } }
  }

  records = {
    website = {
      description = "Website on CloudFront"
      type        = "A"
      alias       = { name = "d111111abcdef8.cloudfront.net", zone_id = "Z2FDTNDATAQYW2" }
    }
    www = {
      description = "Old address of the website, still in printed flyers"
      name        = "www"
      type        = "CNAME"
      ttl         = 3600
      values      = ["example.com"]
    }
    mail = {
      description = "Mail goes to our mail provider"
      type        = "MX"
      ttl         = 3600
      values      = ["10 mx1.example.net", "20 mx2.example.net"]
    }
    shop_ireland = {
      description  = "Shop in Ireland, main Region"
      name         = "shop"
      type         = "A"
      ttl          = 60
      values       = ["203.0.113.10"]
      routing      = { failover = "PRIMARY" }
      health_check = "shop"
    }
    shop_virginia = {
      description = "Shop in Virginia, takes over when Ireland is down"
      name        = "shop"
      type        = "A"
      ttl         = 60
      values      = ["203.0.113.20"]
      routing     = { failover = "SECONDARY" }
    }
    api_old = {
      description = "Old version of the API, gets 90 percent"
      name        = "api"
      type        = "A"
      ttl         = 60
      values      = ["203.0.113.30"]
      routing     = { weight = 90 }
    }
    api_new = {
      description = "New version of the API, gets 10 percent"
      name        = "api"
      type        = "A"
      ttl         = 60
      values      = ["203.0.113.31"]
      routing     = { weight = 10 }
    }
    images_ireland = {
      description = "Images for visitors near Ireland"
      name        = "images"
      type        = "A"
      values      = ["203.0.113.40"]
      routing     = { latency_region = "eu-west-1" }
    }
    images_virginia = {
      description = "Images for visitors near Virginia"
      name        = "images"
      type        = "A"
      values      = ["203.0.113.41"]
      routing     = { latency_region = "us-east-1" }
    }
    legal_germany = {
      description = "Legal pages for visitors from Germany"
      name        = "legal"
      type        = "CNAME"
      values      = ["legal-de.example.net"]
      routing     = { geolocation = { country = "DE" } }
    }
    legal_others = {
      description = "Legal pages for everybody else"
      name        = "legal"
      type        = "CNAME"
      values      = ["legal-en.example.net"]
      routing     = { geolocation = { country = "*" } }
    }
    files_berlin = {
      description = "File server in our data centre in Berlin"
      name        = "files"
      type        = "A"
      values      = ["203.0.113.50"]
      routing     = { geoproximity = { coordinates = { latitude = "52.52", longitude = "13.40" }, bias = 10 } }
    }
    files_ireland = {
      description = "File server in Ireland"
      name        = "files"
      type        = "A"
      values      = ["203.0.113.51"]
      routing     = { geoproximity = { aws_region = "eu-west-1" } }
    }
    vpn_office = {
      description = "Fast VPN gateway for the office network"
      name        = "vpn"
      type        = "A"
      values      = ["203.0.113.60"]
      routing     = { ip_based = { collection = "networks", location = "office" } }
    }
    vpn_others = {
      description = "VPN gateway for everybody else"
      name        = "vpn"
      type        = "A"
      values      = ["203.0.113.61"]
      routing     = { ip_based = { collection = "networks", location = "*" } }
    }
  }

  traffic_policies = {
    campaign = {
      comment = "Sends visitors of the campaign to one address"
      document = jsonencode({
        AWSPolicyFormatVersion = "2015-10-01"
        RecordType             = "A"
        StartEndpoint          = "main"
        Endpoints              = { main = { Type = "value", Value = "203.0.113.70" } }
      })
      records = {
        campaign = { description = "Landing page of the campaign", name = "campaign", ttl = 60 }
      }
    }
  }

  dnssec = {
    create           = true
    key_signing_keys = { first = { kms_key_arn = module.signing_key.arn } }
  }

  query_logs = {
    create            = true
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["database_unhealthy"]
    thresholds    = { dns_queries = 100000 }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
  }
}

module "tools_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "tools"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.1.0.0/24", "eu-west-1b" = "10.1.1.0/24" }
    }
  }
}

module "partner_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.partner }

  application = "shop"
  environment = "prod"
  name        = "partner"
  cidr_block  = "10.2.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.2.0.0/24", "eu-west-1b" = "10.2.1.0/24" }
    }
  }
}

module "private_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application     = "shop"
  environment     = "prod"
  name            = "private"
  domain_name     = "shop.internal"
  type            = "private"
  main_vpc        = { id = module.vpc.id }
  vpcs            = { tools = { id = module.tools_vpc.id } }
  authorized_vpcs = { partner = { id = module.partner_vpc.id, region = "eu-west-1" } }

  records = {
    database = {
      description = "Address of the orders database"
      name        = "orders-db"
      type        = "CNAME"
      ttl         = 60
      values      = ["shop-prod-orders.cluster-abcdefghijkl.eu-west-1.rds.amazonaws.com"]
    }
  }
}

module "partner_private_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws.partner, aws.us_east_1 = aws.partner_us_east_1 }

  application   = "shop"
  environment   = "prod"
  name          = "partner"
  domain_name   = "shop.internal"
  type          = "private"
  existing_zone = { id = module.private_zone.id }
  vpcs          = { partner = { id = module.partner_vpc.id } }

  depends_on = [module.private_zone]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. Not the domain. | `string` | `**Required**` | Yes |
| `domain_name` | The domain, such as `example.com`. | `string` | `**Required**` | Yes |
| `type` | `public` or `private`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `existing_zone` | `{ id }` of a zone that exists. The module then only adds to it. | `object({...})` | `null` | No |
| `comment` | Comment of the zone. | `string` | `null` | No |
| `force_destroy` | Delete the zone also with foreign records. | `bool` | `false` | No |
| `main_vpc` | `{ id, region }`, the first VPC of a private zone. Cannot change. | `object({...})` | `null` | No |
| `vpcs` | Label to `{ id, region }`: more VPCs of this account. | `map(object({...}))` | `{}` | No |
| `authorized_vpcs` | Label to `{ id, region }`: VPCs of other accounts that may join. | `map(object({...}))` | `{}` | No |
| `delegation_set` | `{ create = false, id }`: the same name servers for several zones. | `object({...})` | `{}` | No |
| `accelerated_recovery` | Change records also when us-east-1 is down. | `bool` | `false` | No |
| `records` | Label to a record. See [Records](#records-and-their-descriptions). | `map(object({...}))` | `{}` | No |
| `exclusive_records` | Delete every record that is not in `records`. | `bool` | `false` | No |
| `health_checks` | Label to `{ endpoint, alarm, calculated, routing_control, inverted = false, disabled = false }`. See [Health checks](#health-checks). | `map(object({...}))` | `{}` | No |
| `cidr_collections` | Label to `{ locations = { <name> = [ranges] } }`. | `map(object({...}))` | `{}` | No |
| `traffic_policies` | Label to `{ document, comment, records = { <label> = { description, name, ttl = 60 } } }`. Paid. | `map(object({...}))` | `{}` | No |
| `dnssec` | `{ create = false, signing_status = "SIGNING", key_signing_keys = { <name> = { kms_key_arn, status = "ACTIVE" } } }`. | `object({...})` | `{}` | No |
| `query_logs` | `{ create = false, retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the log group. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key in us-east-1 for the log group. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Zone ID. For `security/acm` and `existing_zone`. | No |
| `arn` | Zone ARN. Null with `existing_zone`. | No |
| `name_servers` | For your registrar, or an `NS` record in the parent zone. | No |
| `delegation_set_id` | For `delegation_set.id` of other zones. | No |
| `health_check_ids` | Key to ID. For `health_check_id` of another call. | No |
| `cidr_collection_ids` | Key to ID. For `ip_based.collection_id` of another call. | No |
| `ds_records` | Signing key to DS record. For your registrar or the parent zone. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `domain_name`, `type`, `delegation_set` | **A new zone with new name servers.** The old one goes with its records |
| `main_vpc` | The plan stops |
| `name` or `type` of a record, `set_identifier`, its label with `routing` | The record is deleted and made again: a short gap |
| Values, TTL, alias, weights | In place |
| `application`, `environment`, `name` | New names for CIDR collections, policies and the log group. The zone stays |
| `interval_seconds`, `measure_latency` or the kind of a health check | A new health check |
| Name of a key in `key_signing_keys`, or its `kms_key_arn` | Never change it. Add a second key, change the DS record, then remove the first |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `HostedZoneNotEmpty` | Records that the module did not make | Delete them, or `force_destroy = true` |
| The zone cannot be deleted | `accelerated_recovery` is on | Turn it off, apply, then destroy |
| `InsufficientCloudWatchLogsResourcePolicy` | AWS does not see the policy on the log group yet | Apply again |
| `InvalidKMSArn` at the signing key | The key policy does not allow `dnssec-route53.amazonaws.com` | Take the policy of the complete example |
| A record exists already | Somebody made it by hand | `allow_overwrite = true` once, or import it |
| `NotAuthorizedException` when a VPC joins | The entry in `authorized_vpcs` is missing | Apply the call that owns the zone first |

AWS [quotas](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html): 500 zones, 200 health checks, 5 CIDR collections and 5
traffic policy records for each account, 10,000 records and 300 VPCs for each zone. The module does not check them.

### Sandbox test

`tests/sandbox` makes a signed public zone with a log, failover and IP-based records, then a private zone for two VPCs. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_domain=<a domain that you own, not example.com>` and `-var sandbox_zone=<zone name of the Region>`.
- Nothing is changed at your registrar, so the domain keeps working. The signing key stays in "Pending deletion" for 7 days.
- It does not cover another account, traffic policies and routing controls.

## AWS References

- Private zones: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-considerations.html
- VPC of another account: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-associate-vpcs-different-accounts.html
- Record fields: https://docs.aws.amazon.com/Route53/latest/APIReference/API_ResourceRecordSet.html
- Health checks: https://docs.aws.amazon.com/Route53/latest/APIReference/API_HealthCheckConfig.html
- Failover in private zones: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-private-hosted-zones.html
- DNSSEC key: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-cmk-requirements.html
- Accelerated recovery: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/accelerated-recovery.html
