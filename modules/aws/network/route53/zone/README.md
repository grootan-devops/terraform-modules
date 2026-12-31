# AWS Route 53 Zone Module

Creates a DNS zone, public or private, with its records, health checks and DNSSEC. Every record needs a `description` that says why
it exists. The module can also add records and VPCs to a zone that exists already, for app teams and other accounts.

With only the required inputs you get an empty public zone, or a private zone in one VPC. Records, logs, alarms and everything paid are off.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `any` |
| Create it | A public zone once for each domain, in the layer `account`. A private zone in the layer `network`. The layer `app` adds its records with `existing_zone` |
| Price while idle | Each zone and health check by the month. Each entry of `health_check_sources` has a fixed price by the hour, for each of its zones |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `existing_zone.id` | `network/route53/zone` `id` | Adds records or VPCs to a zone that exists |
| `main_vpc.id` | `network/vpc` `id` | The first network of a private zone |
| `vpcs[*].id` | `network/vpc` `id` | More networks of a private zone |
| `authorized_vpcs[*].id` | `network/vpc` `id` | Networks of other accounts that may join |
| `records[*].alias.name` | `network/load-balancer` `dns_name`, `network/cloudfront` `domain_name`, `network/global-accelerator` `dns_name`, `integration/api-gateway/http` `domain_target`, `integration/api-gateway/rest` `domain_target`, `integration/appsync/graphql` `domain_target` | The name of your app |
| `records[*].alias.zone_id` | `network/load-balancer` `zone_id`, `network/cloudfront` `hosted_zone_id`, `network/global-accelerator` `hosted_zone_id`, `integration/api-gateway/http` `domain_zone_id`, `integration/api-gateway/rest` `domain_zone_id`, `integration/appsync/graphql` `domain_zone_id` | Belongs to the alias |
| `records[*].values` | `integration/ses/sending` `dns_records`, `integration/ses/receiving` `dns_records` | Records that prove a domain for mail |
| `records[*].health_check_id` | `network/arc` `health_check_ids` | Leaves the answer out while a routing control is off |
| `health_checks[*].routing_control.arn` | `network/arc` `routing_control_arns` | The switch that this health check follows |
| `health_check_sources[*].subnet_ids` | `network/vpc` `subnet_ids` | Private subnets in three zones, from which Route 53 calls private addresses |
| `health_check_sources[*].security_group_ids` | `network/security-group` `id` | Must let these calls out |
| `health_checks[*].endpoint.private.source_id` | `network/route53/zone` `health_check_source_ids` | Shares the source of another call |
| `dnssec.key_signing_keys[*].kms_key_arn` | `security/kms` `arn` | Signs the zone. An asymmetric key in `us-east-1` |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the query log, with a key in `us-east-1` |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alarms.private_sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms of private health checks. A topic in the Region of the provider |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `network/route53/profile` `private_zones[*]` |
| `health_check_source_ids` | `network/route53/zone` `health_checks[*].endpoint.private.source_id` |
| `id` | `network/arc` `region_switch_plans[*].workflows[*].steps.health_check.zone_id`, `network/route53/zone` `existing_zone.id`, `network/vpc-lattice` `services[*].custom_domain.route53.zone_id`, `security/acm` `acme.domains[*].zone_id`, `security/acm` `other_zone_ids[*]`, `security/acm` `zone_id` |

## Values by environment

One zone for each environment is best, such as `dev.example.com`, delegated from the zone of the domain: then a mistake in dev cannot change a name of prod. The module needs the provider `aws.us_east_1` also for a private zone.

## Architecture & Managed Resources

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
  source["aws_cloudcontrolapi_resource.health_check_source"] -->|private.source| private["aws_cloudcontrolapi_resource.private_health_check"]
  private -->|health_check_id| record
  protection["aws_cloudcontrolapi_resource.protection"] -->|protected| record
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
| `aws_cloudcontrolapi_resource.protection["<name> <type>"]` | Off | `records[*].protected` |
| `aws_route53_health_check.this`, `.calculated` | One per entry | `health_checks` |
| `aws_cloudcontrolapi_resource.private_health_check["<label>"]`, `terraform_data.private_health_check` | Off | `health_checks[*].endpoint.private` |
| `aws_cloudcontrolapi_resource.health_check_source["<label>"]`, `terraform_data.health_check_source` | Off | `health_check_sources` |
| `aws_route53_cidr_collection.this`, `aws_route53_cidr_location.this` | One per entry | `cidr_collections` |
| `aws_route53_delegation_set.this` | Off | `delegation_set.create` |
| `aws_route53_key_signing_key.this`, `aws_route53_hosted_zone_dnssec.this` | Off | `dnssec` |
| `aws_route53_query_log.this` and [`log-group`](../../../observability/cloudwatch/log-group/README.md) | Off | `query_logs` |
| Alarms, by [`alarm`](../../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |

### Choosing inputs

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

### Records and their descriptions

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
| `protected` | `true` locks the record, see [Protected records](#protected-records) |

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

### Protected records

`protected = true` locks the name and type of a record in Route 53. **Then nobody can add, change or delete an answer for them: no person, no other tool, no other stack and not this module**, also not with full rights. It is made for records that rarely change and must never break, such as `MX`. The price page of AWS names no price for it, and it changes no answer to visitors.

**To change a protected record on purpose:**

1. Set `protected = false`, change the record in the same step, and apply. Terraform takes the lock away first and then changes the record.
2. Set `protected = true` again and apply.

- A change without step 1 fails in the apply with `InvalidChangeBatch`. AWS shows the `description` of the record in this error, so say there whom to ask. The plan does not know of it.
- **It does not stop you from taking the whole entry out of `records`, giving it another name or type, or destroying the module.** Terraform then deletes the lock and the record together, and nothing hangs. The plan shows both.
- All records with the same name and type have one lock, so they need the same `protected`. To add or remove one of several answers, unlock all of them first. A new ID of their health check is a change too.
- Changing the `description` makes the lock again. The record is open for that moment.
- Who has `route53:DeleteResourceRecordSetProtections` can take the lock away. Give this right to few people.
- It is made through Cloud Control (`AWS::Route53::RecordSetProtection`). It is not confirmed how this type reads back a name with `*`, so try it in a sandbox first.

### Routing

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

### Health checks

| Kind | Checks |
| --- | --- |
| `endpoint` with `private` | A private address in your VPC, or one that the VPC can reach. See [Private health checks](#private-health-checks) |
| `endpoint` | A **public** address, from at least three Regions. HTTPS by default. Open your firewall for the [addresses of Route 53](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/route-53-ip-addresses.html) |
| `alarm` | A CloudWatch alarm. The cheap way for private servers that have a good metric |
| `calculated` | Other health checks: healthy when `healthy_threshold` of them are |
| `routing_control` | A switch of `network/arc` that a person turns on and off |

A disabled health check counts as healthy. After you change an alarm, change `triggers` too, or Route 53 keeps the old settings.

### Private health checks

A health check source is a place in your VPC with a network card in three zones. From there Route 53 calls private addresses, so that a record can fail over between internal servers:

```hcl
health_check_sources = {
  main = { subnet_ids = module.vpc.subnet_ids["private"], security_group_ids = [module.checks.id] }
}

health_checks = {
  tools = { endpoint = { ip_address = "10.0.0.20", path = "/health", private = { source = "main" } } }
}
```

- **The subnets** must be in one VPC of this provider's Region, each in another zone: exactly three, and two in `us-west-1`. The security group must let the calls out, and the group of your server must let them in.
- With `domain_name` alone the VPC needs DNS support and a private main range. An IPv6 address needs subnets with IPv6.
- They do not work in `calculated`, with `regions`, or with `disabled`, and only for records of the same account. The plan stops.
- **Their metrics and alarms are in the Region of the source**, not in us-east-1. Set `alarms.private_sns_topic_arn` to a topic there. With `source_id` the provider of this call must be in the Region of that source.
- If this Region is down, its health checks may not work either. AWS recommends sources in more than one Region.
- The first apply takes some minutes. Do not set `depends_on` on the module: Terraform would read the subnets late and could plan a new source.

**One for many, or one each?** Share one source. It has a fixed price by the hour, also without health checks, and each health check costs extra: [prices](https://aws.amazon.com/route53/pricing/). One source serves 200 health checks, and an account can have 5. Pass `health_check_source_ids["main"]` to `private.source_id` of other calls. Take a second one only for another VPC that the first cannot reach, or another Region.

The provider has no arguments for this, so the module makes the source and these health checks through Cloud Control (`AWS::Route53::HealthCheckSource`, `AWS::Route53::HealthCheck`). All other health checks are made as before.

### Private zones and networks

- `main_vpc` is the first VPC. AWS never leaves a private zone without one, so **it cannot change later**: the plan stops. Add every other
  VPC in `vpcs`.
- A VPC needs DNS support and DNS host names. `network/vpc` turns both on.
- A VPC of another account: name it in `authorized_vpcs`, then call this module in that account with `existing_zone` and `vpcs`, as in the
  complete example. Then you can remove the entry in `authorized_vpcs`; the VPC stays, and nobody can join it again without you.
- A rule of `network/route53/resolver` for the same domain wins over the private zone.
- For more than 300 VPCs AWS recommends Route 53 Profiles: [`network/route53/profile`](../profile/README.md). It has a high fixed price.

### DNSSEC

1. Make a key with `security/kms`: `key_spec = "ECC_NIST_P256"`, `key_usage = "SIGN_VERIFY"`, in us-east-1, as in the complete example.
2. Set `dnssec` and apply. Every TTL in the zone must be one week or less.
3. Put `ds_records` at your registrar, or as a `DS` record in the parent zone.

**To turn it off, first remove the DS record and wait until its TTL is over.** Then set `signing_status = "NOT_SIGNING"` and apply, and only
then remove `dnssec`. In another order the domain stops working for many visitors. The same is true if you delete the KMS key.

### Plans

Route 53 has no plans, but some choices cost more than others:

| Feature | Price |
| --- | --- |
| Zone, queries | Per zone and month, and per query. Alias records to AWS targets are free |
| `health_checks` | Per check and month. HTTPS, `search_string`, `interval_seconds = 10`, `measure_latency` and endpoints outside AWS cost extra |
| `dnssec` | Nothing at Route 53, but the KMS key and its calls |

Prices: [Route 53 pricing](https://aws.amazon.com/route53/pricing/).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias>, aws.us_east_1 = aws.<alias in us-east-1> }` |
| Use it from another account | `authorized_vpcs` for a private zone. Records from another account need a role in this one |
| Create it in another Region | Global: one zone answers everywhere. `vpcs[*].region` joins a VPC of another Region |
| Copy it to other Regions | Not needed. `accelerated_recovery` keeps a copy of a public zone in Oregon, so that records can still be changed |

The module always needs the provider `aws.us_east_1`: Route 53 keeps logs, signing keys and metrics only there.

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-27.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Routing by Availability Zone (AZ affinity) in private zones | Console or API | |
| `disabled` of a private health check | Console or API | Take the health check off the record |

### Not covered

| Left out | Reason |
| --- | --- |
| `reference_name` of a health check | Only an ID that AWS asks for when it makes one. The tag `Name` shows which check is which |
| `traffic_policy_instance_id` of a record | Only for records that a traffic policy of Route 53 made. The module makes none: use `routing` |
| `role_arn`, `schema`, `type_version_id` of Cloud Control | It uses the rights of the person who applies and the current version of the type |

### What Terraform does not show

- Records that somebody added by hand. `exclusive_records = true` deletes them at the next apply, **also the records of other stacks**, such as
  those of `security/acm`.
- VPCs that somebody joined to the zone by hand.

## Security & Compliance Guardrails

- A zone with records that this module did not make cannot be deleted, unless `force_destroy = true`.
- Checks that would fail in silence stop the plan: a `PRIMARY` record without a health check, an address inside your network as an `endpoint`,
  the same record twice, `ip_based` in a private zone.
- The person who applies needs more rights for the parts made through Cloud Control: `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`. For `protected`: `route53:CreateResourceRecordSetProtections`, `DeleteResourceRecordSetProtections` and `ListResourceRecordSetProtections`. For sources: `route53:CreateHealthCheckSource`, `GetHealthCheckSource`, `DeleteHealthCheckSource`, and `iam:CreateServiceLinkedRole` for `route53healthchecks.amazonaws.com`, **also to delete one**.
- The log group accepts logs only from Route 53 and only for this account.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS for a zone. `force_destroy` is `false`, so a zone with other records stays. `records[*].protected` locks single records and is off. |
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

### Alarms

Off by default. The alarms are in us-east-1, and so must be the topic. Only those of private health checks are in the Region of the provider, with `private_sns_topic_arn`.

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

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

- `public_zone` has every kind of record. `private_zone` serves two VPCs and checks an internal server from inside, and `partner_private_zone` joins a VPC of another account to it.
- `campaign_zone` is for a short time: only the records of the code may exist, and it can be deleted with all others. Its logs use the key of AWS.

The IDs, addresses and the alarm are placeholders. A real zone needs far less.

These cannot be combined: `values` and `alias`; two kinds of `routing` in one record; `existing_zone`
and the settings of a new zone; `main_vpc` and `type = "public"`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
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
| `health_check_sources` | Label to `{ subnet_ids, security_group_ids }`. See [Private health checks](#private-health-checks). | `map(object({...}))` | `{}` | No |
| `health_checks` | Label to `{ endpoint, alarm, calculated, routing_control, inverted = false, disabled = false }`. See [Health checks](#health-checks). | `map(object({...}))` | `{}` | No |
| `cidr_collections` | Label to `{ locations = { <name> = [ranges] } }`. | `map(object({...}))` | `{}` | No |
| `dnssec` | `{ create = false, signing_status = "SIGNING", key_signing_keys = { <name> = { kms_key_arn, status = "ACTIVE" } } }`. | `object({...})` | `{}` | No |
| `query_logs` | `{ create = false, retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the log group. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key in us-east-1 for the log group. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, private_sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Zone ID. For `security/acm` and `existing_zone`. | No |
| `arn` | Zone ARN. Null with `existing_zone`. | No |
| `name_servers` | For your registrar, or an `NS` record in the parent zone. | No |
| `delegation_set_id` | For `delegation_set.id` of other zones. | No |
| `health_check_ids` | Key to ID. For `health_check_id` of another call. | No |
| `health_check_source_ids` | Key to ID. For `private.source_id` of another call. | No |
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
| `protocol`, `search_string` on or off, or `ip_address` on or off of a private health check | A new health check. The records move to it first |
| Anything in `health_check_sources` | A new source. The health checks move to it, then the old one goes. For a while you have both, and 5 is the most |
| `protected` | The record stays, see [Protected records](#protected-records) |
| Name of a key in `key_signing_keys`, or its `kms_key_arn` | Never change it. Add a second key, change the DS record, then remove the first |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `InvalidChangeBatch` with "is protected and cannot be changed" | The record has `protected = true`, here or by hand | [Protected records](#protected-records) |
| `ProtectionAlreadyExists` | Somebody locked this name and type by hand | Remove that protection in the console, and apply again |
| The zone has "resource record set protections" and cannot be deleted | A lock that this module did not make | Remove it in the console |
| `PriorRequestNotComplete` | Many changes in one zone at the same time | Apply again |
| A source cannot be deleted | A health check of another call still uses it, or you lack `iam:CreateServiceLinkedRole` | Move that health check first |
| `HostedZoneNotEmpty` | Records that the module did not make | Delete them, or `force_destroy = true` |
| The zone cannot be deleted | `accelerated_recovery` is on | Turn it off, apply, then destroy |
| `InsufficientCloudWatchLogsResourcePolicy` | AWS does not see the policy on the log group yet | Apply again |
| `InvalidKMSArn` at the signing key | The key policy does not allow `dnssec-route53.amazonaws.com` | Take the policy of the complete example |
| A record exists already | Somebody made it by hand | `allow_overwrite = true` once, or import it |
| `NotAuthorizedException` when a VPC joins | The entry in `authorized_vpcs` is missing | Apply the call that owns the zone first |

AWS [quotas](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html): 500 zones, 200 health checks and 5 CIDR collections
for each account, 5 health check sources for each account, 10,000 records, 10,000 protected names and 300 VPCs for each zone. The module does not check them.

### Sandbox test

`tests/sandbox` makes a signed public zone with a log, failover and IP-based records, then a private zone for two VPCs. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_domain=<a domain that you own, not example.com>` and `-var sandbox_zone=<zone name of the Region>`.
- Nothing is changed at your registrar, so the domain keeps working. The signing key stays in "Pending deletion" for 7 days.
- It locks a record, unlocks and changes it in one apply, and destroys a zone with a locked record.
- It makes one health check source with a private health check, which needs the zones a, b and c of the Region. **The source costs money by the hour** while the test runs. Nothing answers there, so the health check is unhealthy.
- The role `AWSServiceRoleForRoute53PrivateHealthChecks` stays in the account.
- It does not cover another account and routing controls.

## AWS References

- Private zones: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-considerations.html>
- VPC of another account: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-associate-vpcs-different-accounts.html>
- Record fields: <https://docs.aws.amazon.com/Route53/latest/APIReference/API_ResourceRecordSet.html>
- Health checks: <https://docs.aws.amazon.com/Route53/latest/APIReference/API_HealthCheckConfig.html>
- Protected records: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/rrset-protection.html>
- Private health checks: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/health-checks-private-endpoints.html>
- Failover in private zones: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-private-hosted-zones.html>
- DNSSEC key: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-cmk-requirements.html>
- Accelerated recovery: <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/accelerated-recovery.html>
