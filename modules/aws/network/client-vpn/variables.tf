variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>. It names the endpoint, the log group and the alarms."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 200
    error_message = "The rendered name <application>-<environment>-<name> must be at most 200 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9+=._:/ @-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9+=._:/ @-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "server_certificate_arn" {
  description = "ARN of the certificate of the endpoint in ACM, in the same account and Region, with an RSA key of 2048 bits. Create it with security/acm, or import your own."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", var.server_certificate_arn))
    error_message = "server_certificate_arn must be the ARN of an ACM certificate. Got \"${var.server_certificate_arn}\"."
  }
}

variable "client_cidr" {
  description = "IPv4 range that connected people get their address from, /12 to /22. It must not overlap with the VPC or with any network in routes. Changing it replaces the endpoint."
  type        = string
  nullable    = false

  validation {
    condition = try(
      !strcontains(var.client_cidr, ":") && cidrsubnet(var.client_cidr, 0, 0) == var.client_cidr &&
      tonumber(split("/", var.client_cidr)[1]) >= 12 && tonumber(split("/", var.client_cidr)[1]) <= 22,
      false
    )
    error_message = "client_cidr must be an IPv4 network address from /12 to /22, such as 172.16.0.0/22. Got \"${var.client_cidr}\"."
  }
}

variable "ip_types" {
  description = "Use IPv6 next to IPv4. endpoint = dual-stack lets people connect over IPv6 from their provider. traffic = dual-stack also sends IPv6 through the VPN, with an address from AWS: the subnets then need IPv6 ranges, and routes and authorization_rules can have IPv6 networks. Null is ipv4. A change replaces the endpoint. To go back, write ipv4: null changes nothing."
  type = object({
    endpoint = optional(string, null)
    traffic  = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for type in values(var.ip_types) : type == null ? true : contains(["ipv4", "dual-stack"], type)])
    error_message = "ip_types.endpoint and ip_types.traffic must be ipv4 or dual-stack. Got ${jsonencode(var.ip_types)}."
  }
}

variable "authentication" {
  description = "How people sign in. saml: provider_arn, the IAM SAML provider of your login provider, and self_service_provider_arn, a second one for the self-service portal if the login provider takes only one reply URL per app. certificate: root_certificate_chain_arn, a certificate in ACM from your own certificate authority. active_directory: directory_id from Directory Service. Use one, or certificate together with saml or active_directory; people then need both. Any change replaces the endpoint."
  type = object({
    saml = optional(object({
      provider_arn              = string
      self_service_provider_arn = optional(string, null)
    }), null)
    certificate = optional(object({
      root_certificate_chain_arn = string
    }), null)
    active_directory = optional(object({
      directory_id = string
    }), null)
  })
  nullable = false

  validation {
    condition     = var.authentication.saml != null || var.authentication.certificate != null || var.authentication.active_directory != null
    error_message = "authentication needs saml, certificate or active_directory."
  }

  validation {
    condition     = var.authentication.saml == null || var.authentication.active_directory == null
    error_message = "authentication takes saml or active_directory, not both. AWS allows certificate together with one of them."
  }

  validation {
    condition     = var.authentication.saml == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:saml-provider/[A-Za-z0-9._-]+$", var.authentication.saml.provider_arn)), false)
    error_message = "authentication.saml.provider_arn must be the ARN of an IAM SAML provider."
  }

  validation {
    condition     = try(var.authentication.saml.self_service_provider_arn, null) == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:saml-provider/[A-Za-z0-9._-]+$", var.authentication.saml.self_service_provider_arn)), false)
    error_message = "authentication.saml.self_service_provider_arn must be the ARN of an IAM SAML provider."
  }

  validation {
    condition     = var.authentication.certificate == null || try(can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", var.authentication.certificate.root_certificate_chain_arn)), false)
    error_message = "authentication.certificate.root_certificate_chain_arn must be the ARN of an ACM certificate."
  }

  validation {
    condition     = var.authentication.active_directory == null || try(can(regex("^d-[0-9a-f]{10}$", var.authentication.active_directory.directory_id)), false)
    error_message = "authentication.active_directory.directory_id must be the ID of a directory, such as d-0123456789."
  }
}

variable "vpc" {
  description = "Connect the endpoint to a VPC: id; subnet_ids, one subnet per zone by a label that you choose, at least two or one with allow_single_zone, each /27 or larger; security_group_ids, 1 to 5 groups of that VPC whose outbound rules say what connected people can reach. Set this or transit_gateway. Changing to the other one replaces the endpoint."
  type = object({
    id                 = string
    subnet_ids         = map(string)
    security_group_ids = list(string)
  })
  default = null

  validation {
    condition     = (var.vpc == null) != (var.transit_gateway == null)
    error_message = "Set exactly one of vpc and transit_gateway."
  }

  validation {
    condition     = var.vpc == null || try(can(regex("^vpc-[0-9a-f]{8,17}$", var.vpc.id)), false)
    error_message = "vpc.id must be the ID of a VPC, such as vpc-0123456789abcdef0."
  }

  validation {
    condition     = var.vpc == null || try(length(var.vpc.subnet_ids) >= (var.allow_single_zone ? 1 : 2), false)
    error_message = "vpc.subnet_ids needs subnets in at least two zones, or one with allow_single_zone = true."
  }

  validation {
    condition     = var.vpc == null || try(alltrue([for key, id in var.vpc.subnet_ids : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))]), false)
    error_message = "vpc.subnet_ids labels must have only letters, digits and _ . -, at most 64, such as eu-central-1a."
  }

  validation {
    condition = var.vpc == null || try(
      alltrue([for id in values(var.vpc.subnet_ids) : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) &&
      length(distinct(values(var.vpc.subnet_ids))) == length(var.vpc.subnet_ids),
      false
    )
    error_message = "vpc.subnet_ids must be different subnet IDs, such as subnet-0123456789abcdef0."
  }

  validation {
    condition     = var.vpc == null || try(length(var.vpc.security_group_ids) >= 1 && length(var.vpc.security_group_ids) <= 5 && alltrue([for id in var.vpc.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]), false)
    error_message = "vpc.security_group_ids must be 1 to 5 security group IDs, such as sg-0123456789abcdef0."
  }
}

variable "transit_gateway" {
  description = "Connect the endpoint to a transit gateway instead of a VPC: id, and availability_zones, 2 to 5 zone names. The hub needs its own cidr_blocks, and takes the attachment in attachments with type client-vpn. No security groups work here. Set this or vpc. Any change, also of the zones, replaces the endpoint."
  type = object({
    id                 = string
    availability_zones = set(string)
  })
  default = null

  validation {
    condition     = var.transit_gateway == null || try(can(regex("^tgw-[0-9a-f]{8,17}$", var.transit_gateway.id)), false)
    error_message = "transit_gateway.id must be the ID of a transit gateway, such as tgw-0123456789abcdef0."
  }

  validation {
    condition = var.transit_gateway == null || try(
      length(var.transit_gateway.availability_zones) >= 2 && length(var.transit_gateway.availability_zones) <= 5 &&
      alltrue([for zone in var.transit_gateway.availability_zones : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", zone))]),
      false
    )
    error_message = "transit_gateway.availability_zones must be 2 to 5 zone names, such as eu-central-1a."
  }
}

variable "authorization_rules" {
  description = "Who can reach which network, by a key that you choose. cidr, the network; group_id, the group of the SAML login provider as it sends it, or the SID of the Active Directory group; all_users = true opens it for everybody who can sign in. None by default, so nobody reaches anything. The most specific cidr wins."
  type = map(object({
    cidr        = string
    group_id    = optional(string, null)
    all_users   = optional(bool, false)
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.authorization_rules) : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))])
    error_message = "authorization_rules keys must have only letters, digits and _ . -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.authorization_rules) : key if !can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.authorization_rules) : rule != null])
    error_message = "authorization_rules entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, rule in var.authorization_rules : key if rule == null])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.authorization_rules : rule == null || try((!strcontains(rule.cidr, ":") || var.ip_types.traffic == "dual-stack") && cidrsubnet(rule.cidr, 0, 0) == rule.cidr, false)])
    error_message = "authorization_rules[*].cidr must be an IPv4 network address, such as 10.0.0.0/16. IPv6 needs ip_types.traffic = \"dual-stack\". Invalid keys: ${join(", ", [for key, rule in var.authorization_rules : key if !(rule == null || try((!strcontains(rule.cidr, ":") || var.ip_types.traffic == "dual-stack") && cidrsubnet(rule.cidr, 0, 0) == rule.cidr, false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.authorization_rules : rule == null || try((rule.group_id != null) != (rule.all_users == true), false)])
    error_message = "authorization_rules[*] need exactly one of group_id and all_users = true. Invalid keys: ${join(", ", [for key, rule in var.authorization_rules : key if !(rule == null || try((rule.group_id != null) != (rule.all_users == true), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.authorization_rules : try(rule.group_id, null) == null || try(can(regex("^[^,]{1,255}$", rule.group_id)), false)])
    error_message = "authorization_rules[*].group_id must be 1 to 255 characters without a comma. Invalid keys: ${join(", ", [for key, rule in var.authorization_rules : key if !(try(rule.group_id, null) == null || try(can(regex("^[^,]{1,255}$", rule.group_id)), false))])}."
  }

  validation {
    condition     = var.authentication.saml != null || var.authentication.active_directory != null || alltrue([for rule in values(var.authorization_rules) : try(rule.group_id, null) == null])
    error_message = "authorization_rules[*].group_id needs saml or active_directory: certificates have no groups. Use all_users = true."
  }

  validation {
    condition     = var.authentication.active_directory == null || alltrue([for rule in values(var.authorization_rules) : try(rule.group_id, null) == null || can(regex("^S-[0-9]+(-[0-9]+)+$", rule.group_id))])
    error_message = "With active_directory, authorization_rules[*].group_id must be the SID of the group, such as S-1-5-21-1111111111-2222222222-3333333333-1104, not its name."
  }

  validation {
    condition     = length(distinct([for key, rule in var.authorization_rules : try("${rule.cidr},${coalesce(rule.group_id, "*")}", key)])) == length(var.authorization_rules)
    error_message = "authorization_rules must not repeat the same cidr for the same group."
  }
}

variable "routes" {
  description = "Networks that connected people can be sent to, by a key that you choose: cidr. In a VPC, AWS adds the route to the VPC itself, so write only other networks, and 0.0.0.0/0 for the internet; the module adds each route to every subnet. With a transit gateway, write every network. A route gives no access without an authorization rule."
  type = map(object({
    cidr        = string
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.routes) : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))])
    error_message = "routes keys must have only letters, digits and _ . -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.routes) : key if !can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route != null])
    error_message = "routes entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, route in var.routes : key if route == null])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : route == null || try((!strcontains(route.cidr, ":") || var.ip_types.traffic == "dual-stack") && cidrsubnet(route.cidr, 0, 0) == route.cidr, false)])
    error_message = "routes[*].cidr must be an IPv4 network address, such as 10.10.0.0/16. IPv6 needs ip_types.traffic = \"dual-stack\". Invalid keys: ${join(", ", [for key, route in var.routes : key if !(route == null || try((!strcontains(route.cidr, ":") || var.ip_types.traffic == "dual-stack") && cidrsubnet(route.cidr, 0, 0) == route.cidr, false))])}."
  }

  validation {
    condition     = length(distinct([for key, route in var.routes : try(route.cidr, key)])) == length(var.routes)
    error_message = "routes[*].cidr must be different in every entry."
  }

  validation {
    condition = alltrue([
      for route in values(var.routes) : try(
        route.cidr == "0.0.0.0/0" ||
        cidrhost("${split("/", route.cidr)[0]}/${min(tonumber(split("/", route.cidr)[1]), tonumber(split("/", var.client_cidr)[1]))}", 0) !=
        cidrhost("${split("/", var.client_cidr)[0]}/${min(tonumber(split("/", route.cidr)[1]), tonumber(split("/", var.client_cidr)[1]))}", 0),
        true
      )
    ])
    error_message = "routes[*].cidr must not overlap with client_cidr ${var.client_cidr}."
  }
}

variable "split_tunnel" {
  description = "Only traffic for the networks of the route table goes through the VPN, and the device keeps its own internet. false sends everything through the VPN, and then needs a route and a rule for 0.0.0.0/0 to reach the internet."
  type        = bool
  default     = true
  nullable    = false
}

variable "session_timeout_hours" {
  description = "Longest time of one connection: 8, 10, 12 or 24 hours."
  type        = number
  default     = 12
  nullable    = false

  validation {
    condition     = contains([8, 10, 12, 24], var.session_timeout_hours)
    error_message = "session_timeout_hours must be 8, 10, 12 or 24. Got ${var.session_timeout_hours}."
  }
}

variable "disconnect_on_session_timeout" {
  description = "End the connection after session_timeout_hours, so the person signs in again. false lets the client connect again by itself."
  type        = bool
  default     = true
  nullable    = false
}

variable "client_route_enforcement" {
  description = "The AWS client puts the routes of the VPN back when something on the device changes them, so traffic cannot go past the VPN. Needs the AWS client 5.2.0 or newer on Windows, macOS or Ubuntu."
  type        = bool
  default     = false
  nullable    = false
}

variable "login_banner" {
  description = "Text that the AWS client shows after somebody connects, at most 1400 characters. No banner by default."
  type        = string
  default     = null

  validation {
    condition     = var.login_banner == null ? true : length(var.login_banner) >= 1 && length(var.login_banner) <= 1400
    error_message = "login_banner must be 1 to 1400 characters, or null."
  }
}

variable "dns_servers" {
  description = "Up to two IPv4 addresses of DNS servers that connected devices use. Empty keeps the DNS server of the device. For private names of a VPC, give its resolver, the second address of the VPC range."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.dns_servers) <= 2 && length(distinct(var.dns_servers)) == length(var.dns_servers)
    error_message = "dns_servers takes at most two different addresses. Got ${length(var.dns_servers)}."
  }

  validation {
    condition     = alltrue([for address in var.dns_servers : can(cidrnetmask("${address}/32"))])
    error_message = "dns_servers must be IPv4 addresses. Got: ${join(", ", [for address in var.dns_servers : coalesce(address, "null")])}."
  }
}

variable "transport_protocol" {
  description = "udp is faster. tcp gets through more networks. Changing it replaces the endpoint."
  type        = string
  default     = "udp"
  nullable    = false

  validation {
    condition     = contains(["udp", "tcp"], var.transport_protocol)
    error_message = "transport_protocol must be udp or tcp. Got \"${var.transport_protocol}\"."
  }
}

variable "vpn_port" {
  description = "Port of the endpoint: 443, which most networks let out, or 1194. The client file holds the port."
  type        = number
  default     = 443
  nullable    = false

  validation {
    condition     = contains([443, 1194], var.vpn_port)
    error_message = "vpn_port must be 443 or 1194. Got ${var.vpn_port}."
  }
}

variable "self_service_portal" {
  description = "A web page of AWS where people sign in and download the client and their client file. Only with saml or active_directory, and not together with certificate."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.self_service_portal || var.authentication.certificate == null
    error_message = "self_service_portal does not work with certificate authentication. Use saml or active_directory alone."
  }

  validation {
    condition     = var.self_service_portal || try(var.authentication.saml.self_service_provider_arn, null) == null
    error_message = "authentication.saml.self_service_provider_arn is used only with self_service_portal = true."
  }
}

variable "client_connect" {
  description = "A Lambda function that allows or refuses each new connection, after sign-in: lambda_arn. Its name must start with AWSClientVPN-, in the same account and Region. When it fails, the connection is refused. Create it with compute/lambda."
  type = object({
    lambda_arn = string
  })
  default = null

  validation {
    condition     = var.client_connect == null || try(can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:AWSClientVPN-[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", var.client_connect.lambda_arn)), false)
    error_message = "client_connect.lambda_arn must be the ARN of a Lambda function whose name starts with AWSClientVPN-."
  }
}

variable "connection_logs" {
  description = "Logs of who connected, when and from where, in a CloudWatch log group that the module creates. Off by default. retention_in_days is 3."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.connection_logs.retention_in_days)
    error_message = "connection_logs.retention_in_days must be 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.connection_logs.retention_in_days}."
  }
}

variable "encryption" {
  description = "Encryption of the log group of connection_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log group. Needed only when connection_logs.create is true and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.connection_logs.create && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when connection_logs.create is true and encryption is customer_key."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. With their own threshold: idp_certificate_expiry (saml, days left, 30), crl_expiry (certificate, days left, 14), client_connect_errors (client_connect, failures in 5 minutes, 1). Only with an entry in thresholds: authentication_failures (in 5 minutes), active_connections. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["idp_certificate_expiry", "crl_expiry", "client_connect_errors", "authentication_failures", "active_connections"])) == 0
    error_message = "alarms.thresholds and alarms.disabled allow idp_certificate_expiry, crl_expiry, client_connect_errors, authentication_failures and active_connections. Unknown: ${join(", ", setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["idp_certificate_expiry", "crl_expiry", "client_connect_errors", "authentication_failures", "active_connections"]))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Invalid keys: ${join(", ", [for key, threshold in var.alarms.thresholds : key if !try(threshold >= 0, false)])}."
  }

  validation {
    condition = alltrue([
      var.authentication.saml != null || !contains(keys(var.alarms.thresholds), "idp_certificate_expiry"),
      var.authentication.certificate != null || !contains(keys(var.alarms.thresholds), "crl_expiry"),
      var.client_connect != null || !contains(keys(var.alarms.thresholds), "client_connect_errors"),
    ])
    error_message = "alarms.thresholds has an alarm that cannot exist: idp_certificate_expiry needs saml, crl_expiry needs certificate, client_connect_errors needs client_connect."
  }

  validation {
    condition     = !var.alarms.create || var.authentication.saml != null || var.authentication.certificate != null || var.client_connect != null || length(var.alarms.thresholds) > 0
    error_message = "alarms.create = true with active_directory alone needs authentication_failures or active_connections in alarms.thresholds."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}

variable "allow_single_zone" {
  description = "Allow only one zone in vpc.subnet_ids. Each zone has a price by the hour, so one is enough for dev. When this zone fails, nobody can connect."
  type        = bool
  default     = false
  nullable    = false
}
