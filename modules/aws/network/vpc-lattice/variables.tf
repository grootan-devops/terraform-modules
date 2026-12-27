variable "application" {
  description = "First part of the name <application>-<environment>-<name>. A change replaces everything in this call."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.application))
    error_message = "application must have only lowercase letters, digits and single hyphens between them. Got \"${var.application}\"."
  }

  validation {
    condition     = !contains(["svc", "tg", "rgw", "rcfg"], split("-", var.application)[0])
    error_message = "application must not start with svc-, tg-, rgw- or rcfg-, which AWS reserves for IDs. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces everything in this call."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>, which the service network gets. Services, gateways and resources add their label. A change replaces everything in this call."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name must have only lowercase letters, digits and single hyphens between them. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 63
    error_message = "The rendered name <application>-<environment>-<name> must be at most 63 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "service_network" {
  description = "The network that brings callers and services together, usually of the platform team. Leave it out if you only add to a network of another call or account. auth_type AWS_IAM checks every request. access says who may call; empty means this account. vpcs: the VPCs of this account whose apps may call. other_services and other_resources: services and databases that this call does not make, by ID, or by ARN if another account shares them. The services and resources of this call join by themselves. See the README for every field."
  type = object({
    auth_type = optional(string, "AWS_IAM")
    access = optional(object({
      organization_ids = optional(list(string), [])
      account_ids      = optional(list(string), [])
      principal_arns   = optional(list(string), [])
    }), {})
    auth_policy_json = optional(string, null)
    vpcs = optional(map(object({
      vpc_id             = string
      security_group_ids = list(string)
      private_dns = optional(object({
        enabled    = optional(bool, true)
        preference = optional(string, "VERIFIED_DOMAINS_ONLY")
        domains    = optional(set(string), [])
      }), {})
    })), {})
    other_services = optional(map(string), {})
    other_resources = optional(map(object({
      id                  = string
      private_dns_enabled = optional(bool, null)
    })), {})
  })
  default = null

  validation {
    condition     = var.service_network == null ? true : try(contains(["AWS_IAM", "NONE"], var.service_network.auth_type), false)
    error_message = "service_network: auth_type must be AWS_IAM or NONE."
  }

  validation {
    condition     = var.service_network == null ? true : try(alltrue([for id in var.service_network.access.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)
    error_message = "service_network: access.organization_ids must be organization IDs such as o-exampleorgid."
  }

  validation {
    condition     = var.service_network == null ? true : try(alltrue([for id in var.service_network.access.account_ids : can(regex("^[0-9]{12}$", id))]), false)
    error_message = "service_network: access.account_ids must be a list of 12-digit account IDs."
  }

  validation {
    condition     = var.service_network == null ? true : try(alltrue([for arn in var.service_network.access.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[^*?]+$", arn))]), false)
    error_message = "service_network: access.principal_arns must be a list of ARNs of IAM roles or users, without wildcards. For a whole account use account_ids."
  }

  validation {
    condition     = var.service_network == null ? true : try(var.service_network.auth_type == "AWS_IAM" || (length(var.service_network.access.organization_ids) == 0 && length(var.service_network.access.account_ids) + length(var.service_network.access.principal_arns) == 0), false)
    error_message = "service_network: access works only with auth_type AWS_IAM. With NONE nothing is checked. Leave access out, or use AWS_IAM."
  }

  validation {
    condition     = var.service_network == null ? true : try(var.service_network.auth_policy_json == null ? true : can(jsondecode(var.service_network.auth_policy_json).Statement), false)
    error_message = "service_network: auth_policy_json must be a policy document in JSON with a Statement."
  }

  validation {
    condition     = var.service_network == null ? true : try(var.service_network.auth_policy_json == null ? true : var.service_network.auth_type == "AWS_IAM" && length(var.service_network.access.organization_ids) == 0 && length(var.service_network.access.account_ids) + length(var.service_network.access.principal_arns) == 0, false)
    error_message = "service_network: auth_policy_json replaces access and works only with auth_type AWS_IAM. Leave access out, and use AWS_IAM."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 60, false)])
    error_message = "service_network.vpcs labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens, at most 60. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 60, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(can(regex("^vpc-[0-9a-f]+$", entry.vpc_id)), false)])
    error_message = "service_network.vpcs: vpc_id must be a VPC ID such as vpc-0123456789abcdef0. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try(can(regex("^vpc-[0-9a-f]+$", entry.vpc_id)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(length(entry.security_group_ids) <= 5 && alltrue([for id in entry.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]), false)])
    error_message = "service_network.vpcs: security_group_ids must be a list of at most 5 security group IDs. Write [] to let everything in the VPC use the network. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try(length(entry.security_group_ids) <= 5 && alltrue([for id in entry.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(contains(["VERIFIED_DOMAINS_ONLY", "ALL_DOMAINS", "VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS", "SPECIFIED_DOMAINS_ONLY"], entry.private_dns.preference), false)])
    error_message = "service_network.vpcs: private_dns.preference must be VERIFIED_DOMAINS_ONLY, ALL_DOMAINS, VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS or SPECIFIED_DOMAINS_ONLY. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try(contains(["VERIFIED_DOMAINS_ONLY", "ALL_DOMAINS", "VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS", "SPECIFIED_DOMAINS_ONLY"], entry.private_dns.preference), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try((length(entry.private_dns.domains) > 0) == strcontains(entry.private_dns.preference, "SPECIFIED"), false)])
    error_message = "service_network.vpcs: private_dns.domains is needed with VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS and SPECIFIED_DOMAINS_ONLY, and must be left out with the others. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try((length(entry.private_dns.domains) > 0) == strcontains(entry.private_dns.preference, "SPECIFIED"), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(length(entry.private_dns.domains) <= 10 && alltrue([for domain in entry.private_dns.domains : can(regex("^(\\*\\.)?([a-z0-9_-]+\\.)+[a-z0-9-]+$", domain))]), false)])
    error_message = "service_network.vpcs: private_dns.domains takes at most 10 names such as db.example.com or *.example.com. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try(length(entry.private_dns.domains) <= 10 && alltrue([for domain in entry.private_dns.domains : can(regex("^(\\*\\.)?([a-z0-9_-]+\\.)+[a-z0-9-]+$", domain))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(entry.private_dns.enabled || (entry.private_dns.preference == "VERIFIED_DOMAINS_ONLY" && length(entry.private_dns.domains) == 0), false)])
    error_message = "service_network.vpcs: private_dns.preference and domains work only with private_dns.enabled = true. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : key if !try(entry.private_dns.enabled || (entry.private_dns.preference == "VERIFIED_DOMAINS_ONLY" && length(entry.private_dns.domains) == 0), false)])}."
  }

  validation {
    condition     = length(distinct([for key, entry in(var.service_network == null ? {} : var.service_network.vpcs) : try(entry.vpc_id, key)])) == length((var.service_network == null ? {} : var.service_network.vpcs))
    error_message = "service_network.vpcs names a VPC twice. A VPC can be in one service network only."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.other_services) : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 60, false)])
    error_message = "service_network.other_services labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens, at most 60. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.other_services) : key if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 60, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.other_services) : try(can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:service/)?svc-[0-9a-z]+$", entry)), false)])
    error_message = "service_network.other_services must be IDs (svc-...) or ARNs of VPC Lattice services. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.other_services) : key if !try(can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:service/)?svc-[0-9a-z]+$", entry)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.other_resources) : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 60, false)])
    error_message = "service_network.other_resources labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens, at most 60. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.other_resources) : key if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 60, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in(var.service_network == null ? {} : var.service_network.other_resources) : try(can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:resourceconfiguration/)?rcfg-[0-9a-z]+$", entry.id)), false)])
    error_message = "service_network.other_resources: id must be an ID (rcfg-...) or ARN of a VPC Lattice resource configuration. Invalid keys: ${join(", ", [for key, entry in(var.service_network == null ? {} : var.service_network.other_resources) : key if !try(can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:resourceconfiguration/)?rcfg-[0-9a-z]+$", entry.id)), false)])}."
  }

  validation {
    condition     = length(distinct([for key, id in(var.service_network == null ? {} : var.service_network.other_services) : try(reverse(split("/", id))[0], key)])) == length((var.service_network == null ? {} : var.service_network.other_services))
    error_message = "service_network.other_services names a service twice. AWS allows each service once in a network."
  }

  validation {
    condition     = length(distinct([for key, entry in(var.service_network == null ? {} : var.service_network.other_resources) : try(reverse(split("/", entry.id))[0], key)])) == length((var.service_network == null ? {} : var.service_network.other_resources))
    error_message = "service_network.other_resources names a resource twice. AWS allows each resource once in a network."
  }
}

variable "services" {
  description = "HTTP services of this call, by a label of your choice, usually of the app teams. listeners says on which port a service listens and where the requests go, target_groups what answers: containers, servers, a function or a load balancer. auth_type, access and auth_policy_json say who may call this service; empty means this account. custom_domain is your own name for it. The service joins the service_network of this call, unless join_service_network is false, and the other_service_networks: label to ID, or ARN if another account shares the network. See the README for every field."
  type = map(object({
    auth_type = optional(string, "AWS_IAM")
    access = optional(object({
      organization_ids = optional(list(string), [])
      account_ids      = optional(list(string), [])
      principal_arns   = optional(list(string), [])
    }), {})
    auth_policy_json     = optional(string, null)
    idle_timeout_seconds = optional(number, 60)
    custom_domain = optional(object({
      name            = string
      certificate_arn = optional(string, null)
      route53         = optional(object({ zone_id = string }), null)
    }), null)
    target_groups = optional(map(object({
      type                 = string
      vpc_id               = optional(string, null)
      port                 = optional(number, null)
      protocol             = optional(string, null)
      protocol_version     = optional(string, null)
      ip_address_type      = optional(string, null)
      lambda_event_version = optional(string, null)
      targets = optional(map(object({
        id   = string
        port = optional(number, null)
      })), {})
      health_check = optional(object({
        enabled             = optional(bool, true)
        path                = optional(string, "/")
        port                = optional(number, null)
        protocol            = optional(string, null)
        protocol_version    = optional(string, "HTTP1")
        success_codes       = optional(string, "200")
        interval_seconds    = optional(number, 30)
        timeout_seconds     = optional(number, 5)
        healthy_threshold   = optional(number, 5)
        unhealthy_threshold = optional(number, 2)
      }), null)
    })), {})
    listeners = map(object({
      protocol       = optional(string, "HTTPS")
      port           = optional(number, null)
      forward        = optional(map(number), {})
      fixed_response = optional(number, null)
      rules = optional(map(object({
        priority            = number
        path_prefix         = optional(string, null)
        path_exact          = optional(string, null)
        path_case_sensitive = optional(bool, true)
        method              = optional(string, null)
        headers = optional(map(object({
          exact          = optional(string, null)
          prefix         = optional(string, null)
          contains       = optional(string, null)
          case_sensitive = optional(bool, false)
        })), {})
        forward        = optional(map(number), {})
        fixed_response = optional(number, null)
      })), {})
    }))
    join_service_network   = optional(bool, true)
    other_service_networks = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, entry in var.services : try(entry != null && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 40, false)])
    error_message = "services labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens, and <application>-<environment>-<name>-<label> must be at most 40 characters. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(entry != null && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 40, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(!contains(keys((var.service_network == null ? {} : var.service_network.other_services)), key), false)])
    error_message = "services and service_network.other_services must not use the same label. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(!contains(keys((var.service_network == null ? {} : var.service_network.other_services)), key), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(contains(["AWS_IAM", "NONE"], entry.auth_type), false)])
    error_message = "services: auth_type must be AWS_IAM or NONE. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(contains(["AWS_IAM", "NONE"], entry.auth_type), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(alltrue([for id in entry.access.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)])
    error_message = "services: access.organization_ids must be organization IDs such as o-exampleorgid. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(alltrue([for id in entry.access.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(alltrue([for id in entry.access.account_ids : can(regex("^[0-9]{12}$", id))]), false)])
    error_message = "services: access.account_ids must be a list of 12-digit account IDs. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(alltrue([for id in entry.access.account_ids : can(regex("^[0-9]{12}$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(alltrue([for arn in entry.access.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[^*?]+$", arn))]), false)])
    error_message = "services: access.principal_arns must be a list of ARNs of IAM roles or users, without wildcards. For a whole account use account_ids. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(alltrue([for arn in entry.access.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[^*?]+$", arn))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(entry.auth_type == "AWS_IAM" || (length(entry.access.organization_ids) == 0 && length(entry.access.account_ids) + length(entry.access.principal_arns) == 0), false)])
    error_message = "services: access works only with auth_type AWS_IAM. With NONE nothing is checked. Leave access out, or use AWS_IAM. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(entry.auth_type == "AWS_IAM" || (length(entry.access.organization_ids) == 0 && length(entry.access.account_ids) + length(entry.access.principal_arns) == 0), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(entry.auth_policy_json == null ? true : can(jsondecode(entry.auth_policy_json).Statement), false)])
    error_message = "services: auth_policy_json must be a policy document in JSON with a Statement. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(entry.auth_policy_json == null ? true : can(jsondecode(entry.auth_policy_json).Statement), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(entry.auth_policy_json == null ? true : entry.auth_type == "AWS_IAM" && length(entry.access.organization_ids) == 0 && length(entry.access.account_ids) + length(entry.access.principal_arns) == 0, false)])
    error_message = "services: auth_policy_json replaces access and works only with auth_type AWS_IAM. Leave access out, and use AWS_IAM. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(entry.auth_policy_json == null ? true : entry.auth_type == "AWS_IAM" && length(entry.access.organization_ids) == 0 && length(entry.access.account_ids) + length(entry.access.principal_arns) == 0, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(entry.idle_timeout_seconds >= 60 && entry.idle_timeout_seconds <= 600 && floor(entry.idle_timeout_seconds) == entry.idle_timeout_seconds, false)])
    error_message = "services: idle_timeout_seconds must be a whole number from 60 to 600. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(entry.idle_timeout_seconds >= 60 && entry.idle_timeout_seconds <= 600 && floor(entry.idle_timeout_seconds) == entry.idle_timeout_seconds, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(entry.custom_domain == null ? true : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", entry.custom_domain.name)) && length(entry.custom_domain.name) <= 253, false)])
    error_message = "services: custom_domain.name must be a DNS name such as orders.example.com, in lowercase. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(entry.custom_domain == null ? true : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", entry.custom_domain.name)) && length(entry.custom_domain.name) <= 253, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(try(entry.custom_domain.certificate_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-z-]+$", entry.custom_domain.certificate_arn)), false)])
    error_message = "services: custom_domain.certificate_arn must be the ARN of an ACM certificate. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(try(entry.custom_domain.certificate_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-z-]+$", entry.custom_domain.certificate_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(try(entry.custom_domain.route53, null) == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", entry.custom_domain.route53.zone_id)), false)])
    error_message = "services: custom_domain.route53.zone_id must be the ID of a Route 53 hosted zone. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(try(entry.custom_domain.route53, null) == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", entry.custom_domain.route53.zone_id)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try((entry.custom_domain == null ? true : entry.custom_domain.route53 == null) || length([for other in values(var.services) : other if try(other.custom_domain.route53 != null && other.custom_domain.name == entry.custom_domain.name, false)]) == 1, false)])
    error_message = "services: two services with custom_domain.route53 have the same custom_domain.name. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try((entry.custom_domain == null ? true : entry.custom_domain.route53 == null) || length([for other in values(var.services) : other if try(other.custom_domain.route53 != null && other.custom_domain.name == entry.custom_domain.name, false)]) == 1, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(alltrue([for label, id in entry.other_service_networks : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && length(label) <= 60 && can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:servicenetwork/)?sn-[0-9a-z]+$", id))]), false)])
    error_message = "services: other_service_networks needs labels with only lowercase letters, digits and single hyphens, at most 60, and an ID (sn-...) or ARN of a service network. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(alltrue([for label, id in entry.other_service_networks : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && length(label) <= 60 && can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:servicenetwork/)?sn-[0-9a-z]+$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(length(distinct([for label, id in entry.other_service_networks : reverse(split("/", id))[0]])) == length(entry.other_service_networks), false)])
    error_message = "services: other_service_networks names a network twice. AWS allows each service once in a network. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(length(distinct([for label, id in entry.other_service_networks : reverse(split("/", id))[0]])) == length(entry.other_service_networks), false)])}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 40, false)] if service != null]))
    error_message = "services[*].target_groups labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens, at most 40. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 40, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(contains(["INSTANCE", "IP", "LAMBDA", "ALB"], entry.type), false)] if service != null]))
    error_message = "services[*].target_groups: type must be INSTANCE, IP, LAMBDA or ALB. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(contains(["INSTANCE", "IP", "LAMBDA", "ALB"], entry.type), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.type == "LAMBDA" ? entry.vpc_id == null : can(regex("^vpc-[0-9a-f]+$", entry.vpc_id)), false)] if service != null]))
    error_message = "services[*].target_groups: INSTANCE, IP and ALB need vpc_id, such as vpc-0123456789abcdef0. LAMBDA takes none. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.type == "LAMBDA" ? entry.vpc_id == null : can(regex("^vpc-[0-9a-f]+$", entry.vpc_id)), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.type == "LAMBDA" ? entry.port == null && entry.protocol == null && entry.protocol_version == null : true, false)] if service != null]))
    error_message = "services[*].target_groups: LAMBDA takes no port, protocol and protocol_version. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.type == "LAMBDA" ? entry.port == null && entry.protocol == null && entry.protocol_version == null : true, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.protocol == null || contains(["HTTPS", "HTTP", "TCP"], entry.protocol), false)] if service != null]))
    error_message = "services[*].target_groups: protocol must be HTTPS, HTTP or TCP. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.protocol == null || contains(["HTTPS", "HTTP", "TCP"], entry.protocol), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.port == null ? true : entry.port >= 1 && entry.port <= 65535 && floor(entry.port) == entry.port, false)] if service != null]))
    error_message = "services[*].target_groups: port must be from 1 to 65535. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.port == null ? true : entry.port >= 1 && entry.port <= 65535 && floor(entry.port) == entry.port, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.protocol_version == null ? true : contains(["HTTP1", "HTTP2", "GRPC"], entry.protocol_version) && entry.protocol != "TCP" && (entry.protocol_version == "HTTP1" || contains(["INSTANCE", "IP"], entry.type)), false)] if service != null]))
    error_message = "services[*].target_groups: protocol_version must be HTTP1, HTTP2 or GRPC. HTTP2 and GRPC work only for INSTANCE and IP, and TCP takes none. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.protocol_version == null ? true : contains(["HTTP1", "HTTP2", "GRPC"], entry.protocol_version) && entry.protocol != "TCP" && (entry.protocol_version == "HTTP1" || contains(["INSTANCE", "IP"], entry.type)), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.ip_address_type == null || (entry.type == "IP" && contains(["IPV4", "IPV6"], entry.ip_address_type)), false)] if service != null]))
    error_message = "services[*].target_groups: ip_address_type must be IPV4 or IPV6, and only type IP takes it. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.ip_address_type == null || (entry.type == "IP" && contains(["IPV4", "IPV6"], entry.ip_address_type)), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.lambda_event_version == null || (entry.type == "LAMBDA" && contains(["V1", "V2"], entry.lambda_event_version)), false)] if service != null]))
    error_message = "services[*].target_groups: lambda_event_version must be V1 or V2, and only type LAMBDA takes it. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.lambda_event_version == null || (entry.type == "LAMBDA" && contains(["V1", "V2"], entry.lambda_event_version)), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(alltrue([for label in keys(entry.targets) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label))]), false)] if service != null]))
    error_message = "services[*].target_groups: the labels in targets must start with a lowercase letter and have only lowercase letters, digits and single hyphens. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(alltrue([for label in keys(entry.targets) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label))]), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(!contains(["LAMBDA", "ALB"], entry.type) || length(entry.targets) <= 1, false)] if service != null]))
    error_message = "services[*].target_groups: LAMBDA and ALB take one target. Use one target group for each function or load balancer. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(!contains(["LAMBDA", "ALB"], entry.type) || length(entry.targets) <= 1, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(alltrue([for target in values(entry.targets) : can(regex({ INSTANCE = "^i-[0-9a-f]+$", IP = "^[0-9a-f.:]+$", LAMBDA = "^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_-]+)?$", ALB = "^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/app/.+$" }[entry.type], target.id))]), false)] if service != null]))
    error_message = "services[*].target_groups: the id of a target must be an instance ID for INSTANCE, an IP address for IP, and the ARN of the function or application load balancer for LAMBDA and ALB. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(alltrue([for target in values(entry.targets) : can(regex({ INSTANCE = "^i-[0-9a-f]+$", IP = "^[0-9a-f.:]+$", LAMBDA = "^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_-]+)?$", ALB = "^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/app/.+$" }[entry.type], target.id))]), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(alltrue([for target in values(entry.targets) : target.port == null ? true : entry.type != "LAMBDA" && target.port >= 1 && target.port <= 65535 && floor(target.port) == target.port]), false)] if service != null]))
    error_message = "services[*].target_groups: the port of a target must be from 1 to 65535. LAMBDA takes none. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(alltrue([for target in values(entry.targets) : target.port == null ? true : entry.type != "LAMBDA" && target.port >= 1 && target.port <= 65535 && floor(target.port) == target.port]), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.health_check == null || contains(["INSTANCE", "IP"], entry.type), false)] if service != null]))
    error_message = "services[*].target_groups: health_check works only for INSTANCE and IP. For ALB set it on the load balancer. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.health_check == null || contains(["INSTANCE", "IP"], entry.type), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.health_check == null ? true : (entry.health_check.protocol == null || contains(["HTTPS", "HTTP"], entry.health_check.protocol)) && contains(["HTTP1", "HTTP2"], entry.health_check.protocol_version) && can(regex("^/[a-zA-Z0-9@:%_+.~#?&/=-]*$", entry.health_check.path)) && can(regex("^[2-4][0-9]{2}(-[2-4][0-9]{2})?(,[2-4][0-9]{2}(-[2-4][0-9]{2})?)*$", entry.health_check.success_codes)), false)] if service != null]))
    error_message = "services[*].target_groups: health_check needs protocol HTTPS or HTTP, protocol_version HTTP1 or HTTP2, a path that starts with /, and success_codes from 200 to 499 such as 200,202 or 200-299. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.health_check == null ? true : (entry.health_check.protocol == null || contains(["HTTPS", "HTTP"], entry.health_check.protocol)) && contains(["HTTP1", "HTTP2"], entry.health_check.protocol_version) && can(regex("^/[a-zA-Z0-9@:%_+.~#?&/=-]*$", entry.health_check.path)) && can(regex("^[2-4][0-9]{2}(-[2-4][0-9]{2})?(,[2-4][0-9]{2}(-[2-4][0-9]{2})?)*$", entry.health_check.success_codes)), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.target_groups : try(entry.health_check == null ? true : entry.health_check.interval_seconds >= 5 && entry.health_check.interval_seconds <= 300 && entry.health_check.timeout_seconds >= 1 && entry.health_check.timeout_seconds <= 120 && entry.health_check.healthy_threshold >= 2 && entry.health_check.healthy_threshold <= 10 && entry.health_check.unhealthy_threshold >= 2 && entry.health_check.unhealthy_threshold <= 10 && (entry.health_check.port == null ? true : entry.health_check.port >= 1 && entry.health_check.port <= 65535), false)] if service != null]))
    error_message = "services[*].target_groups: health_check allows interval_seconds 5 to 300, timeout_seconds 1 to 120, healthy_threshold and unhealthy_threshold 2 to 10, and port 1 to 65535. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.target_groups : "${service_key}/${key}" if !try(entry.health_check == null ? true : entry.health_check.interval_seconds >= 5 && entry.health_check.interval_seconds <= 300 && entry.health_check.timeout_seconds >= 1 && entry.health_check.timeout_seconds <= 120 && entry.health_check.healthy_threshold >= 2 && entry.health_check.healthy_threshold <= 10 && entry.health_check.unhealthy_threshold >= 2 && entry.health_check.unhealthy_threshold <= 10 && (entry.health_check.port == null ? true : entry.health_check.port >= 1 && entry.health_check.port <= 65535), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(length(entry.listeners) > 0, false)])
    error_message = "services: listeners needs at least one entry. Without a listener the service answers nothing. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(length(entry.listeners) > 0, false)])}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) >= 3 && length(key) <= 63 && !startswith(key, "listener-"), false)] if service != null]))
    error_message = "services[*].listeners names must be 3 to 63 lowercase letters, digits and single hyphens, start with a letter, and not start with listener-. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) >= 3 && length(key) <= 63 && !startswith(key, "listener-"), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(contains(["HTTPS", "HTTP", "TLS_PASSTHROUGH"], entry.protocol), false)] if service != null]))
    error_message = "services[*].listeners: protocol must be HTTPS, HTTP or TLS_PASSTHROUGH. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(contains(["HTTPS", "HTTP", "TLS_PASSTHROUGH"], entry.protocol), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.port == null ? true : entry.port >= 1 && entry.port <= 65535 && floor(entry.port) == entry.port, false)] if service != null]))
    error_message = "services[*].listeners: port must be from 1 to 65535. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.port == null ? true : entry.port >= 1 && entry.port <= 65535 && floor(entry.port) == entry.port, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(length(setsubtract(keys(entry.forward), keys(service.target_groups))) == 0 && alltrue([for weight in values(entry.forward) : weight >= 0 && weight <= 999 && floor(weight) == weight]), false)] if service != null]))
    error_message = "services[*].listeners: forward must name labels of target_groups, with weights from 0 to 999. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(length(setsubtract(keys(entry.forward), keys(service.target_groups))) == 0 && alltrue([for weight in values(entry.forward) : weight >= 0 && weight <= 999 && floor(weight) == weight]), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.fixed_response == null ? true : contains([404, 500], entry.fixed_response) && length(entry.forward) == 0, false)] if service != null]))
    error_message = "services[*].listeners: fixed_response must be 404 or 500, the only ones that AWS allows, and works only without forward. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.fixed_response == null ? true : contains([404, 500], entry.fixed_response) && length(entry.forward) == 0, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.protocol != "TLS_PASSTHROUGH" || (length(entry.forward) > 0 && length(entry.rules) == 0 && service.custom_domain != null), false)] if service != null]))
    error_message = "services[*].listeners: TLS_PASSTHROUGH needs forward and custom_domain, and takes no rules, because Lattice cannot read the requests. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.protocol != "TLS_PASSTHROUGH" || (length(entry.forward) > 0 && length(entry.rules) == 0 && service.custom_domain != null), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.protocol != "HTTPS" || service.custom_domain == null || try(service.custom_domain.certificate_arn != null, false), false)] if service != null]))
    error_message = "services[*].listeners: HTTPS with a custom_domain needs custom_domain.certificate_arn. Without it every HTTPS request to your own name fails. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.protocol != "HTTPS" || service.custom_domain == null || try(service.custom_domain.certificate_arn != null, false), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.protocol != "TLS_PASSTHROUGH" || service.auth_type == "NONE" || service.auth_policy_json != null, false)] if service != null]))
    error_message = "services[*].listeners: Lattice cannot read a signature with TLS_PASSTHROUGH, so nobody would get in. Set auth_type = \"NONE\", or an auth_policy_json that allows vpc-lattice-svcs:Connect without a signature. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.protocol != "TLS_PASSTHROUGH" || service.auth_type == "NONE" || service.auth_policy_json != null, false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.protocol != "TLS_PASSTHROUGH" || !service.join_service_network || try(var.service_network.auth_type == "NONE" || var.service_network.auth_policy_json != null, true), false)] if service != null]))
    error_message = "services[*].listeners: with TLS_PASSTHROUGH the check of the service network must let the service work too. Set service_network.auth_type = \"NONE\", a service_network.auth_policy_json that allows vpc-lattice-svcs:Connect without a signature, or join_service_network = false. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.protocol != "TLS_PASSTHROUGH" || !service.join_service_network || try(var.service_network.auth_type == "NONE" || var.service_network.auth_policy_json != null, true), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(alltrue([for label in concat(keys(entry.forward), flatten([for rule in values(entry.rules) : keys(rule.forward)])) : (service.target_groups[label].protocol == "TCP") == (entry.protocol == "TLS_PASSTHROUGH")]), false)] if service != null]))
    error_message = "services[*].listeners: target groups with protocol TCP work only behind TLS_PASSTHROUGH, and TLS_PASSTHROUGH works only with them. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(alltrue([for label in concat(keys(entry.forward), flatten([for rule in values(entry.rules) : keys(rule.forward)])) : (service.target_groups[label].protocol == "TCP") == (entry.protocol == "TLS_PASSTHROUGH")]), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : try(entry.protocol == "HTTPS" || alltrue([for label in concat(keys(entry.forward), flatten([for rule in values(entry.rules) : keys(rule.forward)])) : !contains(["HTTP2", "GRPC"], coalesce(service.target_groups[label].protocol_version, "HTTP1"))]), false)] if service != null]))
    error_message = "services[*].listeners: target groups with protocol_version HTTP2 or GRPC need an HTTPS listener. Invalid keys: ${join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : "${service_key}/${key}" if !try(entry.protocol == "HTTPS" || alltrue([for label in concat(keys(entry.forward), flatten([for rule in values(entry.rules) : keys(rule.forward)])) : !contains(["HTTP2", "GRPC"], coalesce(service.target_groups[label].protocol_version, "HTTP1"))]), false)] if service != null]))}."
  }

  validation {
    condition     = alltrue([for key, entry in var.services : try(length(distinct([for name, listener in entry.listeners : try(coalesce(listener.port, listener.protocol == "HTTP" ? 80 : 443), name)])) == length(entry.listeners), false)])
    error_message = "services[*].listeners uses a port twice in one service. Invalid keys: ${join(", ", [for key, entry in var.services : key if !try(length(distinct([for name, listener in entry.listeners : try(coalesce(listener.port, listener.protocol == "HTTP" ? 80 : 443), name)])) == length(entry.listeners), false)])}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", rule_key)) && length(rule_key) >= 3 && length(rule_key) <= 63 && !startswith(rule_key, "rule-"), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules names must be 3 to 63 lowercase letters, digits and single hyphens, start with a letter, and not start with rule-. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", rule_key)) && length(rule_key) >= 3 && length(rule_key) <= 63 && !startswith(rule_key, "rule-"), false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try(rule.priority >= 1 && rule.priority <= 100 && floor(rule.priority) == rule.priority && length([for other in values(entry.rules) : other if other.priority == rule.priority]) == 1, false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: priority must be from 1 to 100, and different for each rule of a listener. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try(rule.priority >= 1 && rule.priority <= 100 && floor(rule.priority) == rule.priority && length([for other in values(entry.rules) : other if other.priority == rule.priority]) == 1, false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try((rule.path_prefix != null || rule.path_exact != null || rule.method != null || length(rule.headers) > 0) && (rule.path_prefix == null || rule.path_exact == null), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: a rule needs a path, method or headers, and only one of path_prefix and path_exact. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try((rule.path_prefix != null || rule.path_exact != null || rule.method != null || length(rule.headers) > 0) && (rule.path_prefix == null || rule.path_exact == null), false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try(alltrue([for path in [rule.path_prefix, rule.path_exact] : path == null ? true : can(regex("^/[a-zA-Z0-9@:%_+.~#?&/=-]*$", path)) && length(path) <= 200]), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: path_prefix and path_exact start with / and have at most 200 characters, without wildcards. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try(alltrue([for path in [rule.path_prefix, rule.path_exact] : path == null ? true : can(regex("^/[a-zA-Z0-9@:%_+.~#?&/=-]*$", path)) && length(path) <= 200]), false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try(rule.method == null ? true : can(regex("^[A-Z]{1,16}$", rule.method)), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: method must be in capital letters, such as GET. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try(rule.method == null ? true : can(regex("^[A-Z]{1,16}$", rule.method)), false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try(length(rule.headers) <= 5 && alltrue([for header in values(rule.headers) : length([for given in [header.exact, header.prefix, header.contains] : given if given != null]) == 1]), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: headers takes at most 5 names, each with exactly one of exact, prefix and contains. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try(length(rule.headers) <= 5 && alltrue([for header in values(rule.headers) : length([for given in [header.exact, header.prefix, header.contains] : given if given != null]) == 1]), false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try(length(setsubtract(keys(rule.forward), keys(service.target_groups))) == 0 && alltrue([for weight in values(rule.forward) : weight >= 0 && weight <= 999 && floor(weight) == weight]), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: forward must name labels of target_groups, with weights from 0 to 999. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try(length(setsubtract(keys(rule.forward), keys(service.target_groups))) == 0 && alltrue([for weight in values(rule.forward) : weight >= 0 && weight <= 999 && floor(weight) == weight]), false)]] if service != null])), "unknown")}."
  }

  validation {
    condition     = try(alltrue(flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : try((length(rule.forward) > 0) != (rule.fixed_response != null) && (rule.fixed_response == null ? true : contains([404, 500], rule.fixed_response)), false)]] if service != null])), false)
    error_message = "services[*].listeners[*].rules: a rule needs exactly one of forward and fixed_response, and fixed_response must be 404 or 500, the only ones that AWS allows. Invalid rules: ${try(join(", ", flatten([for service_key, service in var.services : [for key, entry in service.listeners : [for rule_key, rule in entry.rules : "${service_key}/${key}/${rule_key}" if !try((length(rule.forward) > 0) != (rule.fixed_response != null) && (rule.fixed_response == null ? true : contains([404, 500], rule.fixed_response)), false)]] if service != null])), "unknown")}."
  }
}

variable "resource_gateways" {
  description = "Doors to private databases, host names and addresses, by a label of your choice, usually of the database team. A gateway is in one VPC: at least 2 subnets in different zones, and 1 to 5 security groups whose outbound rules say what it may reach. resources: what is behind the door, each with exactly one of rds, dns, ip and members, and a label that is used once in the call. A resource joins the service_network of this call, unless join_service_network is false, and the other_service_networks. See the README for every field. A change of anything but security_group_ids and resources replaces the gateway."
  type = map(object({
    vpc_id                 = string
    subnet_ids             = list(string)
    security_group_ids     = list(string)
    ip_address_type        = optional(string, "IPV4")
    ipv4_addresses_per_eni = optional(number, 16)
    dns_resolution         = optional(string, "PUBLIC")
    resources = optional(map(object({
      rds = optional(object({ arn = string }), null)
      dns = optional(object({
        domain_name     = string
        ip_address_type = optional(string, "IPV4")
      }), null)
      ip = optional(object({ address = string }), null)
      members = optional(map(object({
        dns = optional(object({
          domain_name     = string
          ip_address_type = optional(string, "IPV4")
        }), null)
        ip          = optional(object({ address = string }), null)
        port_ranges = optional(set(string), [])
      })), null)
      port_ranges = optional(set(string), [])
      custom_domain = optional(object({
        name            = string
        verification    = optional(string, null)
        verification_id = optional(string, null)
      }), null)
      allow_shareable_service_networks = optional(bool, false)
      private_dns_enabled              = optional(bool, null)
      join_service_network             = optional(bool, true)
      other_service_networks = optional(map(object({
        id                  = string
        private_dns_enabled = optional(bool, null)
      })), {})
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.service_network != null || length(var.services) + length(var.resource_gateways) > 0
    error_message = "Nothing to make. Set at least one of service_network, services and resource_gateways."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(entry != null && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 40, false)])
    error_message = "resource_gateways labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens, and <application>-<environment>-<name>-<label> must be at most 40 characters. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(entry != null && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 40, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(can(regex("^vpc-[0-9a-f]+$", entry.vpc_id)), false)])
    error_message = "resource_gateways: vpc_id must be a VPC ID such as vpc-0123456789abcdef0. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(can(regex("^vpc-[0-9a-f]+$", entry.vpc_id)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(length(entry.subnet_ids) >= 2 && alltrue([for id in entry.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]), false)])
    error_message = "resource_gateways: subnet_ids needs at least 2 subnet IDs, in different Availability Zones. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(length(entry.subnet_ids) >= 2 && alltrue([for id in entry.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(length(entry.security_group_ids) >= 1 && length(entry.security_group_ids) <= 5 && alltrue([for id in entry.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]), false)])
    error_message = "resource_gateways: security_group_ids needs 1 to 5 security group IDs. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(length(entry.security_group_ids) >= 1 && length(entry.security_group_ids) <= 5 && alltrue([for id in entry.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(contains(["IPV4", "IPV6", "DUALSTACK"], entry.ip_address_type), false)])
    error_message = "resource_gateways: ip_address_type must be IPV4, IPV6 or DUALSTACK. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(contains(["IPV4", "IPV6", "DUALSTACK"], entry.ip_address_type), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(entry.ipv4_addresses_per_eni >= 1 && entry.ipv4_addresses_per_eni <= 62 && floor(entry.ipv4_addresses_per_eni) == entry.ipv4_addresses_per_eni, false)])
    error_message = "resource_gateways: ipv4_addresses_per_eni must be from 1 to 62. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(entry.ipv4_addresses_per_eni >= 1 && entry.ipv4_addresses_per_eni <= 62 && floor(entry.ipv4_addresses_per_eni) == entry.ipv4_addresses_per_eni, false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.resource_gateways : try(contains(["PUBLIC", "IN_VPC"], entry.dns_resolution) && !(entry.dns_resolution == "IN_VPC" && entry.ip_address_type == "IPV6"), false)])
    error_message = "resource_gateways: dns_resolution must be PUBLIC or IN_VPC, and IN_VPC does not work with ip_address_type IPV6. Invalid keys: ${join(", ", [for key, entry in var.resource_gateways : key if !try(contains(["PUBLIC", "IN_VPC"], entry.dns_resolution) && !(entry.dns_resolution == "IN_VPC" && entry.ip_address_type == "IPV6"), false)])}."
  }

  validation {
    condition     = length(distinct(flatten([for gateway in values(var.resource_gateways) : keys(gateway.resources) if gateway != null]))) == length(flatten([for gateway in values(var.resource_gateways) : keys(gateway.resources) if gateway != null]))
    error_message = "resource_gateways[*].resources must use each label once in the call, also in different gateways, because the label makes the name. Labels: ${join(", ", flatten([for gateway in values(var.resource_gateways) : keys(gateway.resources) if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 40, false)] if gateway != null]))
    error_message = "resource_gateways[*].resources labels must have only lowercase letters, digits and single hyphens, and <application>-<environment>-<name>-<label> must be at most 40 characters. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 40, false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(length([for given in [entry.rds != null, entry.dns != null, entry.ip != null, entry.members != null] : given if given]) == 1, false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: each entry needs exactly one of rds, dns, ip and members. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(length([for given in [entry.rds != null, entry.dns != null, entry.ip != null, entry.members != null] : given if given]) == 1, false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.rds == null ? true : can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:(db|cluster):.+$", entry.rds.arn)), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: rds.arn must be the ARN of an RDS instance or cluster. AWS supports no other service by ARN; use dns or ip. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.rds == null ? true : can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:(db|cluster):.+$", entry.rds.arn)), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.rds == null || gateway.dns_resolution == "PUBLIC", false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: rds needs dns_resolution = \"PUBLIC\". Use dns for this database, or a second gateway. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.rds == null || gateway.dns_resolution == "PUBLIC", false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.dns == null ? true : can(regex("^([A-Za-z0-9_-]+\\.)+[A-Za-z0-9-]+$", entry.dns.domain_name)) && contains(["IPV4", "IPV6"], entry.dns.ip_address_type), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: dns.domain_name must be a host name such as db.example.com, and dns.ip_address_type IPV4 or IPV6. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.dns == null ? true : can(regex("^([A-Za-z0-9_-]+\\.)+[A-Za-z0-9-]+$", entry.dns.domain_name)) && contains(["IPV4", "IPV6"], entry.dns.ip_address_type), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.ip == null ? true : (strcontains(entry.ip.address, ":") ? can(cidrhost("${entry.ip.address}/128", 0)) : can(regex("^(10\\.|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|192\\.168\\.)[0-9.]+$", entry.ip.address)) && can(cidrhost("${entry.ip.address}/32", 0))), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: ip.address must be a private IPv4 address, or an IPv6 address of the VPC. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.ip == null ? true : (strcontains(entry.ip.address, ":") ? can(cidrhost("${entry.ip.address}/128", 0)) : can(regex("^(10\\.|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|192\\.168\\.)[0-9.]+$", entry.ip.address)) && can(cidrhost("${entry.ip.address}/32", 0))), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.rds != null ? length(entry.port_ranges) == 0 : length(entry.port_ranges) >= 1, false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: dns, ip and members need port_ranges. rds takes none, because AWS knows the port. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.rds != null ? length(entry.port_ranges) == 0 : length(entry.port_ranges) >= 1, false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(alltrue([for range in entry.port_ranges : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", range)) && alltrue([for port in split("-", range) : tonumber(port) >= 1 && tonumber(port) <= 65535]) && tonumber(split("-", range)[0]) <= tonumber(reverse(split("-", range))[0])]), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: port_ranges must be ports from 1 to 65535, such as 5432, or ranges such as 8000-8010. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(alltrue([for range in entry.port_ranges : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", range)) && alltrue([for port in split("-", range) : tonumber(port) >= 1 && tonumber(port) <= 65535]) && tonumber(split("-", range)[0]) <= tonumber(reverse(split("-", range))[0])]), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.members == null ? true : alltrue([for member_key, member in entry.members : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", member_key)) && length("${var.application}-${var.environment}-${var.name}-${key}-${member_key}") <= 40]), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: the labels in members must have only lowercase letters, digits and single hyphens, and the name <application>-<environment>-<name>-<label>-<member> must be at most 40 characters. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.members == null ? true : alltrue([for member_key, member in entry.members : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", member_key)) && length("${var.application}-${var.environment}-${var.name}-${key}-${member_key}") <= 40]), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.members == null ? true : alltrue([for member_key, member in entry.members : (member.dns == null) != (member.ip == null) && (member.dns == null ? true : can(regex("^([A-Za-z0-9_-]+\\.)+[A-Za-z0-9-]+$", member.dns.domain_name)) && contains(["IPV4", "IPV6"], member.dns.ip_address_type)) && (member.ip == null ? true : (strcontains(member.ip.address, ":") ? can(cidrhost("${member.ip.address}/128", 0)) : can(regex("^(10\\.|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|192\\.168\\.)[0-9.]+$", member.ip.address)) && can(cidrhost("${member.ip.address}/32", 0))))]), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: each member needs exactly one of dns and ip: a host name, or a private address. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.members == null ? true : alltrue([for member_key, member in entry.members : (member.dns == null) != (member.ip == null) && (member.dns == null ? true : can(regex("^([A-Za-z0-9_-]+\\.)+[A-Za-z0-9-]+$", member.dns.domain_name)) && contains(["IPV4", "IPV6"], member.dns.ip_address_type)) && (member.ip == null ? true : (strcontains(member.ip.address, ":") ? can(cidrhost("${member.ip.address}/128", 0)) : can(regex("^(10\\.|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|192\\.168\\.)[0-9.]+$", member.ip.address)) && can(cidrhost("${member.ip.address}/32", 0))))]), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.members == null ? true : alltrue([for member_key, member in entry.members : alltrue([for range in member.port_ranges : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", range)) && alltrue([for port in split("-", range) : tonumber(port) >= 1 && tonumber(port) <= 65535]) && tonumber(split("-", range)[0]) <= tonumber(reverse(split("-", range))[0])])]), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: port_ranges of a member must be ports such as 9098, or ranges such as 8000-8010. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.members == null ? true : alltrue([for member_key, member in entry.members : alltrue([for range in member.port_ranges : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", range)) && alltrue([for port in split("-", range) : tonumber(port) >= 1 && tonumber(port) <= 65535]) && tonumber(split("-", range)[0]) <= tonumber(reverse(split("-", range))[0])])]), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.custom_domain == null ? true : (entry.dns != null || entry.ip != null) && can(regex("^([a-z0-9_-]+\\.)+[a-z0-9-]+$", entry.custom_domain.name)), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: custom_domain works for dns and ip, and its name must be a DNS name such as orders-db.example.com. A database by ARN keeps its own name. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.custom_domain == null ? true : (entry.dns != null || entry.ip != null) && can(regex("^([a-z0-9_-]+\\.)+[a-z0-9-]+$", entry.custom_domain.name)), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.custom_domain == null ? true : (entry.custom_domain.verification == null || contains(keys(var.domain_verifications), entry.custom_domain.verification)) && (entry.custom_domain.verification_id == null || can(regex("^dv-[0-9a-f]+$", entry.custom_domain.verification_id))) && (entry.custom_domain.verification == null || entry.custom_domain.verification_id == null), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: custom_domain takes verification, a label of domain_verifications, or verification_id, an ID such as dv-0123456789abcdef0, and not both. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.custom_domain == null ? true : (entry.custom_domain.verification == null || contains(keys(var.domain_verifications), entry.custom_domain.verification)) && (entry.custom_domain.verification_id == null || can(regex("^dv-[0-9a-f]+$", entry.custom_domain.verification_id))) && (entry.custom_domain.verification == null || entry.custom_domain.verification_id == null), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(entry.custom_domain == null ? true : entry.custom_domain.verification == null ? true : entry.custom_domain.name == var.domain_verifications[entry.custom_domain.verification].domain_name || endswith(entry.custom_domain.name, ".${var.domain_verifications[entry.custom_domain.verification].domain_name}"), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: custom_domain.name must be the verified domain or a name under it. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(entry.custom_domain == null ? true : entry.custom_domain.verification == null ? true : entry.custom_domain.name == var.domain_verifications[entry.custom_domain.verification].domain_name || endswith(entry.custom_domain.name, ".${var.domain_verifications[entry.custom_domain.verification].domain_name}"), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(alltrue([for label, network in entry.other_service_networks : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:servicenetwork/)?sn-[0-9a-z]+$", network.id))]), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: other_service_networks needs lowercase labels, and an ID (sn-...) or ARN of a service network. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(alltrue([for label, network in entry.other_service_networks : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && can(regex("^(arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:servicenetwork/)?sn-[0-9a-z]+$", network.id))]), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(length(distinct([for label, network in entry.other_service_networks : reverse(split("/", network.id))[0]])) == length(entry.other_service_networks), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources: other_service_networks names a network twice. AWS allows each resource once in a network. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(length(distinct([for label, network in entry.other_service_networks : reverse(split("/", network.id))[0]])) == length(entry.other_service_networks), false)] if gateway != null]))}."
  }

  validation {
    condition     = alltrue(flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : try(!contains(keys((var.service_network == null ? {} : var.service_network.other_resources)), key), false)] if gateway != null]))
    error_message = "resource_gateways[*].resources and service_network.other_resources must not use the same label. Invalid keys: ${join(", ", flatten([for gateway_key, gateway in var.resource_gateways : [for key, entry in gateway.resources : "${gateway_key}/${key}" if !try(!contains(keys((var.service_network == null ? {} : var.service_network.other_resources)), key), false)] if gateway != null]))}."
  }

  validation {
    condition     = length(distinct(flatten([for gateway in values(var.resource_gateways) : [for key, entry in gateway.resources : concat([key], [for member_key in try(keys(entry.members), []) : "${key}-${member_key}"])] if gateway != null]))) == length(flatten([for gateway in values(var.resource_gateways) : [for key, entry in gateway.resources : concat([key], [for member_key in try(keys(entry.members), []) : "${key}-${member_key}"])] if gateway != null]))
    error_message = "resource_gateways[*].resources and their members would give two resource configurations the same name <application>-<environment>-<name>-<label>-<member>. Use other labels."
  }
}

variable "domain_verifications" {
  description = "Domains that you prove to own, by label, for custom_domain of a resource. Subdomains are included. route53.zone_id: the public hosted zone in which the module makes the TXT record; without it you make the record from the output domain_verification_records. AWS allows 5 for each Region. A change replaces the verification."
  type = map(object({
    domain_name = string
    route53     = optional(object({ zone_id = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, entry in var.domain_verifications : try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)), false)])
    error_message = "domain_verifications labels must start with a lowercase letter and have only lowercase letters, digits and single hyphens. Invalid keys: ${join(", ", [for key, entry in var.domain_verifications : key if !try(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.domain_verifications : try(can(regex("^([a-z0-9_-]+\\.)+[a-z0-9-]+$", entry.domain_name)), false)])
    error_message = "domain_verifications: domain_name must be a DNS name such as example.com. Invalid keys: ${join(", ", [for key, entry in var.domain_verifications : key if !try(can(regex("^([a-z0-9_-]+\\.)+[a-z0-9-]+$", entry.domain_name)), false)])}."
  }

  validation {
    condition     = alltrue([for key, entry in var.domain_verifications : try(entry.route53 == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", entry.route53.zone_id)), false)])
    error_message = "domain_verifications: route53.zone_id must be the ID of a Route 53 hosted zone. Invalid keys: ${join(", ", [for key, entry in var.domain_verifications : key if !try(entry.route53 == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", entry.route53.zone_id)), false)])}."
  }
}

variable "access_logs" {
  description = "Access logs of everything in this call, off by default. cloudwatch.enabled = true makes one log group for the service network, one for each service and one for all resources, and keeps the logs for 3 days. s3 and firehose are more destinations. s3.bucket_arn can end in a folder. parts: which parts write logs; a request through the network is logged by the network and again by the service, so leave one out to pay once. types: what the service network logs, SERVICE for requests to services, RESOURCE for connections to databases and other resources."
  type = object({
    parts = optional(set(string), ["service_network", "services", "resource_gateways"])
    types = optional(set(string), ["SERVICE", "RESOURCE"])
    cloudwatch = optional(object({
      enabled           = optional(bool, false)
      retention_in_days = optional(number, 3)
    }), {})
    s3       = optional(object({ bucket_arn = string }), null)
    firehose = optional(object({ stream_arn = string }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = try(length(var.access_logs.parts) > 0 && length(setsubtract(var.access_logs.parts, ["service_network", "services", "resource_gateways"])) == 0, false)
    error_message = "access_logs.parts needs at least one of service_network, services and resource_gateways. Got: ${try(join(", ", var.access_logs.parts), "null")}."
  }

  validation {
    condition     = try(length(var.access_logs.types) > 0 && length(setsubtract(var.access_logs.types, ["SERVICE", "RESOURCE"])) == 0, false)
    error_message = "access_logs.types needs SERVICE, RESOURCE or both. Got: ${try(join(", ", var.access_logs.types), "null")}."
  }

  validation {
    condition     = try(contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.access_logs.cloudwatch.retention_in_days), false)
    error_message = "access_logs.cloudwatch.retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${try(coalesce(tostring(var.access_logs.cloudwatch.retention_in_days), "null"), "null")}."
  }

  validation {
    condition     = var.access_logs.s3 == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}(/.*)?$", var.access_logs.s3.bucket_arn)) && !can(regex("/AWSLogs(/|$)", var.access_logs.s3.bucket_arn))
    error_message = "access_logs.s3.bucket_arn must be the ARN of a bucket, with or without a folder. AWS adds the folder AWSLogs itself. Got \"${try(coalesce(var.access_logs.s3.bucket_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.access_logs.firehose == null ? true : can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+$", var.access_logs.firehose.stream_arn))
    error_message = "access_logs.firehose.stream_arn must be the ARN of a Firehose stream. Got \"${try(coalesce(var.access_logs.firehose.stream_arn, "null"), "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of the log groups: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. CloudWatch Logs always encrypts. Used only with access_logs.cloudwatch."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of the KMS key for the log groups. Needed while encryption is customer_key and access_logs.cloudwatch is on. The key policy must allow CloudWatch Logs; see the README. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.kms_key_arn == null ? var.encryption == "aws_key" || !var.access_logs.cloudwatch.enabled : var.encryption == "customer_key"
    error_message = "kms_key_arn is needed when encryption is customer_key and access_logs.cloudwatch.enabled is true, and must be left out with aws_key. Got encryption \"${var.encryption}\", access_logs.cloudwatch.enabled ${var.access_logs.cloudwatch.enabled} and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. server_errors (5 in 5 minutes) and rate_limited (1) for each service, and gateway_port_allocation_errors (1) for each gateway work at once. All others exist only with your threshold. A key of thresholds or disabled is a kind for everything, such as latency, or <label>_<kind> for one thing only, such as prices_latency. See the README for every kind."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = try(length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), local.alarm_keys)) == 0, false)
    error_message = "alarms.disabled and alarms.thresholds take a kind of alarm, or <label>_<kind> with a label of this call. Unknown: ${try(join(", ", setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), local.alarm_keys)), "null")}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = try(alltrue([for value in values(var.alarms.thresholds) : value > 0]), false)
    error_message = "alarms.thresholds must be above 0. Invalid: ${try(join(", ", [for kind, value in var.alarms.thresholds : kind if !try(value > 0, false)]), "null")}."
  }
}
