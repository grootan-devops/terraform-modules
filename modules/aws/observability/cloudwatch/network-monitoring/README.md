# AWS CloudWatch Network Monitoring Module

Shows if the network is the problem. It has three parts. **Each is off until you use its input**, and none needs another.

| Part | Input | It answers | You install |
| --- | --- | --- | --- |
| Internet Monitor | `internet_monitors` | Can my users reach me over the internet? Which city or provider has a problem? | Nothing |
| Network Synthetic Monitor | `probe_monitors` | Does the line to my data centre work, over Direct Connect or VPN? | Nothing |
| Network Flow Monitor | `flow_monitors` | Does the traffic between my instances, nodes, S3, DynamoDB and Regions work? | **An agent** on instances or EKS nodes |

### Architecture & Managed Resources

```mermaid
flowchart LR
  users[Users on the internet] --> im["aws_internetmonitor_monitor.this[key]"]
  im -->|s3_delivery| s3[Your S3 bucket]
  im -->|health events| bus[EventBridge default bus]
  subnet[Your subnet] --> probe["aws_networkmonitor_probe.this[monitor/probe]"]
  probe -->|ping or TCP| dc[IP address in your data centre]
  pm["aws_networkmonitor_monitor.this[key]"] --> probe
  agent[Agent on EC2 or EKS] --> scope["aws_networkflowmonitor_scope.this[0]"]
  scope --> fm["aws_networkflowmonitor_monitor.this[key]"]
  im --> metrics[CloudWatch metrics]
  probe --> metrics
  fm --> metrics
  metrics --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_internetmonitor_monitor.this["<key>"]` | One per entry | `internet_monitors` |
| `aws_networkmonitor_monitor.this["<key>"]` | One per entry | `probe_monitors` |
| `aws_networkmonitor_probe.this["<key>/<probe>"]` | One per probe | `probe_monitors[*].probes` |
| `aws_networkflowmonitor_scope.this[0]` | If `flow_monitors` has entries, or with `flow_scope = {}`. Never with `flow_scope.arn` | `flow_scope`, `flow_monitors` |
| `aws_networkflowmonitor_monitor.this["<key>"]` | One per entry | `flow_monitors` |
| `module.internet_monitor_log_group["<key>/<level>"]` (`observability/cloudwatch/log-group`) | Four for each internet monitor | `internet_monitors`, `internet_monitor_logs` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per alarm | `alarms` |

Every monitor is named `<application>-<environment>-<name>-<key>`. AWS creates the network interfaces of the probes itself.

AWS always writes the logs of an internet monitor, to `/aws/internet-monitor/<monitor name>/byCity`, `byCountry`, `byMetro`
and `bySubdivision`. They cannot be turned off. The module creates these four log groups first, keeps the logs for 3 days and
encrypts them with your key.

#### Choosing inputs

**`internet_monitors`: users on the internet**

| You need | Set |
| --- | --- |
| Users who reach a load balancer, instances or NAT gateways in a VPC | The ARN of the VPC. At least one VPC needs an internet gateway |
| Users who reach CloudFront | The ARN of the distribution, alone or together with VPCs |
| Only one Network Load Balancer, not its whole VPC | The ARN of the load balancer. No other kind in the same monitor |
| Users of WorkSpaces | The ARN of the directory. No other kind in the same monitor |
| A limit on the cost | `max_city_networks`. The default is the number that AWS includes |
| Health events earlier, or later | `health_event_thresholds`. Higher is earlier |
| All measurements, to query with Athena | `s3_delivery`. The log groups hold only the 500 busiest city-networks |
| Logs for longer | `internet_monitor_logs = { retention_in_days = 30 }`. It counts for all internet monitors of the call |
| Logs without a key of your own | `encryption = "aws_key"` |
| A pause | `enabled = false` |

If the metric `TrafficMonitoredPercent` is far below 100, part of your users is not covered: raise `max_city_networks`.

**`probe_monitors`: the line to your data centre**

| You need | Set |
| --- | --- |
| To know if the line works | A probe without `tcp_port`. It sends a ping |
| To know if a service answers, or ping is blocked | A probe with `tcp_port` |
| To tell a zone problem from a line problem | The same destination from subnets in two Availability Zones |
| Faster results | `aggregation_period = 30` |
| To test large packets | `packet_size`, up to 8500 |
| IPv6 | Its own monitor: AWS does not mix IPv4 and IPv6 in one |

- AWS allows 24 probes for each monitor, 4 for each subnet in it and 100 monitors for each account. You can ask for more.
- Firewalls and network ACLs must let the ping or the TCP port through, in both directions.
- **Some firewalls drop TCP tests.** The first packet of a probe carries data, because the provider allows no size below
  56. If only the TCP probe fails, use a ping, or see "cannot set" below.

**`flow_monitors`: traffic between your workloads**

`local` is where the agent runs, `remote` is the other end. At most 25 entries on each side.

| Write | In `local` | In `remote` |
| --- | --- | --- |
| ARN of a VPC or subnet | Yes | Yes |
| ARN of an EKS cluster | Yes | No |
| Availability Zone, such as `us-east-1a` | Yes | Yes |
| This Region, such as `us-east-1` | Yes | Yes |
| Another Region | No | Yes, as the only entry. Measured to the edge of that Region |
| `S3` or `DynamoDB` | No | Yes |
| Nothing | No | Everything in this Region |

AWS allows 20 of these monitors for each account and Region; you can ask for more. Without agents they stay empty. Install
the agent with Systems Manager on EC2 or as an add-on on EKS, and give the role of the instances
`CloudWatchNetworkFlowMonitorAgentPublishPolicy`.

**`flow_scope`: one for each account and Region.** It says whose traffic the flow monitors can see. AWS refuses a second one.

| Your case | Set |
| --- | --- |
| No flow monitors | Nothing. No scope is created, so this call disturbs no other |
| One call has all flow monitors | Nothing. The scope comes with the first monitor and goes with the last |
| Several calls have flow monitors | `flow_scope = {}` in one call. In the others `flow_scope = { arn = <flow_scope_arn of the first> }` |
| Someone opened Network Flow Monitor in the console before | A scope exists: `flow_scope = { arn = "..." }` |
| Traffic of several accounts | `flow_scope = { targets = [...] }`, with this account in the list |

**Get a message.** Use `alarms`, see [Alarms](#alarms). Internet Monitor also sends health events to EventBridge, with the
source `aws.internetmonitor`, as in the [complete example](#complete-production-example).

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. For probes, the account must own the subnets; a subnet shared with it does not work |
| Use it from another account | A monitoring account sees the metrics and internet monitors through `observability/cloudwatch/cross-account-observability`, with `metrics` and `internet_monitors` in `share`. For flow monitors list the accounts in `flow_scope.targets`, in a call for the delegated administrator of CloudWatch, after the organization allows trusted access |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. Subnets and `local` are in that Region. An internet monitor may hold resources of several Regions |
| Copy it to other Regions | Not supported by AWS. Call the module for each Region with its own monitors |

With an EKS cluster in a **shared** subnet, create the flow monitor in the account that owns the subnet. In the account
of the
cluster it stays empty.

#### Argument coverage

Every argument of the five resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_internetmonitor_monitor` | `monitor_name`, `tags` | Built from the name, the key and `tags` |
| | `resources` | `internet_monitors[*].resource_arns` |
| | `status` | `internet_monitors[*].enabled` |
| | `traffic_percentage_to_monitor` | `internet_monitors[*].traffic_percentage` |
| | `max_city_networks_to_monitor` | `internet_monitors[*].max_city_networks` |
| | `health_events_config` | `internet_monitors[*].health_event_thresholds` |
| | `internet_measurements_log_delivery` | `internet_monitors[*].s3_delivery` |
| `aws_networkmonitor_monitor` | `monitor_name`, `tags` | Built from the name, the key and `tags` |
| | `aggregation_period` | `probe_monitors[*].aggregation_period` |
| `aws_networkmonitor_probe` | `monitor_name`, `tags` | Built from the name, the keys and `tags` |
| | `source_arn` | `probe_monitors[*].probes[*].source_subnet_arn` |
| | `destination`, `packet_size` | Same name in `probes` |
| | `protocol`, `destination_port` | `probe_monitors[*].probes[*].tcp_port` |
| `aws_networkflowmonitor_scope` | `target` | `flow_scope.targets` |
| | `tags` | Built from the name and `tags` |
| `aws_networkflowmonitor_monitor` | `monitor_name`, `tags` | Built from the name, the key and `tags` |
| | `scope_arn` | The new scope, or `flow_scope.arn` |
| | `local_resource`, `remote_resource` | `flow_monitors[*].local`, `flow_monitors[*].remote` |
| Both of Flow Monitor | `timeouts` | Not an input: the provider waits 30 minutes |
| All | `region` | Not an input: the provider's Region |

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Internet: thresholds for local health events, which concern one city-network | Console, or `aws internetmonitor update-monitor --health-events-config` | Keep the AWS default: a score of 60% and at least 0.1% of your traffic |
| Probes: pause one probe | Console, or `aws networkmonitor update-probe --state INACTIVE` | Remove the entry from `probes` instead |
| Probes: a packet size from 20 to 55 for TCP | Console, when you create the probe | Only if a firewall drops TCP tests with data. Do not manage that probe here |
| Flow: performance monitors | Console, or CloudFormation `AWS::NetworkFlowMonitor::PerformanceMonitor` | Remove them before you destroy the scope: AWS does not delete a scope in use |
| Flow: trusted access and delegated administrator for CloudWatch | CloudWatch settings in the management account | Needed only for several accounts |

#### What Terraform does not show

- Internet: whether AWS can write to the bucket or the log groups. The console shows a status of the monitor for that.
- Probes: whether the destination answers. A wrong address gives 100% packet loss, not an error.
- Flow: whether an agent runs and sends data. Look at "Workload insights" in the console.
- Flow: a scope that already exists. AWS refuses the second one during apply.

### Security & Compliance Guardrails

- No part reads your data. Internet Monitor stores cities, provider names and traffic numbers, no addresses of single users.
  Probes send only test packets. The flow agent sends numbers about TCP connections, not their content.
- This account sees the network numbers of every account in `flow_scope.targets`.
- AWS creates service-linked roles for probes (`AWSServiceRoleForNetworkMonitor`) and for flow monitors
  (`AWSServiceRoleForNetworkFlowMonitor`, and the same with `_Topology`).
- **The bucket of `s3_delivery` needs a policy**, and its KMS key must be your own and allow `delivery.logs.amazonaws.com`.
  The [complete example](#complete-production-example) has both. Without the policy AWS tries to add it to the bucket by
  itself, and Terraform then sees a change that is not in your code.
- **The key of the log groups must allow CloudWatch Logs**, `logs.<region>.amazonaws.com`, for the names
  `/aws/internet-monitor/<monitor name>/*`, as in the [complete example](#complete-production-example). Without it the apply fails.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | The three services have no KMS setting. The log groups of internet monitors use your key by default. The bucket uses its own encryption. |
| Deletion protection | AWS has no such switch. |
| Backup | Not needed: the code recreates everything. AWS keeps internet health events for 400 days. |
| High availability | Managed by AWS in the Region. For probes use subnets in two or more Availability Zones. |
| Logging | Internet Monitor always writes to `/aws/internet-monitor/<name>/...`; AWS has no switch. The module keeps these logs for 3 days. The others write only metrics. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | The logs of internet monitors are kept for 3 days. Set a lifecycle rule on the bucket of `s3_delivery`. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and the three services were on none of the AWS maintenance,
sunset or shutdown lists.

| Part | You pay for |
| --- | --- |
| Internet Monitor | Each monitored resource, each city-network above the first 100 of the account, and the logs |
| Probes | Each subnet that you test from, by the hour, with up to four probes in it, and the metrics. No free part |
| Flow Monitor | Each resource with an agent that sends data, and the metrics |

## Usage Examples

### Minimal Working Example

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "network" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "net"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  internet_monitors = {
    web = { resource_arns = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"] }
  }
}
```

### Complete Production Example

All three parts, with the bucket, key, topic, alarms and health events they work with, and a second call that uses the same
scope. All names and IDs are placeholders.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "network"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/internet-monitor/orders-prod-net-*"] },
      ]
    }
  }

  service_principals = {
    log_delivery = {
      service         = "delivery.logs.amazonaws.com"
      actions         = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey", "kms:DescribeKey"]
      source_accounts = ["111122223333"]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
    health_events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-network-alerts" }
    }
  }
}

module "measurements" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "measurements"
  kms_key_arn = module.kms.arn

  policy_statements = {
    LogDeliveryAclCheck = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
    LogDeliveryWrite = {
      actions    = ["s3:PutObject"]
      principals = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
      ]
    }
  }

  lifecycle_configuration = {
    rules = {
      expire = {
        expiration                    = { days = 90 }
        noncurrent_version_expiration = { noncurrent_days = 7 }
      }
    }
  }

  logging = {
    create = true
    s3     = { target_bucket = "orders-prod-access-logs" }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "network-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }

  policy_statements = {
    HealthEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "network" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "net"

  tags = {
    Team = "network"
  }

  internet_monitors = {
    web = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0",
        "arn:aws:cloudfront::111122223333:distribution/E1ABCDEFGHIJKL",
      ]
      traffic_percentage      = 100
      max_city_networks       = 500
      health_event_thresholds = { availability = 98, performance = 95 }
      s3_delivery             = { bucket_name = module.measurements.name, prefix = "web", enabled = true }
    }
    desktops = {
      resource_arns = ["arn:aws:workspaces:us-east-1:111122223333:directory/d-0123456789"]
      enabled       = false
    }
  }

  internet_monitor_logs = { retention_in_days = 30 }
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn

  probe_monitors = {
    datacenter = {
      aggregation_period = 30
      probes = {
        ping-a = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
          destination       = "192.168.10.1"
        }
        ping-b = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef1"
          destination       = "192.168.10.1"
        }
        database-a = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
          destination       = "192.168.20.15"
          tcp_port          = 5432
          packet_size       = 1400
        }
      }
    }
    datacenter-ipv6 = {
      probes = {
        ping = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
          destination       = "2001:db8::10"
        }
      }
    }
  }

  flow_scope = {
    targets = [
      { account_id = "111122223333" },
      { account_id = "444455556666", region = "us-east-1" },
    ]
  }

  flow_monitors = {
    between-zones = {
      local  = ["us-east-1a"]
      remote = ["us-east-1b", "us-east-1c"]
    }
    storage = {
      local  = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0", "arn:aws:eks:us-east-1:111122223333:cluster/orders-prod"]
      remote = ["S3", "DynamoDB"]
    }
    to-europe = {
      local  = ["us-east-1"]
      remote = ["eu-west-1"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["desktops_availability", "desktops_performance"]

    thresholds = {
      datacenter_packet_loss = 2
      datacenter_round_trip  = 20000
      storage_timeouts       = 100
      web_bytes_out          = 500000000000
      web_bytes_in           = 100000000000
      web_traffic_monitored  = 80
    }
  }
}

module "network_payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "net"

  flow_scope = { arn = module.network.flow_scope_arn }

  flow_monitors = {
    all = { local = ["arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef2"] }
  }
}

module "health_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "network"
  create_bus  = false
  kms_key_arn = module.kms.arn

  rules = {
    orders-prod-internet-health = {
      description   = "Internet Monitor health events"
      event_pattern = jsonencode({ source = ["aws.internetmonitor"] })
    }
  }

  targets = {
    alerts = {
      rule_name = "orders-prod-internet-health"
      arn       = module.alerts.arn
    }
  }
}

output "flow_scope_arn" {
  description = "Scope for other calls in this account and Region."
  value       = module.network.flow_scope_arn
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.network.alarm_arns
}

output "probe_ids" {
  description = "Probe IDs, to find their metrics."
  value       = module.network.probe_ids
}
```

- Nobody gets the messages yet: add `subscriptions` to the topic.
- `TrafficMonitoredPercent` and the bucket tell you later if `max_city_networks` fits.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the names. Letters, digits, `_` and `-`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | **Required** | Yes |
| `name` | Third part of the names. Letters, digits, `_` and `-`. | `string` | **Required** | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `internet_monitors` | Label to `{ resource_arns, enabled = true, traffic_percentage = 100, max_city_networks = 100, health_event_thresholds = { availability = 95, performance = 95 }, s3_delivery = null }`. `resource_arns` takes 1 to 50. `s3_delivery` is `{ bucket_name, prefix = null, enabled = true }`. | `map(object({...}))` | `{}` | No |
| `probe_monitors` | Label to `{ probes, aggregation_period = 60 }`. `probes` is label to `{ source_subnet_arn, destination, tcp_port = null, packet_size = 56 }`. `destination` is one IP address. | `map(object({...}))` | `{}` | No |
| `flow_monitors` | Label to `{ local, remote = [] }`. At most 25 entries on each side. | `map(object({...}))` | `{}` | No |
| `flow_scope` | `{ arn = null, targets = [] }`. `null` creates a scope only if `flow_monitors` has entries, `{}` creates it always, `arn` uses one that exists. A target is `{ account_id, region = null }`, at most 100. | `object({...})` | `null` | No |
| `internet_monitor_logs` | `{ retention_in_days = 3 }`. For the log groups of all internet monitors. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the log groups. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the log groups. Needed with `internet_monitors` while `encryption` is `customer_key`, not allowed with `aws_key`. | `string` | `null` | With `internet_monitors` |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `internet_monitor_arns` | ARN of each internet monitor, by its label. | No |
| `internet_monitor_names` | Name of each internet monitor, for the `MonitorName` dimension of alarms. | No |
| `internet_monitor_log_group_names` | Name of each log group, by `<monitor label>/<level>`. | No |
| `probe_monitor_arns` | ARN of each probe monitor, by its label. | No |
| `probe_monitor_names` | Name of each probe monitor, by its label. | No |
| `probe_ids` | ID of each probe, by `<monitor label>/<probe label>`. | No |
| `flow_scope_arn` | ARN of the scope, created or given. `null` without one. | No |
| `flow_monitor_arns` | ARN of each flow monitor, by its label. | No |
| `flow_monitor_names` | Name of each flow monitor, for the `MonitorName` dimension of alarms. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, a key of a monitor | Replaces the monitors. The scope stays. The log groups of an internet monitor are replaced too, and the old logs are gone |
| Removing an internet monitor | Deletes its four log groups with their logs |
| `tags`, and everything not listed here | In place |
| Stop S3 delivery | **Needs two applies:** first `s3_delivery.enabled = false`, then remove the block. Removing it at once changes nothing, and AWS keeps writing |
| `source_subnet_arn`, a key of `probes` | Replaces that probe. It gets a new ID, so alarms on it need a change |
| `flow_scope.arn` | Replaces the flow monitors. Going from a new scope to an ARN also deletes the scope of the module |
| Removing the last entry of `flow_monitors` | Deletes the scope too, unless `flow_scope = {}`. Set that if other calls use it |

**Flow Monitor is slow.** AWS needs 20 to 30 minutes for a new scope and about 15 to delete a monitor.

Import: internet, probe and flow monitors by name, a probe by `<monitor name>,<probe ID>`, the scope by its ID.

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["web_performance"]` |
| Another limit | `thresholds = { datacenter_packet_loss = 2 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `<internet monitor>_availability` | Fewer users than this reach you, in percent | `health_event_thresholds.availability` of the monitor |
| `<internet monitor>_performance` | Fewer users than this have a fast connection, in percent | `health_event_thresholds.performance` of the monitor |
| `<internet monitor>_traffic_monitored` | The monitor sees less than this share of your traffic for 3 hours, in percent | None: only with a threshold |
| `<internet monitor>_bytes_in` | Users send this many bytes in one hour | None: only with a threshold |
| `<internet monitor>_bytes_out` | Users load this many bytes in one hour. Finds a bot before the bill does | None: only with a threshold |
| `<probe monitor>_packet_loss` | One of its probes loses this much, in percent, or sends no data | 5 |
| `<probe monitor>_aws_line` | AWS has a problem on the line | 1. The metric is 0 or 100 |
| `<probe monitor>_round_trip` | One of its probes needs this long, in **microseconds** | None: only with a threshold |
| `<flow monitor>_aws_network` | AWS has a problem on this traffic | 1. The metric is 0 or 100 |
| `<flow monitor>_timeouts` | This many timeouts in 5 minutes | None: only with a threshold |
| `<flow monitor>_retransmissions` | This many packets sent again in 5 minutes | None: only with a threshold |

- Six alarms have no default, because only you know what is normal for your line and your traffic.
- Availability, performance and flow alarms look back 25 minutes, as AWS asks. Probe alarms need three bad minutes of five, and
  `_round_trip` five of five.
- AWS documents no dimensions for probe metrics. The module uses `Monitor`, the name that Grafana uses. If it were wrong,
  `_packet_loss` would go off, because it also reports missing data.
- A paused internet monitor sends no data, so its alarms stay quiet. They still cost money: add them to `disabled`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| AWS refuses the resources of an internet monitor | None of the VPCs has an internet gateway | Add one that has |
| An internet monitor has status `FAULT_ACCESS_CLOUDWATCH` | AWS cannot write its logs or metrics, for example because someone deleted a log group | Run `apply` to create the log group again. Then set `enabled = false`, apply, and `true` again |
| `ResourceAlreadyExistsException` for a log group | A log group of an earlier monitor with this name is still there | Delete it, or import it to `module.internet_monitor_log_group["<key>/<level>"].aws_cloudwatch_log_group.this` |
| Files are missing in the bucket | The policy of the bucket or of its KMS key | See [Security](#security--compliance-guardrails) |
| AWS refuses the subnet of a probe | Another account owns it | Call the module in the account that owns the subnet |
| `ServiceQuotaExceededException` for a probe | More than 4 probes from one subnet or 24 in one monitor | Ask AWS for more, or use a second monitor |
| Packet loss is 100% | A firewall, network ACL or missing route | Test the same path from an instance in the subnet |
| A subnet cannot be deleted | Network interfaces of the probes are still in it | Remove the probes first, and wait some minutes |
| AWS refuses a second scope | This account has one in this Region | Pass its ARN as `flow_scope.arn`, or import it |
| "timeout while waiting" on the scope | AWS needed more than 30 minutes. The scope exists, but Terraform does not know it | Import it by its ID, then apply again |
| The scope cannot be deleted | A monitor made elsewhere still uses it | Remove that monitor first |
| A flow monitor has no data | No agent, or its role lacks the policy | See [Choosing inputs](#choosing-inputs) |

### Sandbox test

`tests/sandbox` tests the three parts one after the other: an internet monitor for a new VPC, turned off again; a ping and a
TCP probe; the scope and two flow monitors. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `TF_VAR_sandbox_role_arn` to the role that runs the test. The test key needs it.
- Set `TF_VAR_sandbox_zone` to a zone of the Region, such as `us-east-1a`.
- AWS does not say that Internet Monitor uses a log group that already exists. This test is the first proof.
- Expect more than an hour: AWS is slow with the scope. The scope is last, and fails if the account already has one there.
- The probe destination does not exist, so the probes report packet loss. S3 delivery is not tested.
- Cheap: a resource and a subnet for the time of the test. The KMS key stays for 7 days until it is deleted.

## AWS References

- Internet Monitor: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-InternetMonitor.html
- Internet Monitor prices and the limit of city-networks:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-InternetMonitor.pricing.html
- Internet Monitor delivery to S3:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-IM-get-started.Publish-to-S3.html
- Internet Monitor alarms: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-IM-create-alarm.html
- Probes: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/nw-monitor-how-it-works.html
- Probe metrics: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cw-nwm-create-alarm.html
- Probe prices: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/pricing-nw.html
- Flow Monitor: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-NetworkFlowMonitor-components.html
- Flow Monitor with several accounts:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-NetworkFlowMonitor-multi-account.html
- Flow Monitor agents on EC2:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-NetworkFlowMonitor-agents-ec2.html
- Flow Monitor metrics:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-NetworkFlowMonitor-cw-metrics.html
- Flow Monitor prices:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-NetworkFlowMonitor.pricing.html
