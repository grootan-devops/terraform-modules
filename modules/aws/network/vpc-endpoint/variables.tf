variable "application" {
  description = "First part of the name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application)) && !startswith(lower(var.application), "sg-")
    error_message = "application must be non-empty, contain only letters, digits and _ . -, and not start with sg-. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 123
    error_message = "The rendered name <application>-<environment>-<name> must be at most 123 characters, which leaves room for the security group names. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && !startswith(lower(key), "aws:") && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ - and not start with aws:, and values at most 256 characters."
  }
}

variable "vpc_id" {
  description = "ID of the VPC of the endpoints, for example module.vpc.id. A change replaces every endpoint."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id is \"${var.vpc_id}\". Allowed: a VPC ID such as vpc-0123456789abcdef0."
  }
}

variable "subnet_ids" {
  description = "Subnets for the network interfaces of every endpoint, one per Availability Zone, for example module.vpc.subnet_ids[\"private\"]. An endpoint can set its own subnet_ids."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]) && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids must be different subnet IDs such as subnet-0123456789abcdef0."
  }
}

variable "organization_ids" {
  description = "Organization IDs. When set, the default endpoint policy allows principals of these organizations. Without them, only principals of this account."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))])
    error_message = "organization_ids are ${join(", ", var.organization_ids)}. Allowed: organization IDs such as o-exampleorgid."
  }
}

variable "endpoints" {
  description = "Endpoints by a key of your choice. type: Interface (default), GatewayLoadBalancer, Resource or ServiceNetwork. The target is one of service (short AWS name such as ssm), service_name (full name, used as it is), resource_configuration or service_network. See the README for every field."
  type = map(object({
    type                   = optional(string, "Interface")
    service                = optional(string)
    service_name           = optional(string)
    service_region         = optional(string)
    resource_configuration = optional(object({ arn = string }))
    service_network        = optional(object({ arn = string }))
    subnet_ids             = optional(list(string))
    security_group_ids     = optional(map(string), {})
    policy                 = optional(string)
    default_policy         = optional(bool, true)
    private_dns = optional(object({
      enabled      = optional(bool)
      inbound_only = optional(bool)
      preference   = optional(string)
      domains      = optional(set(string))
    }), {})
    ip_address_type    = optional(string)
    dns_record_ip_type = optional(string)
    fixed_ips = optional(map(object({
      subnet_id = string
      ipv4      = optional(string)
      ipv6      = optional(string)
    })), {})
    auto_accept = optional(bool)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, endpoint in var.endpoints : can(regex("^[a-z][a-z0-9_-]{0,63}$", key)) && endpoint != null])
    error_message = "endpoints keys must be 1 to 64 lowercase letters, digits, _ and -, start with a letter, and have a value. Invalid keys: ${join(", ", [for key, endpoint in var.endpoints : key if !(can(regex("^[a-z][a-z0-9_-]{0,63}$", key)) && endpoint != null)])}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : contains(["Interface", "GatewayLoadBalancer", "Resource", "ServiceNetwork"], endpoint.type) if endpoint != null])
    error_message = "endpoints type must be Interface, GatewayLoadBalancer, Resource or ServiceNetwork. Gateway endpoints for S3 and DynamoDB belong to network/vpc. Invalid keys: ${join(", ", [for key, endpoint in var.endpoints : key if endpoint == null ? false : !contains(["Interface", "GatewayLoadBalancer", "Resource", "ServiceNetwork"], endpoint.type)])}."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : (
        endpoint.type == "Resource" ? endpoint.resource_configuration != null && endpoint.service == null && endpoint.service_name == null && endpoint.service_network == null :
        endpoint.type == "ServiceNetwork" ? endpoint.service_network != null && endpoint.service == null && endpoint.service_name == null && endpoint.resource_configuration == null :
        endpoint.type == "GatewayLoadBalancer" ? endpoint.service_name != null && endpoint.service == null && endpoint.resource_configuration == null && endpoint.service_network == null :
        (endpoint.service == null) != (endpoint.service_name == null) && endpoint.resource_configuration == null && endpoint.service_network == null
      ) if endpoint != null
    ])
    error_message = "endpoints: Interface needs exactly one of service and service_name, GatewayLoadBalancer needs service_name, Resource needs resource_configuration, ServiceNetwork needs service_network, and no other target."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : can(regex("^[a-z0-9][a-z0-9.-]*$", endpoint.service)) && !can(regex("^(com|cn|aws)\\.", endpoint.service)) if try(endpoint.service != null, false)])
    error_message = "endpoints service must be a short service name such as ssm or ecr.api. Give a full name in service_name."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : can(regex("^[a-z]+(\\.[A-Za-z0-9_-]+)+$", endpoint.service_name)) if try(endpoint.service_name != null, false)])
    error_message = "endpoints service_name must be a full service name such as com.amazonaws.us-east-1.ssm or com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : endpoint.service_region == null ? true : endpoint.type == "Interface" && can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", endpoint.service_region))
      if endpoint != null
    ])
    error_message = "endpoints service_region is only for Interface endpoints and must be a Region name such as eu-central-1."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : endpoint.policy == null ? true : endpoint.type == "Interface" && can(jsondecode(endpoint.policy).Statement) && try(length(endpoint.policy) <= 20480, false)
      if endpoint != null
    ])
    error_message = "endpoints policy is only for Interface endpoints and must be a JSON policy with a Statement, at most 20480 characters."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : endpoint.default_policy || endpoint.type == "Interface" if endpoint != null])
    error_message = "endpoints default_policy = false is only for Interface endpoints. Other types have no endpoint policy."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : endpoint.type != "GatewayLoadBalancer" ? true : (
        endpoint.private_dns.enabled != true && endpoint.private_dns.inbound_only == null && endpoint.private_dns.preference == null && endpoint.private_dns.domains == null
      ) if endpoint != null
    ])
    error_message = "endpoints: a GatewayLoadBalancer endpoint has no private DNS. Remove private_dns."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : endpoint.private_dns.inbound_only == null ? true : (
        endpoint.type == "Interface" && endpoint.private_dns.enabled != false && can(regex("(^|\\.)s3(-fips)?$", coalesce(endpoint.service, endpoint.service_name, "none")))
      ) if endpoint != null
    ])
    error_message = "endpoints private_dns.inbound_only is only for S3 Interface endpoints with private DNS on."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : (endpoint.private_dns.preference == null && endpoint.private_dns.domains == null) ? true : (
        contains(["Resource", "ServiceNetwork"], endpoint.type) && endpoint.private_dns.enabled == true
      ) if endpoint != null
    ])
    error_message = "endpoints private_dns.preference and domains are only for Resource and ServiceNetwork endpoints with private_dns.enabled = true."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : (
        endpoint.private_dns.preference == null ? endpoint.private_dns.domains == null :
        contains(["ALL_DOMAINS", "VERIFIED_DOMAINS_ONLY"], endpoint.private_dns.preference) ? endpoint.private_dns.domains == null :
        contains(["VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS", "SPECIFIED_DOMAINS_ONLY"], endpoint.private_dns.preference) && try(length(endpoint.private_dns.domains) > 0, false)
      ) if endpoint != null
    ])
    error_message = "endpoints private_dns.preference must be ALL_DOMAINS, VERIFIED_DOMAINS_ONLY, VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS or SPECIFIED_DOMAINS_ONLY. domains is needed for the last two and not allowed otherwise."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : endpoint.ip_address_type == null ? true : contains(["ipv4", "dualstack", "ipv6"], endpoint.ip_address_type) if endpoint != null])
    error_message = "endpoints ip_address_type must be ipv4, dualstack or ipv6."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : endpoint.dns_record_ip_type == null ? true : endpoint.type == "Interface" && contains(["ipv4", "dualstack", "ipv6", "service-defined"], endpoint.dns_record_ip_type)
      if endpoint != null
    ])
    error_message = "endpoints dns_record_ip_type is only for Interface endpoints and must be ipv4, dualstack, ipv6 or service-defined."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : alltrue([
        for ids in [endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids] :
        (endpoint.type == "GatewayLoadBalancer" ? length(ids) == 1 : length(ids) > 0) && length(distinct(ids)) == length(ids) && alltrue([for id in ids : can(regex("^subnet-[0-9a-f]+$", id))])
      ]) if endpoint != null
    ])
    error_message = "endpoints: every endpoint needs subnet IDs, from its subnet_ids or from var.subnet_ids, without duplicates. A GatewayLoadBalancer endpoint needs exactly one."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : length(endpoint.security_group_ids) == 0 || endpoint.type != "GatewayLoadBalancer" if endpoint != null])
    error_message = "endpoints: a GatewayLoadBalancer endpoint has no security group. Remove security_group_ids."
  }

  validation {
    condition     = alltrue(flatten([for endpoint in values(var.endpoints) : [for id in values(endpoint.security_group_ids) : can(regex("^sg-[0-9a-f]+$", id))] if endpoint != null]))
    error_message = "endpoints security_group_ids values must be security group IDs such as sg-0123456789abcdef0."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : length(endpoint.fixed_ips) == 0 ? true : endpoint.type == "Interface" && alltrue([
        for ip in values(endpoint.fixed_ips) :
        contains(endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids, ip.subnet_id)
        && (ip.ipv4 != null || ip.ipv6 != null)
        && (ip.ipv4 == null ? true : can(cidrnetmask("${ip.ipv4}/32")))
        && (ip.ipv6 == null ? true : can(cidrhost("${ip.ipv6}/128", 0)) && strcontains(ip.ipv6, ":"))
      ]) if endpoint != null
    ])
    error_message = "endpoints fixed_ips is only for Interface endpoints. Each entry needs a subnet_id of the endpoint and a valid ipv4 or ipv6 address."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : endpoint.auto_accept == null ? true : contains(["Interface", "GatewayLoadBalancer"], endpoint.type) if endpoint != null])
    error_message = "endpoints auto_accept is only for Interface and GatewayLoadBalancer endpoints of a service of the same account."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : alltrue([
        for target in [endpoint.resource_configuration] : can(regex("^arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:resourceconfiguration/rcfg-[0-9a-z]+$", target.arn)) if target != null
      ]) if endpoint != null
    ])
    error_message = "endpoints resource_configuration.arn must be the full ARN of a VPC Lattice resource configuration (an ARN, not an ID, also across accounts)."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.endpoints) : alltrue([
        for target in [endpoint.service_network] : can(regex("^arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:servicenetwork/sn-[0-9a-z]+$", target.arn)) if target != null
      ]) if endpoint != null
    ])
    error_message = "endpoints service_network.arn must be the full ARN of a VPC Lattice service network."
  }
}

variable "security_group" {
  description = "One security group for the Interface and ServiceNetwork endpoints. Give ids, or the module makes a group that allows only HTTPS (443) from the ranges and groups that you name, by a key of your choice."
  type = object({
    ids                        = optional(map(string), {})
    allowed_cidr_blocks        = optional(map(string), {})
    allowed_ipv6_cidr_blocks   = optional(map(string), {})
    allowed_security_group_ids = optional(map(string), {})
    allowed_prefix_list_ids    = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for id in values(var.security_group.ids) : can(regex("^sg-[0-9a-f]+$", id))])
    error_message = "security_group.ids values must be security group IDs such as sg-0123456789abcdef0."
  }

  validation {
    condition = alltrue([
      for key in concat(keys(var.security_group.allowed_cidr_blocks), keys(var.security_group.allowed_ipv6_cidr_blocks), keys(var.security_group.allowed_security_group_ids), keys(var.security_group.allowed_prefix_list_ids)) :
      can(regex("^[A-Za-z0-9_.-]{1,48}$", key))
    ])
    error_message = "security_group.allowed_* keys must be 1 to 48 letters, digits and _ . -."
  }

  validation {
    condition = (
      (anytrue([for endpoint in values(var.endpoints) : contains(["Interface", "ServiceNetwork"], endpoint.type) && length(endpoint.security_group_ids) == 0 if endpoint != null]) || anytrue([for endpoint in values(var.opensearch_endpoints) : length(endpoint.security_group_ids) == 0 if endpoint != null])) && length(var.security_group.ids) == 0
      ) == (
      length(var.security_group.allowed_cidr_blocks) + length(var.security_group.allowed_ipv6_cidr_blocks) + length(var.security_group.allowed_security_group_ids) + length(var.security_group.allowed_prefix_list_ids) > 0
    )
    error_message = "security_group: when the module makes the group (no ids, and an Interface or ServiceNetwork endpoint without its own security_group_ids), name at least one range or group in allowed_*. Otherwise leave allowed_* empty, because no group would use them."
  }

  validation {
    condition = length(var.security_group.ids) > 0 || alltrue([
      for endpoint in values(var.endpoints) : endpoint.type != "Resource" || length(endpoint.security_group_ids) > 0 if endpoint != null
    ])
    error_message = "security_group: a Resource endpoint listens on the ports of the resource, but the group of the module allows only 443. Set security_group_ids on the endpoint or security_group.ids."
  }
}

variable "instance_connect" {
  description = "EC2 Instance Connect endpoint for SSH or RDP to instances without a public address, off by default. AWS allows one per VPC. Give security_group_ids, or the module makes a group that allows only outbound traffic on ports to the targets that you name."
  type = object({
    subnet_id                 = string
    security_group_ids        = optional(map(string), {})
    target_cidr_blocks        = optional(map(string), {})
    target_ipv6_cidr_blocks   = optional(map(string), {})
    target_security_group_ids = optional(map(string), {})
    ports                     = optional(set(number), [22])
    preserve_client_ip        = optional(bool, false)
    ip_address_type           = optional(string)
  })
  default = null

  validation {
    condition     = var.instance_connect == null ? true : can(regex("^subnet-[0-9a-f]+$", var.instance_connect.subnet_id)) && alltrue([for id in values(var.instance_connect.security_group_ids) : can(regex("^sg-[0-9a-f]+$", id))])
    error_message = "instance_connect needs a subnet ID in subnet_id and security group IDs in security_group_ids."
  }

  validation {
    condition = var.instance_connect == null ? true : (length(var.instance_connect.security_group_ids) > 0) != (
      length(var.instance_connect.target_cidr_blocks) + length(var.instance_connect.target_ipv6_cidr_blocks) + length(var.instance_connect.target_security_group_ids) > 0
    )
    error_message = "instance_connect needs either security_group_ids, or at least one entry in target_cidr_blocks, target_ipv6_cidr_blocks or target_security_group_ids, not both."
  }

  validation {
    condition = var.instance_connect == null ? true : alltrue([
      for key in concat(keys(var.instance_connect.target_cidr_blocks), keys(var.instance_connect.target_ipv6_cidr_blocks), keys(var.instance_connect.target_security_group_ids)) :
      can(regex("^[A-Za-z0-9_.-]{1,48}$", key))
    ])
    error_message = "instance_connect target keys must be 1 to 48 letters, digits and _ . -."
  }

  validation {
    condition     = var.instance_connect == null ? true : length(var.instance_connect.ports) > 0 && alltrue([for port in var.instance_connect.ports : port >= 1 && port <= 65535 && floor(port) == port])
    error_message = "instance_connect.ports must hold ports from 1 to 65535, such as 22 for SSH and 3389 for RDP."
  }

  validation {
    condition     = var.instance_connect == null ? true : var.instance_connect.ip_address_type == null ? true : contains(["ipv4", "dualstack", "ipv6"], var.instance_connect.ip_address_type) && (!var.instance_connect.preserve_client_ip || var.instance_connect.ip_address_type == "ipv4")
    error_message = "instance_connect.ip_address_type must be ipv4, dualstack or ipv6, and preserve_client_ip works only with ipv4."
  }
}

variable "notifications" {
  description = "Messages to an SNS topic about the Interface and GatewayLoadBalancer endpoints, off by default. events: Connect, Accept, Reject, Delete. The key and the policy of the topic must allow vpce.amazonaws.com."
  type = object({
    sns_topic_arn = string
    events        = optional(set(string), ["Connect", "Accept", "Reject", "Delete"])
  })
  default = null

  validation {
    condition     = var.notifications == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notifications.sns_topic_arn))
    error_message = "notifications.sns_topic_arn must be the ARN of a standard SNS topic."
  }

  validation {
    condition     = var.notifications == null ? true : try(length(var.notifications.events) > 0 && length(setsubtract(var.notifications.events, ["Connect", "Accept", "Reject", "Delete"])) == 0, false)
    error_message = "notifications.events must hold at least one of Connect, Accept, Reject and Delete."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys are <endpoint key>_packets_dropped and, for Interface and GatewayLoadBalancer endpoints, <endpoint key>_rst_packets_received. The second one exists only with a threshold. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(
      [for key, endpoint in var.endpoints : "${key}_packets_dropped" if endpoint != null],
      [for key, endpoint in var.endpoints : "${key}_rst_packets_received" if try(contains(["Interface", "GatewayLoadBalancer"], endpoint.type), false)],
    ))) == 0
    error_message = "alarms.disabled and alarms.thresholds take only <endpoint key>_packets_dropped and, for Interface and GatewayLoadBalancer endpoints, <endpoint key>_rst_packets_received."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value >= 0, false)])
    error_message = "alarms.thresholds values must be 0 or higher."
  }
}

variable "opensearch_endpoints" {
  description = "Private paths to OpenSearch of another account or VPC, by a label: arn of a domain (analytics/opensearch/domain, whose vpc_endpoint_accounts allows yours) or, with kind = \"pipeline\", of an ingestion pipeline (analytics/opensearch/ingestion, with allowed_account_ids). subnet_ids and security_group_ids replace those of the module."
  type = map(object({
    arn                = string
    kind               = optional(string, "domain")
    subnet_ids         = optional(list(string), null)
    security_group_ids = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for endpoint in values(var.opensearch_endpoints) : contains(["domain", "pipeline"], endpoint.kind) && strcontains(endpoint.arn, endpoint.kind == "domain" ? ":es:" : ":osis:")])
    error_message = "opensearch_endpoints[*].kind must be domain or pipeline, and fit the arn. Invalid keys: ${join(", ", [for label, endpoint in var.opensearch_endpoints : label if !(contains(["domain", "pipeline"], endpoint.kind) && strcontains(endpoint.arn, endpoint.kind == "domain" ? ":es:" : ":osis:"))])}."
  }

  validation {
    condition     = alltrue([for label, endpoint in var.opensearch_endpoints : can(regex("^[a-z][a-z0-9-]{0,63}$", label)) && !contains(keys(var.redshift_endpoints), label) && can(regex("^arn:aws[a-z-]*:(es:[a-z0-9-]+:[0-9]{12}:domain|osis:[a-z0-9-]+:[0-9]{12}:pipeline)/.+$", endpoint.arn))])
    error_message = "opensearch_endpoints need the ARN of an OpenSearch domain or ingestion pipeline, and labels of lowercase letters, digits and - that redshift_endpoints does not use. Invalid keys: ${join(", ", [for label, endpoint in var.opensearch_endpoints : label if !(can(regex("^[a-z][a-z0-9-]{0,63}$", label)) && !contains(keys(var.redshift_endpoints), label) && can(regex("^arn:aws[a-z-]*:(es:[a-z0-9-]+:[0-9]{12}:domain|osis:[a-z0-9-]+:[0-9]{12}:pipeline)/.+$", endpoint.arn)))])}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.opensearch_endpoints) : length(endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids) > 0])
    error_message = "opensearch_endpoints need subnet_ids, in the entry or in the module. Missing: ${join(", ", [for label, endpoint in var.opensearch_endpoints : label if length(endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids) == 0])}."
  }
}

variable "redshift_endpoints" {
  description = "Private paths to a Redshift cluster of another account, by a label: account_id of the owner, whose cluster.endpoint_accounts in analytics/redshift allows yours, and cluster_name. security_group_ids is required, because the port is not 443. subnet_ids replaces those of the module."
  type = map(object({
    account_id         = string
    cluster_name       = string
    subnet_ids         = optional(list(string), null)
    security_group_ids = map(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, endpoint in var.redshift_endpoints : can(regex("^[a-z][a-z0-9-]{0,63}$", label)) && can(regex("^[0-9]{12}$", endpoint.account_id)) && can(regex("^[a-z][a-z0-9-]{0,62}$", endpoint.cluster_name)) && length(endpoint.security_group_ids) > 0])
    error_message = "redshift_endpoints need a 12-digit account_id, the name of a cluster and at least one security group, and labels of lowercase letters, digits and -. Invalid keys: ${join(", ", [for label, endpoint in var.redshift_endpoints : label if !(can(regex("^[a-z][a-z0-9-]{0,63}$", label)) && can(regex("^[0-9]{12}$", endpoint.account_id)) && can(regex("^[a-z][a-z0-9-]{0,62}$", endpoint.cluster_name)) && length(endpoint.security_group_ids) > 0)])}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.redshift_endpoints) : length(endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids) > 0])
    error_message = "redshift_endpoints need subnet_ids, in the entry or in the module. Missing: ${join(", ", [for label, endpoint in var.redshift_endpoints : label if length(endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids) == 0])}."
  }
}
