variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits and single -. A change makes a new load balancer."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$", var.application))
    error_message = "application must be non-empty and have only letters, digits and single -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits and single -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$", var.name))
    error_message = "name must be non-empty and have only letters, digits and single -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "type" {
  description = "application for HTTP and HTTPS, network for TCP, TLS, UDP and QUIC with fixed addresses, or gateway for firewall appliances. An input that does not fit the type stops the plan. A change makes a new load balancer."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["application", "network", "gateway"], var.type)
    error_message = "type must be application, network or gateway. Got \"${var.type}\"."
  }
}

variable "create_load_balancer" {
  description = "false makes only the target_groups, for example for a load balancer of another call or for network/vpc-lattice."
  type        = bool
  default     = true
  nullable    = false
}

variable "subnet_ids" {
  description = "Subnets of the load balancer, one for each zone, from network/vpc. application needs at least two. For network a subnet cannot be removed later without a new load balancer."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "subnet_ids must be subnet IDs, subnet-..."
  }

  validation {
    condition     = var.create_load_balancer ? length(var.subnet_ids) >= (var.type == "application" ? 2 : 1) : length(var.subnet_ids) == 0
    error_message = "subnet_ids needs at least two subnets for application and one for network and gateway, and none with create_load_balancer = false. Got ${length(var.subnet_ids)}."
  }
}

variable "fixed_addresses" {
  description = "Your own addresses of a network load balancer, in the order of subnet_ids: allocation_id of an Elastic IP with public = true, private_ip without it, and ipv6_address."
  type = list(object({
    allocation_id = optional(string, null)
    private_ip    = optional(string, null)
    ipv6_address  = optional(string, null)
  }))
  default  = []
  nullable = false

  validation {
    condition     = length(var.fixed_addresses) == 0 || var.type == "network" && length(var.fixed_addresses) == length(var.subnet_ids)
    error_message = "fixed_addresses works only with type network, and needs one entry for each subnet."
  }

  validation {
    condition     = alltrue([for address in var.fixed_addresses : var.public ? address.private_ip == null : address.allocation_id == null])
    error_message = "fixed_addresses takes allocation_id with public = true, and private_ip without it."
  }
}

variable "security_group_ids" {
  description = "Security groups from network/security-group. Needed for application. For network they are strongly recommended: without one at the start none can be added later. gateway has none."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "security_group_ids must be security group IDs, sg-..."
  }

  validation {
    condition     = !var.create_load_balancer || (var.type == "application" ? length(var.security_group_ids) >= 1 : var.type == "gateway" ? length(var.security_group_ids) == 0 : true)
    error_message = "security_group_ids needs at least one group with type application, and none with gateway."
  }
}

variable "public" {
  description = "Open the load balancer to the internet. false (default) gives it only private addresses. Your security groups still decide who gets in. A change makes a new load balancer."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.public || var.type != "gateway"
    error_message = "public does not work with type gateway."
  }
}

variable "vpc_id" {
  description = "VPC of the target groups, from network/vpc. A target group can name another one."
  type        = string
  default     = null

  validation {
    condition     = var.vpc_id == null ? true : can(regex("^vpc-[0-9a-f]{8,17}$", var.vpc_id))
    error_message = "vpc_id must be a VPC ID, vpc-... Got \"${coalesce(var.vpc_id, "null")}\"."
  }
}

variable "certificate_arn" {
  description = "Certificate of every HTTPS and TLS listener that has no own one, from security/acm in the same Region."
  type        = string
  default     = null

  validation {
    condition     = var.certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:(acm:[a-z0-9-]+:[0-9]{12}:certificate|iam::[0-9]{12}:server-certificate)/.+$", var.certificate_arn))
    error_message = "certificate_arn must be the ARN of a certificate. Got \"${coalesce(var.certificate_arn, "null")}\"."
  }
}

variable "ip_type" {
  description = "ipv4, or dualstack for IPv4 and IPv6. application also takes dualstack-without-public-ipv4, which saves the price of public IPv4 addresses."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(var.type == "application" ? ["ipv4", "dualstack", "dualstack-without-public-ipv4"] : ["ipv4", "dualstack"], var.ip_type)
    error_message = "ip_type must be ipv4 or dualstack, and with application also dualstack-without-public-ipv4. Got \"${var.ip_type}\"."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the load balancer while this is on. Set false and apply before you destroy it."
  type        = bool
  default     = true
  nullable    = false
}

variable "cross_zone" {
  description = "Send traffic to targets in every zone. An application load balancer always does. For network and gateway it is off by default, and traffic between zones costs money."
  type        = bool
  default     = null

  validation {
    condition     = var.cross_zone == null || var.type != "application"
    error_message = "cross_zone is always on for type application. Leave it out."
  }
}

variable "zonal_shift" {
  description = "Let AWS or you move traffic out of a broken zone. Needed for zonal_autoshift of network/arc."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.zonal_shift || var.type != "gateway"
    error_message = "zonal_shift does not work with type gateway."
  }
}

variable "reserved_capacity_units" {
  description = "Capacity that is ready before a big event. PAID for each hour. At least 100 for application, and 2750 for each zone for network. Raise the quota first, it is 0. Null reserves none."
  type        = number
  default     = null

  validation {
    condition     = var.reserved_capacity_units == null ? true : var.type != "gateway" && var.reserved_capacity_units >= (var.type == "network" ? 2750 * max(1, length(var.subnet_ids)) : 100)
    error_message = "reserved_capacity_units must be 100 or more for application, and 2750 or more for each subnet for network. It does not work with type gateway."
  }
}

variable "application_options" {
  description = "Settings only for type application. idle_timeout_seconds 60, keep_alive_seconds 3600, http2, drop_invalid_headers, desync_mode defensive, strictest or monitor, preserve_host_header, forwarded_for append, preserve or remove, forwarded_for_port, tls_headers, allow_when_waf_fails, and ipam_pool_id for public addresses from network/ipam."
  type = object({
    idle_timeout_seconds = optional(number, 60)
    keep_alive_seconds   = optional(number, 3600)
    http2                = optional(bool, true)
    drop_invalid_headers = optional(bool, true)
    desync_mode          = optional(string, "defensive")
    preserve_host_header = optional(bool, false)
    forwarded_for        = optional(string, "append")
    forwarded_for_port   = optional(bool, false)
    tls_headers          = optional(bool, false)
    allow_when_waf_fails = optional(bool, false)
    ipam_pool_id         = optional(string, null)
  })
  default = null

  validation {
    condition     = var.application_options == null || var.type == "application"
    error_message = "application_options works only with type application."
  }

  validation {
    condition     = try(var.application_options == null ? true : var.application_options.idle_timeout_seconds >= 1 && var.application_options.idle_timeout_seconds <= 4000 && var.application_options.keep_alive_seconds >= 60 && var.application_options.keep_alive_seconds <= 604800, false)
    error_message = "application_options.idle_timeout_seconds must be from 1 to 4000, and keep_alive_seconds from 60 to 604800."
  }

  validation {
    condition     = try(var.application_options == null ? true : contains(["defensive", "strictest", "monitor"], var.application_options.desync_mode) && contains(["append", "preserve", "remove"], var.application_options.forwarded_for), false)
    error_message = "application_options.desync_mode must be defensive, strictest or monitor, and forwarded_for append, preserve or remove."
  }
}

variable "network_options" {
  description = "Settings only for type network. zone_affinity: any_availability_zone, availability_zone_affinity or partial_availability_zone_affinity. check_private_link_traffic uses the security groups also for traffic of network/vpc-endpoint-service. extra_ips_per_subnet from 0 to 7, for more connections to the same target. ipv6_source_nat for UDP over IPv6."
  type = object({
    zone_affinity              = optional(string, "any_availability_zone")
    check_private_link_traffic = optional(bool, true)
    extra_ips_per_subnet       = optional(number, 0)
    ipv6_source_nat            = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.network_options == null || var.type == "network"
    error_message = "network_options works only with type network."
  }

  validation {
    condition     = try(var.network_options == null ? true : contains(["any_availability_zone", "availability_zone_affinity", "partial_availability_zone_affinity"], var.network_options.zone_affinity) && var.network_options.extra_ips_per_subnet >= 0 && var.network_options.extra_ips_per_subnet <= 7 && floor(var.network_options.extra_ips_per_subnet) == var.network_options.extra_ips_per_subnet, false)
    error_message = "network_options.zone_affinity must be any_availability_zone, availability_zone_affinity or partial_availability_zone_affinity, and extra_ips_per_subnet from 0 to 7."
  }

  validation {
    condition     = try(!var.network_options.ipv6_source_nat, true) || var.ip_type == "dualstack"
    error_message = "network_options.ipv6_source_nat needs ip_type dualstack."
  }
}

variable "logs" {
  description = "Logs to a bucket of storage/s3/standard, off by default. access: each request, for network only of TLS listeners. connection and health_check: only for application. Each takes bucket and prefix."
  type = object({
    access       = optional(object({ bucket = string, prefix = optional(string, null) }), null)
    connection   = optional(object({ bucket = string, prefix = optional(string, null) }), null)
    health_check = optional(object({ bucket = string, prefix = optional(string, null) }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.type != "gateway" || var.logs.access == null
    error_message = "logs do not work with type gateway. Use the flow logs of network/vpc."
  }

  validation {
    condition     = var.type == "application" || var.logs.connection == null && var.logs.health_check == null
    error_message = "logs.connection and logs.health_check work only with type application."
  }

  validation {
    condition     = alltrue([for log in values(var.logs) : try(log == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", log.bucket)) && (log.prefix == null || can(regex("^[^/].*[^/]$", log.prefix)) && !strcontains(log.prefix, "AWSLogs")), false)])
    error_message = "logs need the name of a bucket, and a prefix without / at its start or end and without AWSLogs."
  }
}

variable "target_groups" {
  description = "Where the traffic goes, by a key. target_type ip (default, for ECS and EKS), instance, lambda, or alb behind a network load balancer. port and protocol: HTTP by default for application, TCP for network; gateway always has GENEVE on 6081. targets are IDs, addresses or ARNs by a label; leave them out when ECS, EKS or compute/ec2 registers them. health_path is the path of the health check, and health_check changes the rest. The README has every field. A change of port, protocol, target_type or vpc_id makes a new group."
  type = map(object({
    target_type      = optional(string, "ip")
    port             = optional(number, null)
    protocol         = optional(string, null)
    protocol_version = optional(string, null)
    ip_type          = optional(string, null)
    vpc_id           = optional(string, null)
    targets = optional(map(object({
      id             = string
      port           = optional(number, null)
      zone           = optional(string, null)
      quic_server_id = optional(string, null)
    })), {})
    health_path = optional(string, null)
    health_check = optional(object({
      protocol            = optional(string, null)
      port                = optional(string, "traffic-port")
      status_codes        = optional(string, null)
      interval_seconds    = optional(number, null)
      timeout_seconds     = optional(number, null)
      healthy_threshold   = optional(number, 5)
      unhealthy_threshold = optional(number, 2)
      enabled             = optional(bool, null)
    }), {})
    draining_seconds = optional(number, 300)
    sticky = optional(object({
      seconds     = optional(number, 86400)
      cookie_name = optional(string, null)
      type        = optional(string, null)
    }), null)
    cross_zone                    = optional(bool, null)
    slow_start_seconds            = optional(number, 0)
    algorithm                     = optional(string, null)
    anomaly_mitigation            = optional(bool, false)
    multi_value_headers           = optional(bool, false)
    control_port                  = optional(number, null)
    preserve_client_ip            = optional(bool, null)
    proxy_protocol                = optional(bool, false)
    close_connections_on_draining = optional(bool, false)
    close_unhealthy_connections   = optional(bool, true)
    unhealthy_draining_seconds    = optional(number, 0)
    rebalance_flows               = optional(bool, false)
    minimum_healthy = optional(object({
      dns_count       = optional(number, null)
      dns_percent     = optional(number, null)
      routing_count   = optional(number, null)
      routing_percent = optional(number, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.target_groups : key if !can(regex("^[a-z][a-z0-9_-]*$", key))]) == 0
    error_message = "target_groups keys must start with a lowercase letter and have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !can(regex("^[a-z][a-z0-9_-]*$", key))])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !contains(var.type == "application" ? ["ip", "instance", "lambda"] : var.type == "network" ? ["ip", "instance", "alb"] : ["ip", "instance"], value.target_type)]) == 0
    error_message = "target_groups[*].target_type must be ip or instance, with application also lambda, and with network also alb. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !contains(var.type == "application" ? ["ip", "instance", "lambda"] : var.type == "network" ? ["ip", "instance", "alb"] : ["ip", "instance"], value.target_type)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if var.type != "gateway" && value.target_type != "lambda" ? value.port == null : value.port != null]) == 0
    error_message = "target_groups[*].port is needed, except with lambda and type gateway, which have none. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if var.type != "gateway" && value.target_type != "lambda" ? value.port == null : value.port != null])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.port == null ? true : value.port >= 1 && value.port <= 65535, false)]) == 0
    error_message = "target_groups[*].port must be from 1 to 65535. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.port == null ? true : value.port >= 1 && value.port <= 65535, false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.protocol == null ? true : contains(var.type == "application" ? ["HTTP", "HTTPS"] : var.type == "network" ? (value.target_type == "alb" ? ["TCP"] : ["TCP", "TLS", "UDP", "TCP_UDP", "QUIC", "TCP_QUIC"]) : [], value.protocol) && value.target_type != "lambda", false)]) == 0
    error_message = "target_groups[*].protocol must be HTTP or HTTPS with application, and TCP, TLS, UDP, TCP_UDP, QUIC or TCP_QUIC with network (alb: only TCP). lambda and gateway have none. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.protocol == null ? true : contains(var.type == "application" ? ["HTTP", "HTTPS"] : var.type == "network" ? (value.target_type == "alb" ? ["TCP"] : ["TCP", "TLS", "UDP", "TCP_UDP", "QUIC", "TCP_QUIC"]) : [], value.protocol) && value.target_type != "lambda", false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.protocol_version == null ? true : contains(["HTTP1", "HTTP2", "GRPC"], value.protocol_version) && var.type == "application" && value.target_type != "lambda", false)]) == 0
    error_message = "target_groups[*].protocol_version must be HTTP1, HTTP2 or GRPC, and works only with application. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.protocol_version == null ? true : contains(["HTTP1", "HTTP2", "GRPC"], value.protocol_version) && var.type == "application" && value.target_type != "lambda", false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if value.target_type != "lambda" && value.vpc_id == null && var.vpc_id == null]) == 0
    error_message = "target_groups need vpc_id, here or for the module, except with lambda. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if value.target_type != "lambda" && value.vpc_id == null && var.vpc_id == null])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.ip_type == null ? true : contains(["ipv4", "ipv6"], value.ip_type) && contains(["ip", "instance"], value.target_type), false)]) == 0
    error_message = "target_groups[*].ip_type must be ipv4 or ipv6, and works only with target_type ip and instance. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.ip_type == null ? true : contains(["ipv4", "ipv6"], value.ip_type) && contains(["ip", "instance"], value.target_type), false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if value.target_type == "lambda" && length(value.targets) > 1]) == 0
    error_message = "target_groups with lambda take one target. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if value.target_type == "lambda" && length(value.targets) > 1])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if length([for target in value.targets : target if value.target_type == "instance" && !can(regex("^i-[0-9a-f]{8,17}$", target.id)) || value.target_type == "lambda" && !can(regex("^arn:aws[a-z-]*:lambda:.+:function:.+$", target.id)) || value.target_type == "alb" && !can(regex("^arn:aws[a-z-]*:elasticloadbalancing:.+:loadbalancer/app/.+$", target.id)) || value.target_type == "ip" && !can(cidrhost("${target.id}/32", 0)) && !can(cidrhost("${target.id}/128", 0))]) > 0]) == 0
    error_message = "target_groups[*].targets[*].id must fit target_type: an address, i-..., the ARN of a function, or the ARN of an application load balancer. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if length([for target in value.targets : target if value.target_type == "instance" && !can(regex("^i-[0-9a-f]{8,17}$", target.id)) || value.target_type == "lambda" && !can(regex("^arn:aws[a-z-]*:lambda:.+:function:.+$", target.id)) || value.target_type == "alb" && !can(regex("^arn:aws[a-z-]*:elasticloadbalancing:.+:loadbalancer/app/.+$", target.id)) || value.target_type == "ip" && !can(cidrhost("${target.id}/32", 0)) && !can(cidrhost("${target.id}/128", 0))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if length([for target in value.targets : target if(target.quic_server_id != null) != contains(["QUIC", "TCP_QUIC"], value.protocol == null ? "" : value.protocol)]) > 0]) == 0
    error_message = "target_groups[*].targets[*].quic_server_id is needed with protocol QUIC and TCP_QUIC, and only there. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if length([for target in value.targets : target if(target.quic_server_id != null) != contains(["QUIC", "TCP_QUIC"], value.protocol == null ? "" : value.protocol)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if value.health_path != null && (!startswith(value.health_path, "/") || var.type != "application" && value.health_check.protocol == null && value.target_type != "alb")]) == 0
    error_message = "target_groups[*].health_path must start with /. With network and gateway also set health_check.protocol to HTTP or HTTPS. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if value.health_path != null && (!startswith(value.health_path, "/") || var.type != "application" && value.health_check.protocol == null && value.target_type != "alb")])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.health_check.protocol == null ? true : contains(var.type == "application" ? ["HTTP", "HTTPS"] : ["TCP", "HTTP", "HTTPS"], value.health_check.protocol) && value.target_type != "lambda", false)]) == 0
    error_message = "target_groups[*].health_check.protocol must be HTTP or HTTPS, and with network and gateway also TCP. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.health_check.protocol == null ? true : contains(var.type == "application" ? ["HTTP", "HTTPS"] : ["TCP", "HTTP", "HTTPS"], value.health_check.protocol) && value.target_type != "lambda", false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.health_check.healthy_threshold >= 2 && value.health_check.healthy_threshold <= 10 && value.health_check.unhealthy_threshold >= 2 && value.health_check.unhealthy_threshold <= 10 && (value.health_check.interval_seconds == null ? true : value.health_check.interval_seconds >= 5 && value.health_check.interval_seconds <= 300) && (value.health_check.timeout_seconds == null ? true : value.health_check.timeout_seconds >= 2 && value.health_check.timeout_seconds <= 120 && value.health_check.timeout_seconds < (value.health_check.interval_seconds == null ? (value.target_type == "lambda" ? 35 : 30) : value.health_check.interval_seconds)), false)]) == 0
    error_message = "target_groups[*].health_check thresholds must be from 2 to 10, interval_seconds from 5 to 300, and timeout_seconds from 2 to 120 and below the interval. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.health_check.healthy_threshold >= 2 && value.health_check.healthy_threshold <= 10 && value.health_check.unhealthy_threshold >= 2 && value.health_check.unhealthy_threshold <= 10 && (value.health_check.interval_seconds == null ? true : value.health_check.interval_seconds >= 5 && value.health_check.interval_seconds <= 300) && (value.health_check.timeout_seconds == null ? true : value.health_check.timeout_seconds >= 2 && value.health_check.timeout_seconds <= 120 && value.health_check.timeout_seconds < (value.health_check.interval_seconds == null ? (value.target_type == "lambda" ? 35 : 30) : value.health_check.interval_seconds)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if value.draining_seconds < 0 || value.draining_seconds > 3600 || value.unhealthy_draining_seconds < 0 || value.unhealthy_draining_seconds > 360000]) == 0
    error_message = "target_groups[*].draining_seconds must be from 0 to 3600, and unhealthy_draining_seconds from 0 to 360000. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if value.draining_seconds < 0 || value.draining_seconds > 3600 || value.unhealthy_draining_seconds < 0 || value.unhealthy_draining_seconds > 360000])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.sticky == null ? true : value.target_type != "lambda" && value.sticky.seconds >= 1 && value.sticky.seconds <= 604800 && (value.sticky.type == null ? true : contains(var.type == "application" ? ["lb_cookie", "app_cookie"] : var.type == "network" ? ["source_ip"] : ["source_ip_dest_ip", "source_ip_dest_ip_proto"], value.sticky.type)) && (value.sticky.cookie_name == null || var.type == "application"), false)]) == 0
    error_message = "target_groups[*].sticky takes seconds from 1 to 604800 and, with application, cookie_name of your app. type must be lb_cookie or app_cookie with application, source_ip with network, and source_ip_dest_ip or source_ip_dest_ip_proto with gateway. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.sticky == null ? true : value.target_type != "lambda" && value.sticky.seconds >= 1 && value.sticky.seconds <= 604800 && (value.sticky.type == null ? true : contains(var.type == "application" ? ["lb_cookie", "app_cookie"] : var.type == "network" ? ["source_ip"] : ["source_ip_dest_ip", "source_ip_dest_ip_proto"], value.sticky.type)) && (value.sticky.cookie_name == null || var.type == "application"), false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if var.type != "application" && (value.slow_start_seconds != 0 || value.algorithm != null || value.anomaly_mitigation || value.multi_value_headers || value.control_port != null)]) == 0
    error_message = "slow_start_seconds, algorithm, anomaly_mitigation, multi_value_headers and control_port of target_groups work only with application. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if var.type != "application" && (value.slow_start_seconds != 0 || value.algorithm != null || value.anomaly_mitigation || value.multi_value_headers || value.control_port != null)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if !try(value.slow_start_seconds == 0 || value.slow_start_seconds >= 30 && value.slow_start_seconds <= 900 && value.algorithm != "least_outstanding_requests" && value.algorithm != "weighted_random", false) || !try(value.algorithm == null ? !value.anomaly_mitigation : contains(["round_robin", "least_outstanding_requests", "weighted_random"], value.algorithm) && (!value.anomaly_mitigation || value.algorithm == "weighted_random"), false)]) == 0
    error_message = "target_groups[*].algorithm must be round_robin, least_outstanding_requests or weighted_random. slow_start_seconds is 0 or from 30 to 900 and needs round_robin, and anomaly_mitigation needs weighted_random. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if !try(value.slow_start_seconds == 0 || value.slow_start_seconds >= 30 && value.slow_start_seconds <= 900 && value.algorithm != "least_outstanding_requests" && value.algorithm != "weighted_random", false) || !try(value.algorithm == null ? !value.anomaly_mitigation : contains(["round_robin", "least_outstanding_requests", "weighted_random"], value.algorithm) && (!value.anomaly_mitigation || value.algorithm == "weighted_random"), false)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if var.type != "network" && (value.preserve_client_ip != null || value.proxy_protocol || value.close_connections_on_draining || !value.close_unhealthy_connections || value.unhealthy_draining_seconds != 0)]) == 0
    error_message = "preserve_client_ip, proxy_protocol, close_connections_on_draining, close_unhealthy_connections and unhealthy_draining_seconds of target_groups work only with network. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if var.type != "network" && (value.preserve_client_ip != null || value.proxy_protocol || value.close_connections_on_draining || !value.close_unhealthy_connections || value.unhealthy_draining_seconds != 0)])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if var.type != "gateway" && value.rebalance_flows]) == 0
    error_message = "target_groups[*].rebalance_flows works only with gateway. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if var.type != "gateway" && value.rebalance_flows])}."
  }

  validation {
    condition     = length([for key, value in var.target_groups : key if var.type == "gateway" && value.minimum_healthy != null]) == 0
    error_message = "target_groups[*].minimum_healthy does not work with gateway. Invalid keys: ${join(", ", [for key, value in var.target_groups : key if var.type == "gateway" && value.minimum_healthy != null])}."
  }
}

variable "listeners" {
  description = "What the load balancer listens to, by a key. port and protocol: HTTPS by default with application, TCP with network. gateway has one listener without them. Exactly one action: forward_to, a key of target_groups or an ARN; forward_weights, several with a weight; redirect; or response. login (Cognito) or jwt comes before it. rules send some requests elsewhere, by priority, hosts, paths, methods, headers, query and source_cidr_blocks. An HTTP listener may only redirect or respond, unless allow_plain_http = true. ecs_release = true: ECS moves the traffic between two target groups, and Terraform never sets it back. The README has every field."
  type = map(object({
    port                  = optional(number, null)
    protocol              = optional(string, null)
    certificate_arn       = optional(string, null)
    more_certificate_arns = optional(map(string), {})
    tls_policy            = optional(string, "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09")
    allow_plain_http      = optional(bool, false)
    alpn_policy           = optional(string, null)
    tcp_idle_seconds      = optional(number, null)
    client_certificates = optional(object({
      trust_store           = optional(string, null)
      trust_store_arn       = optional(string, null)
      only_pass_on          = optional(bool, false)
      ignore_expiry         = optional(bool, false)
      advertise_authorities = optional(bool, false)
    }), null)
    response_headers = optional(object({
      strict_transport_security = optional(string, null)
      content_security_policy   = optional(string, null)
      x_frame_options           = optional(string, null)
      x_content_type_options    = optional(string, null)
      allow_origin              = optional(string, null)
      allow_methods             = optional(string, null)
      allow_headers             = optional(string, null)
      allow_credentials         = optional(string, null)
      expose_headers            = optional(string, null)
      max_age                   = optional(string, null)
      hide_server               = optional(bool, true)
    }), {})
    request_header_names = optional(map(string), {})
    forward_to           = optional(string, null)
    forward_weights      = optional(map(number), null)
    ecs_release          = optional(bool, false)
    sticky_seconds       = optional(number, null)
    redirect = optional(object({
      host      = optional(string, "#{host}")
      path      = optional(string, "/#{path}")
      port      = optional(string, "#{port}")
      protocol  = optional(string, "#{protocol}")
      query     = optional(string, "#{query}")
      permanent = optional(bool, true)
    }), null)
    response = optional(object({
      status       = number
      content_type = optional(string, "text/plain")
      body         = optional(string, null)
    }), null)
    login = optional(object({
      user_pool_arn    = string
      client_id        = string
      domain           = string
      scope            = optional(string, "openid")
      without_login    = optional(string, "authenticate")
      session_seconds  = optional(number, 604800)
      session_cookie   = optional(string, null)
      extra_parameters = optional(map(string), {})
    }), null)
    jwt = optional(object({
      issuer   = string
      jwks_url = string
      claims = optional(map(object({
        format = optional(string, "single-string")
        values = list(string)
      })), {})
    }), null)
    rules = optional(map(object({
      priority           = number
      hosts              = optional(list(string), [])
      paths              = optional(list(string), [])
      methods            = optional(list(string), [])
      headers            = optional(map(list(string)), {})
      query              = optional(list(object({ key = optional(string, null), value = string })), [])
      source_cidr_blocks = optional(list(string), [])
      host_patterns      = optional(list(string), [])
      path_patterns      = optional(list(string), [])
      ip_version         = optional(string, null)
      rewrite_path       = optional(object({ pattern = string, replacement = string }), null)
      rewrite_host       = optional(object({ pattern = string, replacement = string }), null)
      forward_to         = optional(string, null)
      forward_weights    = optional(map(number), null)
      ecs_release        = optional(bool, false)
      sticky_seconds     = optional(number, null)
      redirect = optional(object({
        host      = optional(string, "#{host}")
        path      = optional(string, "/#{path}")
        port      = optional(string, "#{port}")
        protocol  = optional(string, "#{protocol}")
        query     = optional(string, "#{query}")
        permanent = optional(bool, true)
      }), null)
      response = optional(object({
        status       = number
        content_type = optional(string, "text/plain")
        body         = optional(string, null)
      }), null)
      login = optional(object({
        user_pool_arn    = string
        client_id        = string
        domain           = string
        scope            = optional(string, "openid")
        without_login    = optional(string, "authenticate")
        session_seconds  = optional(number, 604800)
        session_cookie   = optional(string, null)
        extra_parameters = optional(map(string), {})
      }), null)
      jwt = optional(object({
        issuer   = string
        jwks_url = string
        claims = optional(map(object({
          format = optional(string, "single-string")
          values = list(string)
        })), {})
      }), null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.listeners : key if !can(regex("^[a-z][a-z0-9_-]*$", key))]) == 0
    error_message = "listeners keys must start with a lowercase letter and have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key, value in var.listeners : key if !can(regex("^[a-z][a-z0-9_-]*$", key))])}."
  }

  validation {
    condition     = length(var.listeners) == 0 || var.create_load_balancer
    error_message = "listeners need create_load_balancer = true."
  }

  validation {
    condition     = var.type != "gateway" || length(var.listeners) <= 1
    error_message = "A gateway load balancer has one listener. Got ${length(var.listeners)}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type == "gateway" ? value.port != null || value.protocol != null : !try(value.port >= 1 && value.port <= 65535, false)]) == 0
    error_message = "listeners[*].port must be from 1 to 65535. With gateway leave out port and protocol. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type == "gateway" ? value.port != null || value.protocol != null : !try(value.port >= 1 && value.port <= 65535, false)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if !try(value.protocol == null ? true : contains(var.type == "application" ? ["HTTP", "HTTPS"] : ["TCP", "TLS", "UDP", "TCP_UDP", "QUIC", "TCP_QUIC"], value.protocol), false)]) == 0
    error_message = "listeners[*].protocol must be HTTP or HTTPS with application, and TCP, TLS, UDP, TCP_UDP, QUIC or TCP_QUIC with network. Invalid keys: ${join(", ", [for key, value in var.listeners : key if !try(value.protocol == null ? true : contains(var.type == "application" ? ["HTTP", "HTTPS"] : ["TCP", "TLS", "UDP", "TCP_UDP", "QUIC", "TCP_QUIC"], value.protocol), false)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if(value.protocol == null ? var.type == "application" : contains(["HTTPS", "TLS"], value.protocol)) ? value.certificate_arn == null && var.certificate_arn == null : value.certificate_arn != null || length(value.more_certificate_arns) > 0]) == 0
    error_message = "listeners with HTTPS and TLS need certificate_arn, here or for the module. Other listeners take none. Invalid keys: ${join(", ", [for key, value in var.listeners : key if(value.protocol == null ? var.type == "application" : contains(["HTTPS", "TLS"], value.protocol)) ? value.certificate_arn == null && var.certificate_arn == null : value.certificate_arn != null || length(value.more_certificate_arns) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if !can(regex("^ELBSecurityPolicy-TLS13-1-[23]-", value.tls_policy))]) == 0
    error_message = "listeners[*].tls_policy must be a policy with TLS 1.2 or 1.3 as the lowest version: ELBSecurityPolicy-TLS13-1-2-... or ELBSecurityPolicy-TLS13-1-3-... Invalid keys: ${join(", ", [for key, value in var.listeners : key if !can(regex("^ELBSecurityPolicy-TLS13-1-[23]-", value.tls_policy))])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if length([for given in [x.forward_to != null, x.forward_weights != null, x.redirect != null, x.response != null] : given if given]) != 1]) > 0]) == 0
    error_message = "listeners and their rules need exactly one of forward_to, forward_weights, redirect and response. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if length([for given in [x.forward_to != null, x.forward_weights != null, x.redirect != null, x.response != null] : given if given]) != 1]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if x.forward_to == null ? false : !startswith(x.forward_to, "arn:") && !contains(keys(var.target_groups), x.forward_to)]) > 0 || length([for x in concat([value], values(value.rules)) : 1 if x.forward_weights == null ? false : length([for group in keys(x.forward_weights) : group if !startswith(group, "arn:") && !contains(keys(var.target_groups), group)]) > 0]) > 0]) == 0
    error_message = "listeners name a target group that is not a key of target_groups and not an ARN. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if x.forward_to == null ? false : !startswith(x.forward_to, "arn:") && !contains(keys(var.target_groups), x.forward_to)]) > 0 || length([for x in concat([value], values(value.rules)) : 1 if x.forward_weights == null ? false : length([for group in keys(x.forward_weights) : group if !startswith(group, "arn:") && !contains(keys(var.target_groups), group)]) > 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if x.forward_weights == null ? false : length(x.forward_weights) < 1 || length(x.forward_weights) > 5 || length([for weight in values(x.forward_weights) : weight if weight < 0 || weight > 999]) > 0]) > 0 || length([for x in concat([value], values(value.rules)) : 1 if !try(x.sticky_seconds == null ? true : x.sticky_seconds >= 1 && x.sticky_seconds <= 604800 && x.forward_weights != null, false)]) > 0]) == 0
    error_message = "forward_weights takes 1 to 5 target groups with a weight from 0 to 999, and sticky_seconds from 1 to 604800 only with it. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if x.forward_weights == null ? false : length(x.forward_weights) < 1 || length(x.forward_weights) > 5 || length([for weight in values(x.forward_weights) : weight if weight < 0 || weight > 999]) > 0]) > 0 || length([for x in concat([value], values(value.rules)) : 1 if !try(x.sticky_seconds == null ? true : x.sticky_seconds >= 1 && x.sticky_seconds <= 604800 && x.forward_weights != null, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type != "application" && (length([for x in concat([value], values(value.rules)) : 1 if x.redirect != null || x.response != null || x.login != null || x.jwt != null]) > 0)]) == 0
    error_message = "redirect, response, login and jwt work only with application. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type != "application" && (length([for x in concat([value], values(value.rules)) : 1 if x.redirect != null || x.response != null || x.login != null || x.jwt != null]) > 0)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type == "gateway" && value.forward_weights != null]) == 0
    error_message = "forward_weights does not work with gateway. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type == "gateway" && value.forward_weights != null])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if value.protocol == "HTTP" && !value.allow_plain_http && (length([for x in concat([value], values(value.rules)) : 1 if x.forward_to != null || x.forward_weights != null]) > 0)]) == 0
    error_message = "An HTTP listener that forwards sends everything without encryption. Use HTTPS, or set allow_plain_http = true on purpose. Invalid keys: ${join(", ", [for key, value in var.listeners : key if value.protocol == "HTTP" && !value.allow_plain_http && (length([for x in concat([value], values(value.rules)) : 1 if x.forward_to != null || x.forward_weights != null]) > 0)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if value.protocol == "HTTP" && (length([for x in concat([value], values(value.rules)) : 1 if x.login != null || x.jwt != null]) > 0)]) == 0
    error_message = "login and jwt need an HTTPS listener. Invalid keys: ${join(", ", [for key, value in var.listeners : key if value.protocol == "HTTP" && (length([for x in concat([value], values(value.rules)) : 1 if x.login != null || x.jwt != null]) > 0)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if x.login != null && x.jwt != null]) > 0]) == 0
    error_message = "An action takes login or jwt, not both. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if x.login != null && x.jwt != null]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.login == null ? true : can(regex("^arn:aws[a-z-]*:cognito-idp:.+:userpool/.+$", x.login.user_pool_arn)) && contains(["authenticate", "allow", "deny"], x.login.without_login) && x.login.session_seconds >= 1 && x.login.session_seconds <= 604800 && length(x.login.extra_parameters) <= 10, false)]) > 0]) == 0
    error_message = "login needs the ARN of a Cognito user pool, without_login authenticate, allow or deny, session_seconds from 1 to 604800, and at most 10 extra_parameters. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.login == null ? true : can(regex("^arn:aws[a-z-]*:cognito-idp:.+:userpool/.+$", x.login.user_pool_arn)) && contains(["authenticate", "allow", "deny"], x.login.without_login) && x.login.session_seconds >= 1 && x.login.session_seconds <= 604800 && length(x.login.extra_parameters) <= 10, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.jwt == null ? true : startswith(x.jwt.issuer, "https://") && startswith(x.jwt.jwks_url, "https://") && alltrue([for name, claim in x.jwt.claims : contains(["single-string", "string-array", "space-separated-values"], claim.format) && !contains(["exp", "iss", "nbf", "iat"], name)]), false)]) > 0]) == 0
    error_message = "jwt needs issuer and jwks_url with https://. The format of a claim is single-string, string-array or space-separated-values, and exp, iss, nbf and iat are always checked. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.jwt == null ? true : startswith(x.jwt.issuer, "https://") && startswith(x.jwt.jwks_url, "https://") && alltrue([for name, claim in x.jwt.claims : contains(["single-string", "string-array", "space-separated-values"], claim.format) && !contains(["exp", "iss", "nbf", "iat"], name)]), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.redirect == null ? true : contains(["HTTP", "HTTPS", "#{protocol}"], x.redirect.protocol) && startswith(x.redirect.path, "/") && (x.redirect.port == "#{port}" || can(regex("^[0-9]{1,5}$", x.redirect.port))) && !(x.redirect.host == "#{host}" && x.redirect.path == "/#{path}" && x.redirect.port == "#{port}" && x.redirect.protocol == "#{protocol}" && x.redirect.query == "#{query}"), false)]) > 0]) == 0
    error_message = "redirect must change something, or it never ends. protocol is HTTP or HTTPS, path starts with /, and port is a number. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.redirect == null ? true : contains(["HTTP", "HTTPS", "#{protocol}"], x.redirect.protocol) && startswith(x.redirect.path, "/") && (x.redirect.port == "#{port}" || can(regex("^[0-9]{1,5}$", x.redirect.port))) && !(x.redirect.host == "#{host}" && x.redirect.path == "/#{path}" && x.redirect.port == "#{port}" && x.redirect.protocol == "#{protocol}" && x.redirect.query == "#{query}"), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.response == null ? true : (x.response.status >= 200 && x.response.status < 300 || x.response.status >= 400 && x.response.status < 600) && contains(["text/plain", "text/css", "text/html", "application/javascript", "application/json"], x.response.content_type) && length(coalesce(x.response.body, "-")) <= 1024, false)]) > 0]) == 0
    error_message = "response.status must be 2xx, 4xx or 5xx, content_type text/plain, text/css, text/html, application/javascript or application/json, and body at most 1024 characters. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for x in concat([value], values(value.rules)) : 1 if !try(x.response == null ? true : (x.response.status >= 200 && x.response.status < 300 || x.response.status >= 400 && x.response.status < 600) && contains(["text/plain", "text/css", "text/html", "application/javascript", "application/json"], x.response.content_type) && length(coalesce(x.response.body, "-")) <= 1024, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if value.client_certificates == null ? false : var.type != "application" || value.protocol == "HTTP" || (value.client_certificates.only_pass_on ? value.client_certificates.trust_store != null || value.client_certificates.trust_store_arn != null : (value.client_certificates.trust_store != null) == (value.client_certificates.trust_store_arn != null))]) == 0
    error_message = "client_certificates works only with HTTPS listeners, and needs trust_store or trust_store_arn, or only_pass_on = true without them. Invalid keys: ${join(", ", [for key, value in var.listeners : key if value.client_certificates == null ? false : var.type != "application" || value.protocol == "HTTP" || (value.client_certificates.only_pass_on ? value.client_certificates.trust_store != null || value.client_certificates.trust_store_arn != null : (value.client_certificates.trust_store != null) == (value.client_certificates.trust_store_arn != null))])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if !try(value.client_certificates.trust_store == null ? true : contains(keys(var.trust_stores), value.client_certificates.trust_store), value.client_certificates == null)]) == 0
    error_message = "client_certificates.trust_store must be a key of trust_stores. Invalid keys: ${join(", ", [for key, value in var.listeners : key if !try(value.client_certificates.trust_store == null ? true : contains(keys(var.trust_stores), value.client_certificates.trust_store), value.client_certificates == null)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type != "application" && (length([for name, header in value.response_headers : name if name != "hide_server" && header != null]) > 0 || length(value.request_header_names) > 0 || value.allow_plain_http)]) == 0
    error_message = "response_headers, request_header_names and allow_plain_http work only with application. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type != "application" && (length([for name, header in value.response_headers : name if name != "hide_server" && header != null]) > 0 || length(value.request_header_names) > 0 || value.allow_plain_http)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length(setsubtract(keys(value.request_header_names), ["client_certificate", "client_certificate_issuer", "client_certificate_leaf", "client_certificate_serial_number", "client_certificate_subject", "client_certificate_validity", "tls_version", "tls_cipher_suite"])) > 0 || length(value.request_header_names) > 0 && value.protocol == "HTTP"]) == 0
    error_message = "request_header_names keys must be client_certificate, client_certificate_issuer, client_certificate_leaf, client_certificate_serial_number, client_certificate_subject, client_certificate_validity, tls_version or tls_cipher_suite, on an HTTPS listener. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length(setsubtract(keys(value.request_header_names), ["client_certificate", "client_certificate_issuer", "client_certificate_leaf", "client_certificate_serial_number", "client_certificate_subject", "client_certificate_validity", "tls_version", "tls_cipher_suite"])) > 0 || length(value.request_header_names) > 0 && value.protocol == "HTTP"])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if !try(value.alpn_policy == null ? true : value.protocol == "TLS" && contains(["HTTP1Only", "HTTP2Only", "HTTP2Optional", "HTTP2Preferred", "None"], value.alpn_policy), false)]) == 0
    error_message = "listeners[*].alpn_policy works only with TLS, and must be HTTP1Only, HTTP2Only, HTTP2Optional, HTTP2Preferred or None. Invalid keys: ${join(", ", [for key, value in var.listeners : key if !try(value.alpn_policy == null ? true : value.protocol == "TLS" && contains(["HTTP1Only", "HTTP2Only", "HTTP2Optional", "HTTP2Preferred", "None"], value.alpn_policy), false)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if !try(value.tcp_idle_seconds == null ? true : value.tcp_idle_seconds >= 60 && value.tcp_idle_seconds <= 6000 && (var.type == "gateway" || var.type == "network" && contains(["TCP"], value.protocol == null ? "TCP" : value.protocol)), false)]) == 0
    error_message = "listeners[*].tcp_idle_seconds must be from 60 to 6000, and works only with TCP listeners of network and with gateway. Invalid keys: ${join(", ", [for key, value in var.listeners : key if !try(value.tcp_idle_seconds == null ? true : value.tcp_idle_seconds >= 60 && value.tcp_idle_seconds <= 6000 && (var.type == "gateway" || var.type == "network" && contains(["TCP"], value.protocol == null ? "TCP" : value.protocol)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type == "gateway" && length(value.rules) > 0]) == 0
    error_message = "rules do not work with gateway. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type == "gateway" && length(value.rules) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if value.ecs_release && (var.type != "network" || value.forward_to == null && value.forward_weights == null) || length([for rule in values(value.rules) : rule if rule.ecs_release && (var.type != "application" || rule.forward_to == null && rule.forward_weights == null)]) > 0]) == 0
    error_message = "ecs_release needs forward_to or forward_weights, on a rule with application and on the listener itself with network. Invalid keys: ${join(", ", [for key, value in var.listeners : key if value.ecs_release && (var.type != "network" || value.forward_to == null && value.forward_weights == null) || length([for rule in values(value.rules) : rule if rule.ecs_release && (var.type != "application" || rule.forward_to == null && rule.forward_weights == null)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length(distinct([for rule in values(value.rules) : rule.priority])) != length(value.rules) || length([for rule in values(value.rules) : rule if rule.priority < 1 || rule.priority > 50000]) > 0]) == 0
    error_message = "rules[*].priority must be from 1 to 50000, and unique in the listener. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length(distinct([for rule in values(value.rules) : rule.priority])) != length(value.rules) || length([for rule in values(value.rules) : rule if rule.priority < 1 || rule.priority > 50000]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if length([for name in keys(value.rules) : name if !can(regex("^[a-z][a-z0-9_-]*$", name))]) > 0]) == 0
    error_message = "rules keys must start with a lowercase letter and have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key, value in var.listeners : key if length([for name in keys(value.rules) : name if !can(regex("^[a-z][a-z0-9_-]*$", name))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type == "application" && length([for rule in values(value.rules) : rule if length(rule.hosts) + length(rule.paths) + length(rule.methods) + length(rule.headers) + length(rule.query) + length(rule.source_cidr_blocks) + length(rule.host_patterns) + length(rule.path_patterns) == 0 || length(rule.hosts) > 0 && length(rule.host_patterns) > 0 || length(rule.paths) > 0 && length(rule.path_patterns) > 0 || rule.ip_version != null]) > 0]) == 0
    error_message = "rules need at least one of hosts, paths, methods, headers, query and source_cidr_blocks. host_patterns and path_patterns are regular expressions in place of hosts and paths. ip_version is for network. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type == "application" && length([for rule in values(value.rules) : rule if length(rule.hosts) + length(rule.paths) + length(rule.methods) + length(rule.headers) + length(rule.query) + length(rule.source_cidr_blocks) + length(rule.host_patterns) + length(rule.path_patterns) == 0 || length(rule.hosts) > 0 && length(rule.host_patterns) > 0 || length(rule.paths) > 0 && length(rule.path_patterns) > 0 || rule.ip_version != null]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type == "application" && length([for rule in values(value.rules) : rule if length(rule.hosts) + length(rule.paths) + length(rule.methods) + length(flatten(values(rule.headers))) + length(rule.query) + length(rule.source_cidr_blocks) + length(rule.host_patterns) + length(rule.path_patterns) > 5]) > 0]) == 0
    error_message = "rules take at most 5 values each: hosts, paths, methods, headers, query, source_cidr_blocks, host_patterns and path_patterns together. For more, write a second rule. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type == "application" && length([for rule in values(value.rules) : rule if length(rule.hosts) + length(rule.paths) + length(rule.methods) + length(flatten(values(rule.headers))) + length(rule.query) + length(rule.source_cidr_blocks) + length(rule.host_patterns) + length(rule.path_patterns) > 5]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.listeners : key if var.type == "network" && length([for rule in values(value.rules) : rule if !contains(["ipv4", "ipv6"], rule.ip_version == null ? "" : rule.ip_version) || length(rule.hosts) + length(rule.paths) + length(rule.methods) + length(rule.headers) + length(rule.query) + length(rule.source_cidr_blocks) + length(rule.host_patterns) + length(rule.path_patterns) > 0 || rule.rewrite_path != null || rule.rewrite_host != null]) > 0]) == 0
    error_message = "rules of a network load balancer take only ip_version, ipv4 or ipv6. Invalid keys: ${join(", ", [for key, value in var.listeners : key if var.type == "network" && length([for rule in values(value.rules) : rule if !contains(["ipv4", "ipv6"], rule.ip_version == null ? "" : rule.ip_version) || length(rule.hosts) + length(rule.paths) + length(rule.methods) + length(rule.headers) + length(rule.query) + length(rule.source_cidr_blocks) + length(rule.host_patterns) + length(rule.path_patterns) > 0 || rule.rewrite_path != null || rule.rewrite_host != null]) > 0])}."
  }
}

variable "redirect_http" {
  description = "Add a listener on port 80 that sends visitors to HTTPS. Only when an HTTPS listener exists and no listener has port 80. Your security group must allow port 80 for it."
  type        = bool
  default     = true
  nullable    = false
}

variable "trust_stores" {
  description = "Certificate authorities whose client certificates you accept, by a key, for client_certificates of listeners: bucket and key of a PEM file in S3, version, and revocations, lists of withdrawn certificates in S3. PAID for each hour in use."
  type = map(object({
    bucket  = string
    key     = string
    version = optional(string, null)
    revocations = optional(map(object({
      bucket  = string
      key     = string
      version = optional(string, null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.trust_stores : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.bucket) == 0 || length(value.key) == 0]) == 0
    error_message = "trust_stores keys must start with a lowercase letter and have only lowercase letters, digits and -, and bucket and key must not be empty. Invalid keys: ${join(", ", [for key, value in var.trust_stores : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.bucket) == 0 || length(value.key) == 0])}."
  }

  validation {
    condition     = length(var.trust_stores) == 0 || var.type == "application"
    error_message = "trust_stores work only with type application."
  }
}

variable "global_accelerator_account_ids" {
  description = "Other AWS accounts whose Global Accelerator may send traffic to this load balancer. They use the output global_accelerator_attachment_arn as attachment_arn in network/global-accelerator. Not for type gateway."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.global_accelerator_account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "global_accelerator_account_ids must be 12-digit account IDs. Got ${join(", ", var.global_accelerator_account_ids)}."
  }

  validation {
    condition     = length(var.global_accelerator_account_ids) == 0 || var.type != "gateway" && var.create_load_balancer
    error_message = "global_accelerator_account_ids needs a load balancer of the type application or network that this call makes."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. The keys depend on the type: see the README. disabled skips single keys, thresholds changes a default."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
