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
