# AWS Traffic Mirroring Module

Copies the packets of network interfaces and sends them to a monitoring or security tool, with AWS VPC Traffic
Mirroring. Nothing runs on the source instance.

It has three parts, each optional:

- **targets**: where the copies go: a network interface, a Network Load Balancer or a Gateway Load Balancer endpoint.
- **filters**: which packets are copied.
- **sessions**: which network interface is copied, through which filter, to which target.

With only the required inputs it creates nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  targets[targets] --> target["aws_ec2_traffic_mirror_target.this[key]"]
  filters[filters] --> filter["aws_ec2_traffic_mirror_filter.this[key]"]
  filters --> rule["aws_ec2_traffic_mirror_filter_rule.this[filter/direction/rule]"]
  filter -->|traffic_mirror_filter_id| rule
  sessions[sessions] --> session["aws_ec2_traffic_mirror_session.this[key]"]
  target -->|traffic_mirror_target_id| session
  filter -->|traffic_mirror_filter_id| session
  outside[target_id, filter_id] --> session
  target -->|target_arns| ram[security/ram]
  alarms[alarms] --> alarm[observability/cloudwatch/alarm]
  alarm --> topic[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ec2_traffic_mirror_target.this["<key>"]` | One per entry | `targets` |
| `aws_ec2_traffic_mirror_filter.this["<key>"]` | One per entry | `filters` |
| `aws_ec2_traffic_mirror_filter_rule.this["<filter>/<direction>/<rule>"]` | One per rule | `filters[*].ingress_rules`, `.egress_rules` |
| `aws_ec2_traffic_mirror_session.this["<key>"]` | One per entry | `sessions` |
| `terraform_data.session_target["<key>"]` | One per entry | Replaces the session when its target is replaced |
| Alarms, through `observability/cloudwatch/alarm` | Two per session with `source_instance` | `alarms` |

AWS gives these resources no name, so the `Name` tag is `<application>-<environment>-<name>-<key>`.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A tool on one instance | `targets` with `network_interface_id` |
| A fleet of tools, the choice for production | `network_load_balancer_arn` or `gateway_load_balancer_endpoint_id` |
| A tool owned by the security team | A call with `targets` in its account, shared with `security/ram`; `target_id` in the sessions |
| One filter for many calls in one account | A call with `filters` only; `filter_id` in the sessions |
| DNS queries to the AWS resolver | `network_services = ["amazon-dns"]` |
| Only the headers | `packet_length` |
| Two tools on one interface | Two sessions with different `session_number` |

**No rule means that nothing is copied.** A filter without rules and without `network_services` mirrors no packet, and
a filter without `egress_rules` mirrors no outgoing packet. To copy everything, add one `accept` rule for `0.0.0.0/0` in
each direction, as the minimal example does, and one for `::/0` if you use IPv6.

Rules:

- The lowest `rule_number` that matches decides. At most 10 rules in a filter.
- `source_cidr_block` and `destination_cidr_block` are IPv4 or IPv6, both of the same family.
- Ports need `protocol` 6 (TCP) or 17 (UDP).
- Each packet is copied once. With several sessions, the first `session_number` whose filter matches wins.

#### Which instances can be a source

The source is a network interface of type `interface`: of an EC2 instance, or of an Amazon RDS or ElastiCache resource.
The instance type decides:

| Instance | Source |
| --- | --- |
| Virtualized types of the [supported families](https://docs.aws.amazon.com/vpc/latest/mirroring/what-is-traffic-mirroring.html): Nitro v2, v3 and v4 families such as `t3`, `t4g`, `m5`, `m6i`, `m7i`, `c5`, `c6i`, `c7g`, `r5`, `r6i`, `r7g`, and `m4`, `c4`, `r4` | Yes |
| **Nitro v5**, such as `m8g`, `c8g`, `r8g`, `c7gn`, `i8g` | **No** |
| **Nitro v6**, such as `m8i`, `c8i`, `r8i`, `m8a`, `c8a` | **No** |
| `t2` and other families that are not in the list | No |
| Bare metal | Only Nitro v2 |

Check the list before you pick an instance type, and before you change the type of a source: the session stays, copies
nothing and is billed.

A target instance can be of any type that can run your tool.

#### What the target needs

| Target | Needs |
| --- | --- |
| All | A tool that reads VXLAN. A security group that allows **UDP 4789** from the source. A route from the source to the target |
| Network Load Balancer | A **UDP listener on port 4789**. Without it, mirroring fails with no error. A target group health check on a TCP port. Cross-zone load balancing is recommended |
| Gateway Load Balancer endpoint | A Gateway Load Balancer with healthy appliances. It takes at most 8500 byte packets |
| Network interface | It cannot be a source at the same time. Out of order packets are less likely than with a load balancer |

#### MTU

VXLAN adds 54 bytes (IPv4) or 74 bytes (IPv6). A packet that is then larger than the MTU of the path is cut. Set the MTU
of the source that much below the MTU of the target: at most 8947 bytes with IPv4. With `packet_length`, use at least 35
(IPv4) or 55 (IPv6).

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | **Targets** only. The tool account creates the target and shares its ARN with `security/ram`. The source account creates the filter and the session with `target_id`. Sharing with accounts, not with users or roles |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS: source and target are in one Region. One call for each Region |

Across accounts or VPCs you also need the network path: VPC peering in the same Region, a transit gateway, or a Gateway
Load Balancer endpoint. The complete example uses `network/vpc-peering`. In a shared VPC, the owner and the participant
each manage only their own sessions and targets. A filter cannot be shared.

#### Alarms

Off by default. AWS has no metric for a session. The metrics of mirroring belong to the **source instance**, so a session
needs `source_instance = { id = ... }` to get alarms. They count for all interfaces of that instance. Two sessions of
one instance give two equal alarms: set `source_instance` on one of them.

| Key | Metric (`AWS/EC2`) | Fires when | Default threshold |
| --- | --- | --- | --- |
| `<session>_skipped_in` | `NetworkSkipMirrorIn` | More bytes than the threshold were not copied in 5 minutes, because other traffic came first | 0 |
| `<session>_skipped_out` | `NetworkSkipMirrorOut` | The same for outgoing packets | 0 |

For the health of the tool, use the alarms of `network/load-balancer`.

#### What this module cannot set

None known. Checked with provider 6.75.0 on 2026-12-23.

#### What Terraform does not show

- A deleted source interface: AWS deletes the session, and the next plan creates it again or fails.
- A deleted load balancer or instance behind a target: AWS stops the mirroring of its sessions.

#### Cost

- AWS bills **each mirrored interface for each hour** while a session exists, also when the source is stopped or its
  type is changed to an unsupported one. The pricing page counts interfaces and the user guide counts sessions. In the
  pricing example of AWS one mirrored interface costs USD 0.015 an hour (us-east-2, read on 2026-12-23).
- Data transfer between zones, and the processing of the load balancer or endpoint.
- The tool instances.

Prices: https://aws.amazon.com/vpc/pricing/

### Security & Compliance Guardrails

- **Mirrored packets are the real data**, with everything that is not encrypted by the application. Limit who can create
  sessions and who can reach the target.
- **VXLAN does not encrypt.** Keep the path private: the same VPC, peering, a transit gateway or an endpoint.
- Open UDP 4789 on the target only to the source ranges.

#### Baseline features

| Point | Behaviour |
| --- | --- |
| Deletion protection | Not supported by Traffic Mirroring, and it holds no data |
| Backup and recovery | Nothing to back up: apply again |
| KMS encryption | Not applicable: nothing is stored |
| Encryption in transit | Not supported: VXLAN is not encrypted. Use private paths only |
| Logs | Not applicable: the tool that gets the packets is the record |
| Alarms and alerts | Dropped mirrored traffic of the source instance, off by default. No events to alert on |
| IAM | No role is created |
| Public access | None |
| High availability | Use a load balancer target with tools in two zones |
| Secrets | None |
| Cost | Hourly while sessions exist. Nothing grows |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23
Traffic Mirroring was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

A workload account that copies everything of one interface to a target that another team shared.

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

module "traffic_mirror" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "mirror"

  filters = {
    all = {
      ingress_rules = {
        all = { rule_number = 100, rule_action = "accept", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" }
      }
      egress_rules = {
        all = { rule_number = 100, rule_action = "accept", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" }
      }
    }
  }

  sessions = {
    app = {
      network_interface_id = "eni-0123456789abcdef0"
      session_number       = 1
      filter               = "all"
      target_id            = "tmt-0123456789abcdef0"
    }
  }
}

output "session_ids" {
  description = "ID of each mirror session."
  value       = module.traffic_mirror.session_ids
}
```

### Complete Production Example

1. The security account builds a tool instance, a Network Load Balancer with a UDP 4789 listener, a Gateway Load
   Balancer with its endpoint, and three targets. It shares them with the workload account.
2. The two VPCs are peered.
3. The workload account builds the source instance, its own local tool, a shared DNS filter, a topic for alarms, and the
   sessions.

All IDs are placeholders, also the AMI. It expects sharing in the organization to be on (`security/ram`,
`enable_organization_sharing`). The appliances behind the Gateway Load Balancer are not part of it.

Not in one example together: a target takes one of its three fields, and a session takes `target` or `target_id`, and
`filter` or `filter_id`. The example shows each of them.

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

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "vpc_tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "tools"

  cidr_block = "10.100.0.0/16"
  encryption = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.100.0.0/20", "us-east-1b" = "10.100.16.0/20" }
    }
  }
}

module "vpc_app" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "app"

  cidr_block = "10.10.0.0/16"
  encryption = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.10.0.0/20", "us-east-1b" = "10.10.16.0/20" }
    }
  }
}

module "app_to_tools" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"
  providers = { aws = aws.workload, aws.accepter = aws }

  application = "shop"
  environment = "prod"
  name        = "app-to-tools"

  requester = {
    vpc_id      = module.vpc_app.id
    cidr_blocks = module.vpc_app.cidr_blocks
    routes      = { route_table_ids = module.vpc_app.route_table_ids }
  }

  accepter = {
    vpc_id      = module.vpc_tools.id
    cidr_blocks = module.vpc_tools.cidr_blocks
    routes      = { route_table_ids = module.vpc_tools.route_table_ids }
  }
}

module "sensor_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "sensor"
  vpc_id      = module.vpc_tools.id

  ingress = {
    mirrored      = { protocol = "udp", from_port = 4789, to_port = 4789, cidr_ipv4 = "10.10.0.0/16", description = "Mirrored packets from the application network" }
    mirrored_gwlb = { protocol = "udp", from_port = 4789, to_port = 4789, cidr_ipv4 = "10.100.0.0/16", description = "Mirrored packets inside the tools network" }
    health        = { protocol = "tcp", from_port = 8080, to_port = 8080, cidr_ipv4 = "10.100.0.0/16", description = "Health checks of the load balancer" }
  }
}

resource "aws_instance" "sensor" {
  ami                    = "ami-0123456789abcdef0"
  instance_type          = "m6i.large"
  subnet_id              = module.vpc_tools.subnet_ids["private"][0]
  vpc_security_group_ids = [module.sensor_security_group.id]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }
}

module "nlb_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "mirror-nlb"
  vpc_id      = module.vpc_tools.id

  ingress = {
    mirrored = { cidr_ipv4 = "10.10.0.0/16", protocol = "udp", from_port = 4789, to_port = 4789, description = "Mirrored packets" }
  }

  egress = {
    mirrored = { cidr_ipv4 = "10.100.0.0/16", protocol = "udp", from_port = 4789, to_port = 4789, description = "Sensors" }
    health   = { cidr_ipv4 = "10.100.0.0/16", from_port = 8080, to_port = 8080, description = "Health checks" }
  }
}

module "nlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "mirror"
  type               = "network"
  subnet_ids         = module.vpc_tools.subnet_ids["private"]
  security_group_ids = [module.nlb_security_group.id]
  vpc_id             = module.vpc_tools.id
  cross_zone         = true

  target_groups = {
    sensors = {
      target_type  = "instance"
      protocol     = "UDP"
      port         = 4789
      health_check = { protocol = "TCP", port = "8080" }
      targets      = { sensor = { id = aws_instance.sensor.id } }
    }
  }

  listeners = {
    vxlan = { port = 4789, protocol = "UDP", forward_to = "sensors" }
  }
}

module "gwlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inspect"
  type        = "gateway"
  subnet_ids  = module.vpc_tools.subnet_ids["private"]
  vpc_id      = module.vpc_tools.id

  target_groups = { appliances = { target_type = "instance" } }
  listeners     = { all = { forward_to = "appliances" } }
}

module "gwlb_service" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint-service?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inspect"

  gateway_load_balancer_arns = { inspect = module.gwlb.arn }
  allowed_principals         = { own = "arn:aws:iam::111122223333:root" }
  acceptance_required        = false
}

module "gwlb_endpoint" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inspect"
  vpc_id      = module.vpc_tools.id

  endpoints = {
    inspect = {
      type         = "GatewayLoadBalancer"
      service_name = module.gwlb_service.service_name
      subnet_ids   = [module.vpc_tools.subnet_ids["private"][0]]
    }
  }
}

module "mirror_targets" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "sensors"
  tags        = { Team = "security" }

  targets = {
    fleet = {
      network_load_balancer_arn = module.nlb.arn
      description               = "Sensor fleet"
    }
    single = {
      network_interface_id = aws_instance.sensor.primary_network_interface_id
    }
    inline = {
      gateway_load_balancer_endpoint_id = module.gwlb_endpoint.ids["inspect"]
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shares"

  shares = {
    mirror = {
      resource_arns = values(module.mirror_targets.target_arns)
      share_with    = ["444455556666"]
    }
  }
}

resource "aws_instance" "app" {
  provider = aws.workload

  ami           = "ami-0123456789abcdef0"
  instance_type = "m6i.large"
  subnet_id     = module.vpc_app.subnet_ids["private"][0]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }
}

module "local_sensor_security_group" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "local-sensor"
  vpc_id      = module.vpc_app.id

  ingress = {
    mirrored = { protocol = "udp", from_port = 4789, to_port = 4789, cidr_ipv4 = "10.10.0.0/16", description = "Mirrored packets" }
  }
}

resource "aws_instance" "local_sensor" {
  provider = aws.workload

  ami                    = "ami-0123456789abcdef0"
  instance_type          = "m6i.large"
  subnet_id              = module.vpc_app.subnet_ids["private"][1]
  vpc_security_group_ids = [module.local_sensor_security_group.id]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }
}

module "dns_filters" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "common"

  filters = {
    dns = {
      network_services = ["amazon-dns"]
    }
  }
}

module "kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "mirror-alarms"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["444455556666"]
    }
  }
}

module "alerts" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "mirror-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:444455556666:alarm:*" }
}

module "traffic_mirror" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "mirror"
  tags        = { Team = "platform" }

  targets = {
    local = { network_interface_id = aws_instance.local_sensor.primary_network_interface_id }
  }

  filters = {
    web = {
      description = "Web traffic without the health checks"

      ingress_rules = {
        no-health = {
          rule_number            = 100
          rule_action            = "reject"
          protocol               = 6
          source_cidr_block      = "10.10.0.0/16"
          destination_cidr_block = "10.10.0.0/16"
          destination_port_range = { from_port = 8080 }
          description            = "Health checks"
        }
        https = {
          rule_number            = 200
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "0.0.0.0/0"
          destination_cidr_block = "10.10.0.0/16"
          source_port_range      = { from_port = 1024, to_port = 65535 }
          destination_port_range = { from_port = 443, to_port = 443 }
        }
        https-ipv6 = {
          rule_number            = 300
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "::/0"
          destination_cidr_block = "::/0"
          destination_port_range = { from_port = 443 }
        }
      }

      egress_rules = {
        all = {
          rule_number            = 100
          rule_action            = "accept"
          source_cidr_block      = "10.10.0.0/16"
          destination_cidr_block = "0.0.0.0/0"
        }
      }
    }
  }

  sessions = {
    app = {
      network_interface_id = aws_instance.app.primary_network_interface_id
      session_number       = 2
      target_id            = module.mirror_targets.target_ids["fleet"]
      filter               = "web"
      packet_length        = 8500
      virtual_network_id   = 100
      description          = "Web traffic to the sensor fleet"
      source_instance      = { id = aws_instance.app.id }
    }
    app-dns = {
      network_interface_id = aws_instance.app.primary_network_interface_id
      session_number       = 1
      target               = "local"
      filter_id            = module.dns_filters.filter_ids["dns"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["app_skipped_out"]
    thresholds    = { app_skipped_in = 1000000 }
  }

  depends_on = [module.ram, module.app_to_tools]
}

output "target_arns" {
  description = "ARN of each shared target."
  value       = module.mirror_targets.target_arns
}

output "session_ids" {
  description = "ID of each mirror session."
  value       = module.traffic_mirror.session_ids
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `targets` | Key to `{ network_interface_id, network_load_balancer_arn, gateway_load_balancer_endpoint_id, description }`, exactly one of the first three. | `map(object({...}))` | `{}` | No |
| `filters` | Key to `{ description, network_services = [], ingress_rules = {}, egress_rules = {} }`. A rule is `{ rule_number, rule_action, source_cidr_block, destination_cidr_block, protocol, source_port_range, destination_port_range, description }`, a port range `{ from_port, to_port }`. | `map(object({...}))` | `{}` | No |
| `sessions` | Key to `{ network_interface_id, session_number, target or target_id, filter or filter_id, packet_length, virtual_network_id, description, source_instance = { id } }`. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

The keys of `targets`, `filters` and `sessions` start with a letter, then lower case letters, digits and hyphens.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `target_ids` | Key to target ID. For `sessions[*].target_id`, also in another account. | No |
| `target_arns` | Key to target ARN. For `resource_arns` of `security/ram`. | No |
| `filter_ids` | Key to filter ID. For `sessions[*].filter_id` of another call. | No |
| `session_ids` | Key to session ID. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

There is no single `id` or `arn`: the module has no one main resource.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Any field of a target | **Replaces the target and its sessions.** AWS allows a load balancer or interface in only one target, so the old one goes first. Mirroring stops for a moment |
| `description` of a filter | **Replaces the filter and its rules.** The new ones are created first, then the sessions move to them |
| Rules, `network_services` | In place |
| Renaming a rule key and keeping its `rule_number` | Can fail while both rules exist. Apply again |
| `network_interface_id` of a session | **Replaces the session** |
| `target` of a session | **Replaces the session** |
| Filter, number or description of a session, and `target_id` | In place |
| Removing `packet_length` or `virtual_network_id` | No change: AWS keeps the last value. To reset it, remove the session and add it in a second apply |
| Renaming a key | Replaces that resource |
| `application`, `environment`, `name`, `tags` | Tags only |

### Traps

- **Targets:** as many as you like, up to 10,000 per account, of all three kinds that AWS knows. A session has one target. To
  send the same traffic to more, give the interface up to three sessions.
- **Mirrored traffic counts against the bandwidth of the source instance** and is dropped first. A small instance with
  much traffic loses copies.
- Inbound packets that the security group or network ACL of the source drops are not copied.
- ARP, DHCP, instance metadata, NTP and Windows activation are never copied. IPv6-only subnets are not supported.
- A filter is replaced with `create_before_destroy`. Terraform then also creates the things that it is built
  from before it deletes the old ones. A resource with a fixed name then fails: give it a new name.
- Instances of an Auto Scaling group get no session by themselves: sessions name one interface.
- A target that another account uses cannot be deleted while its sessions exist. Ask that account to move them first.

### Quotas

| Quota | Value |
| --- | --- |
| Sessions for each source interface | 3, fixed |
| Rules in a filter | 10, fixed |
| Sources for each interface target | 10, or 100 on the largest instance types |
| Targets, filters and sessions for each account | 10,000 each |

https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-quotas.html

### Sandbox test

`tests/sandbox` creates a VPC, two `m6i.large` instances and an NLB, then both targets, a filter with IPv4 and IPv6
rules, two sessions and the alarms. A second run replaces targets and filter while the sessions use them. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `-var sandbox_region=<Region>`, the Region of your provider. The zones `a` and `b` are used.
- It costs money while it runs.
- It does not cover another account or a Gateway Load Balancer endpoint.

## AWS References

- Supported instance types: https://docs.aws.amazon.com/vpc/latest/mirroring/what-is-traffic-mirroring.html
- Nitro versions: https://docs.aws.amazon.com/ec2/latest/instancetypes/ec2-nitro-instances.html
- Targets: https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-targets.html
- Filters: https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-filters.html
- Limitations: https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-network-limitations.html
- Metrics: https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirror-cloudwatch.html
