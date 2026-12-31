variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. Without domain_name a change is refused at plan, because it would delete the domain."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. Without domain_name a change is refused at plan, because it would delete the domain."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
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

variable "domain_name" {
  description = "Own name of the domain, 3 to 28 lowercase letters, digits and -. Null (default) is <application>-<environment>-<name>, which must then fit. A change is refused at plan, because it would delete the domain with its data."
  type        = string
  default     = null

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,27}$", coalesce(var.domain_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The name of the domain must have 3 to 28 lowercase letters, digits and -, and start with a letter. Got \"${coalesce(var.domain_name, "${var.application}-${var.environment}-${var.name}")}\". Set a short domain_name."
  }
}

variable "engine_version" {
  description = "Version of OpenSearch, such as 3.9 (default). AWS offers 3.1, 3.3, 3.5, 3.7 and 3.9. Only 3.x: for 2.x and Elasticsearch AWS ends the standard support in 2027 and then charges more. A higher version upgrades in place. A lower one is not possible: the apply fails and the domain stays."
  type        = string
  default     = "3.9"
  nullable    = false

  validation {
    condition     = can(regex("^3\\.[0-9]{1,2}$", var.engine_version)) && !contains(["3.0", "3.2", "3.4", "3.6", "3.8"], var.engine_version)
    error_message = "engine_version must be a version that AWS offers: 3.1, 3.3, 3.5, 3.7, 3.9 or later. Got \"${var.engine_version}\"."
  }
}

variable "data_nodes" {
  description = "Servers that hold the data: type (m7g.medium.search), count (1, with public_access one for each of its zones) and disk_gib for each one (10, the smallest that AWS takes, and 20 for or1, or2 and om2). A full disk blocks writes, so raise disk_gib with your data. With one, the search is down when it or its zone fails. For high availability set count to 2 or more, best 3: with a private domain it takes one zone for each server, up to the number of subnets. iops (3000) and mib_per_second (125) are the speed of the disk. The price includes more for disks above 170 GiB, see the README. Types with own disks (i4i, i7i, i8g, i8ge, im4gn, oi2, r7gd, r8gd) take no disk settings. More than 10 servers need master_nodes. A change moves the data to new servers without downtime, but count on no way back from or1, or2, om2 and oi2 to other types."
  type = object({
    type           = optional(string, "m7g.medium.search")
    count          = optional(number, null)
    disk_gib       = optional(number, null)
    iops           = optional(number, null)
    mib_per_second = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex(local.type_pattern, var.data_nodes.type))
    error_message = "data_nodes.type must be a current type, such as m7g.large.search, r8g.xlarge.search or or2.large.search. Old generations are not allowed, and medium exists only for m7g, r7g, r7gd, m8g, r8g, r8gd, or1 and or2. Got \"${var.data_nodes.type}\"."
  }

  validation {
    condition     = coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones)) >= (var.public_access == null ? 1 : var.public_access.zones) && coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones)) <= 1002 && floor(coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones))) == coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones))
    error_message = "data_nodes.count must be a whole number, at least 1 and one for each zone of public_access, and at most 1002. Got ${coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones))}. Set data_nodes.count, or lower public_access.zones."
  }

  validation {
    condition     = !startswith(var.data_nodes.type, "t3.") || coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones)) <= 10
    error_message = "T3 allows at most 10 data nodes. Got ${coalesce(var.data_nodes.count, (var.public_access == null ? 1 : var.public_access.zones))}."
  }

  validation {
    condition     = !can(regex(local.own_disk_pattern, var.data_nodes.type)) || (var.data_nodes.disk_gib == null && var.data_nodes.iops == null && var.data_nodes.mib_per_second == null)
    error_message = "${var.data_nodes.type} has its own disks. Remove disk_gib, iops and mib_per_second."
  }

  validation {
    condition     = coalesce(var.data_nodes.disk_gib, (startswith(var.data_nodes.type, "o") ? 20 : 10)) >= (startswith(var.data_nodes.type, "o") ? 20 : 10) && coalesce(var.data_nodes.disk_gib, (startswith(var.data_nodes.type, "o") ? 20 : 10)) <= 36864 && floor(coalesce(var.data_nodes.disk_gib, (startswith(var.data_nodes.type, "o") ? 20 : 10))) == coalesce(var.data_nodes.disk_gib, (startswith(var.data_nodes.type, "o") ? 20 : 10))
    error_message = "data_nodes.disk_gib must be a whole number from 10 (20 for or1, or2 and om2) to 36864. Got ${coalesce(var.data_nodes.disk_gib, (startswith(var.data_nodes.type, "o") ? 20 : 10))}."
  }

  validation {
    condition     = coalesce(var.data_nodes.iops, 3000) >= 3000 && coalesce(var.data_nodes.iops, 3000) <= 80000 && coalesce(var.data_nodes.mib_per_second, 125) >= 125 && coalesce(var.data_nodes.mib_per_second, 125) <= 2000
    error_message = "data_nodes.iops must be 3000 to 80000 and mib_per_second 125 to 2000. Got ${coalesce(var.data_nodes.iops, 3000)} and ${coalesce(var.data_nodes.mib_per_second, 125)}."
  }
}

variable "master_nodes" {
  description = "Own servers that lead the domain and hold no data: type (m7g.medium.search) and count, 3 (default) or 5. Null (default) lets the data nodes do it. Take them for production, and for standby, coordinator_nodes and warm_nodes, which need them."
  type = object({
    type  = optional(string, "m7g.medium.search")
    count = optional(number, 3)
  })
  default = null

  validation {
    condition     = var.master_nodes == null ? true : can(regex(local.type_pattern, var.master_nodes.type)) && contains([3, 5], var.master_nodes.count)
    error_message = "master_nodes.type must be a current type, such as m7g.large.search, and count 3 or 5: with 2 the domain stops when one fails. Got ${jsonencode(var.master_nodes)}."
  }

  validation {
    condition     = var.master_nodes == null ? true : !can(regex("^(or1|or2|om2|oi2|im4gn)\\.", var.data_nodes.type)) || can(regex("^[a-z]+[0-9]g[a-z]*\\.", var.master_nodes.type))
    error_message = "Data nodes of the type ${var.data_nodes.type} need master nodes with Graviton, such as m7g.medium.search. Got ${try(var.master_nodes.type, "null")}."
  }

  validation {
    condition     = var.master_nodes != null || local.data_count <= 10
    error_message = "master_nodes are needed for more than 10 data_nodes. Got ${local.data_count}."
  }
}

variable "coordinator_nodes" {
  description = "Own servers that take the requests and join the answers, for heavy searches: type (m7g.medium.search, like the data nodes; take the size of your data nodes when they are larger) and count (2). Each needs at least the memory of a data node (up to 64 GiB), and all together 10 percent of their CPUs, or AWS stops the change. Null (default) lets the data nodes do it. To take them away again set enabled = false first: when the input only goes, AWS keeps them, and you pay. Needs master_nodes."
  type = object({
    enabled = optional(bool, true)
    type    = optional(string, "m7g.medium.search")
    count   = optional(number, 2)
  })
  default = null

  validation {
    condition     = var.coordinator_nodes == null ? true : can(regex(local.type_pattern, var.coordinator_nodes.type)) && var.coordinator_nodes.count >= 2 && floor(var.coordinator_nodes.count) == var.coordinator_nodes.count
    error_message = "coordinator_nodes.type must be a current type, such as m7g.large.search, and count a whole number from 2. Got ${jsonencode(var.coordinator_nodes)}."
  }

  validation {
    condition     = var.coordinator_nodes == null || var.master_nodes != null
    error_message = "coordinator_nodes need master_nodes."
  }
}

variable "warm_nodes" {
  description = "Cheaper servers for old data, which lies in S3: type (ultrawarm1.medium.search) and count (2). ultrawarm1 types hold data that is only read, and allow cold = true, the cheapest place for data that nobody searches. oi2 types up to 8xlarge can also write, and need data nodes of the types or1, or2, om2 or oi2. Null (default) is off. Needs master_nodes. Your index policies move the data."
  type = object({
    type  = optional(string, "ultrawarm1.medium.search")
    count = optional(number, 2)
    cold  = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.warm_nodes == null ? true : can(regex("^(ultrawarm1\\.(medium|large)|oi2\\.(large|xlarge|2xlarge|4xlarge|8xlarge))\\.search$", var.warm_nodes.type)) && var.warm_nodes.count >= 2 && var.warm_nodes.count <= 150 && floor(var.warm_nodes.count) == var.warm_nodes.count
    error_message = "warm_nodes.type must be ultrawarm1.medium.search, ultrawarm1.large.search or oi2.large.search to oi2.8xlarge.search, and count 2 to 150. Got ${jsonencode(var.warm_nodes)}."
  }

  validation {
    condition     = var.warm_nodes == null || (var.master_nodes != null && !startswith(var.data_nodes.type, "t3."))
    error_message = "warm_nodes need master_nodes, and data nodes that are not T3."
  }

  validation {
    condition     = var.warm_nodes == null ? true : !startswith(var.warm_nodes.type, "oi2.") || (!var.warm_nodes.cold && can(regex("^(or1|or2|om2|oi2)\\.", var.data_nodes.type)) && var.engine_version != "3.1")
    error_message = "warm_nodes of the type oi2 need engine_version 3.3 or later, data nodes of the types or1, or2, om2 or oi2, and cold = false."
  }
}

variable "standby" {
  description = "Keep one of three zones ready but idle, so that the loss of a zone is not felt: 99.99 percent in place of 99.9. Needs three subnets, master_nodes and data nodes in multiples of three. Each index then needs two copies."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.standby || (local.zone_count == 3 && var.master_nodes != null && local.data_count % 3 == 0 && try(var.warm_nodes.count % 3 == 0, true))
    error_message = "standby needs three zones, master_nodes, and data_nodes and warm_nodes in multiples of three: set data_nodes.count to 3 or more, with three subnets or public_access.zones = 3. Got ${local.zone_count} zones and ${local.data_count} data nodes."
  }

  validation {
    condition     = !var.standby || alltrue([for type in compact([var.data_nodes.type, try(var.master_nodes.type, null)]) : can(regex("^(r7g|c7g|m7g|r7gd|or1|or2|om2|oi2)\\.", type))])
    error_message = "standby works only with the types c7g, m7g, r7g, r7gd, or1, or2, om2 and oi2, also for master_nodes."
  }
}

variable "subnets" {
  description = "Private subnets by zone name, one for each zone, 1 to 3, such as { eu-west-1a = subnet-... }. subnet_ids_by_zone of network/vpc fits. The domain takes one zone for each data node, the first by zone name, so with the default of one server only the first subnet is used. Each used one needs three free addresses for each data node in it. Leave it out only with public_access. A domain cannot move between a VPC and the internet, or to another VPC."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.subnets) <= 3 && alltrue([for id in values(var.subnets) : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "subnets must be 1 to 3 subnet IDs, subnet-... Got ${jsonencode(var.subnets)}."
  }

  validation {
    condition     = (length(var.subnets) > 0) != (var.public_access != null)
    error_message = "Set either subnets, for a private domain, or public_access."
  }
}

variable "security_group_ids" {
  description = "Security groups of the domain, 1 to 5. They must allow port 443 from your apps and people. Needed with subnets. Make them with network/security-group."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) <= 5 && alltrue([for id in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "security_group_ids must be at most 5 security group IDs, sg-... Got ${jsonencode(var.security_group_ids)}."
  }

  validation {
    condition     = (length(var.security_group_ids) > 0) == (length(var.subnets) > 0)
    error_message = "security_group_ids and subnets belong together: set both, or neither."
  }
}

variable "public_access" {
  description = "Put the domain on the internet in place of a VPC, in this number of zones (1), with at least one data node in each; 2 or 3 are high availability. Everybody can then reach the address, and only the login protects the data. Null (default) keeps it private. It cannot be changed later."
  type = object({
    zones = optional(number, 1)
  })
  default = null

  validation {
    condition     = var.public_access == null ? true : contains([1, 2, 3], var.public_access.zones)
    error_message = "public_access.zones must be 1, 2 or 3."
  }
}

variable "ip_type" {
  description = "Addresses of the domain: ipv4 (default) or dualstack, which adds IPv6. There is no way back from dualstack: the apply then fails and the domain stays."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "dualstack"], var.ip_type)
    error_message = "ip_type must be ipv4 or dualstack. Got \"${var.ip_type}\"."
  }
}

variable "tls_policy" {
  description = "Oldest TLS that clients may use. The default takes TLS 1.2 with forward secrecy and TLS 1.3."
  type        = string
  default     = "Policy-Min-TLS-1-2-PFS-2023-10"
  nullable    = false

  validation {
    condition     = contains(["Policy-Min-TLS-1-2-PFS-2023-10", "Policy-Min-TLS-1-2-RFC9151-FIPS-2024-08"], var.tls_policy)
    error_message = "tls_policy must be Policy-Min-TLS-1-2-PFS-2023-10 or Policy-Min-TLS-1-2-RFC9151-FIPS-2024-08. Got \"${var.tls_policy}\"."
  }
}

variable "custom_domain" {
  description = "Own name for the domain, such as search.example.com, with the ARN of its certificate from security/acm in this Region. Point a CNAME record at the output endpoint."
  type = object({
    name            = string
    certificate_arn = string
  })
  default = null

  validation {
    condition     = var.custom_domain == null ? true : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z0-9-]{2,63}$", var.custom_domain.name)) && can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.custom_domain.certificate_arn))
    error_message = "custom_domain needs a name such as search.example.com and the ARN of an ACM certificate. Got ${jsonencode(var.custom_domain)}."
  }
}

variable "encryption" {
  description = "Encryption of the data: customer_key uses kms_key_arn, aws_key uses the key of AWS for OpenSearch. A change is refused at plan, because AWS would need a new domain."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the data and the logs. Needed with encryption customer_key. Create it with security/kms. A change is refused at plan, because AWS would need a new domain."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "admin_role_arn" {
  description = "ARN of the IAM role that may do everything in the domain and gives rights to others there. Use a role that only few people can take, not the role of an app."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", var.admin_role_arn))
    error_message = "admin_role_arn must be the ARN of an IAM role. Got \"${var.admin_role_arn}\"."
  }
}

variable "clients" {
  description = "IAM roles and users that the policy of the domain lets in, by a label: principal_arns and access, read (default) or write. Needed for other accounts; roles of this account can also use reader_policy_json or writer_policy_json. This opens only the outer door: map the role inside OpenSearch too, or it sees nothing."
  type = map(object({
    principal_arns = list(string)
    access         = optional(string, "read")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, client in var.clients : can(regex("^[a-z][a-z0-9-]*$", label)) && length(client.principal_arns) > 0 && alltrue([for arn in client.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", arn))])])
    error_message = "clients need principal_arns with ARNs of IAM roles or users, and labels with lowercase letters, digits and -. Got ${jsonencode(var.clients)}."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : contains(["read", "write"], client.access)])
    error_message = "clients[*].access must be read or write."
  }
}

variable "saml" {
  description = "Login to the dashboards with your company login (SAML): entity_id (an address) and metadata_xml of the identity provider, admin_group (gets all rights), group_attribute, user_attribute, and session_minutes (60). The policy of the domain then lets requests without an IAM role reach the login."
  type = object({
    entity_id       = string
    metadata_xml    = string
    admin_group     = optional(string, null)
    group_attribute = optional(string, null)
    user_attribute  = optional(string, null)
    session_minutes = optional(number, 60)
  })
  default = null

  validation {
    condition     = var.saml == null ? true : length(var.saml.entity_id) >= 8 && length(var.saml.entity_id) <= 512 && strcontains(var.saml.metadata_xml, "EntityDescriptor") && var.saml.session_minutes >= 1 && var.saml.session_minutes <= 1440
    error_message = "saml needs an entity_id with 8 to 512 characters, metadata_xml with the XML of the identity provider, and session_minutes from 1 to 1440."
  }

  validation {
    condition     = var.saml == null ? true : can(regex("^[A-Za-z][A-Za-z0-9+.-]*:", var.saml.entity_id))
    error_message = "saml.entity_id must be an address, such as https://login.example.com/saml. Got \"${try(var.saml.entity_id, "null")}\"."
  }

  validation {
    condition     = var.saml == null || var.cognito == null
    error_message = "Use either saml or cognito: the dashboards take only one login."
  }
}

variable "cognito" {
  description = "Login to the dashboards with a user pool of security/cognito, which needs its input domain: user_pool_id and identity_pool_id. Name the role of the identity pool in clients. The module makes the role that OpenSearch needs, with managed_policy_arns and permissions_boundary_arn, or takes role = { arn }."
  type = object({
    user_pool_id             = string
    identity_pool_id         = string
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.cognito == null ? true : can(regex("^[a-z0-9-]+_[A-Za-z0-9]+$", var.cognito.user_pool_id)) && can(regex("^[a-z0-9-]+:[0-9a-f-]{36}$", var.cognito.identity_pool_id))
    error_message = "cognito needs user_pool_id, such as eu-west-1_AbCdEf123, and identity_pool_id, such as eu-west-1:0d4b3c7e-..."
  }

  validation {
    condition     = var.cognito == null ? true : var.cognito.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.cognito.role.arn)) && length(var.cognito.managed_policy_arns) == 0 && var.cognito.permissions_boundary_arn == null)
    error_message = "cognito.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }
}

variable "jwt" {
  description = "Login of apps with a signed token (JWT): jwks_url, where the public keys are, or public_key as PEM. user_claim (sub) and roles_claim (roles) say where the name and the roles are in the token. The policy of the domain then lets requests without an IAM role reach the login."
  type = object({
    jwks_url    = optional(string, null)
    public_key  = optional(string, null)
    user_claim  = optional(string, "sub")
    roles_claim = optional(string, "roles")
  })
  default = null

  validation {
    condition     = var.jwt == null ? true : (var.jwt.jwks_url != null) != (var.jwt.public_key != null) && (var.jwt.jwks_url == null ? true : startswith(var.jwt.jwks_url, "https://")) && (var.jwt.public_key == null ? true : strcontains(var.jwt.public_key, "PUBLIC KEY"))
    error_message = "jwt needs either jwks_url, which starts with https://, or public_key as PEM."
  }

  validation {
    condition     = try(var.jwt.jwks_url, null) == null || var.engine_version != "3.1"
    error_message = "jwt.jwks_url needs engine_version 3.3 or later."
  }
}

variable "identity_center" {
  description = "Let people of IAM Identity Center use the domain through an OpenSearch UI application: instance_arn, user_name_from (UserId, UserName or Email) and group_name_from (GroupId or GroupName). It does not change the login of the dashboards of the domain."
  type = object({
    instance_arn    = string
    user_name_from  = optional(string, "UserId")
    group_name_from = optional(string, "GroupId")
  })
  default = null

  validation {
    condition     = var.identity_center == null ? true : can(regex("^arn:aws[a-z-]*:sso:::instance/(sso)?ins-[A-Za-z0-9.-]{16}$", var.identity_center.instance_arn)) && contains(["UserId", "UserName", "Email"], var.identity_center.user_name_from) && contains(["GroupId", "GroupName"], var.identity_center.group_name_from)
    error_message = "identity_center.instance_arn must be arn:aws:sso:::instance/ssoins-..., user_name_from UserId, UserName or Email, and group_name_from GroupId or GroupName. Got ${jsonencode(var.identity_center)}."
  }
}

variable "ai" {
  description = "Features for AI. natural_language lets people ask in plain words, which AWS answers with a model; AWS turns it on by itself for new domains. s3_vectors keeps vectors in S3 for less money; it needs data nodes of the types or1, or2, om2 or oi2, and its indexes are not in the backups of AWS. gpu_vectors builds vector indexes on GPUs, paid by use. Null (default) leaves them as they are. To turn one off, set it to false and do not remove ai, because AWS then keeps it on. Before you turn off s3_vectors, delete the indexes that use it."
  type = object({
    natural_language = optional(bool, false)
    s3_vectors       = optional(bool, false)
    gpu_vectors      = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.ai == null ? true : !var.ai.s3_vectors || can(regex("^(or1|or2|om2|oi2)\\.", var.data_nodes.type))
    error_message = "ai.s3_vectors needs data_nodes of the types or1, or2, om2 or oi2. Got ${var.data_nodes.type}."
  }
}

variable "maintenance" {
  description = "Work of AWS on the domain, always in the ten quiet hours after start_hour and start_minute in UTC (0:00). software_updates (true) installs new service software. auto_tune (true) adjusts memory and queues, not on T3. save_capacity = true changes nodes in small groups, for big domains where AWS has too few free servers."
  type = object({
    start_hour       = optional(number, 0)
    start_minute     = optional(number, 0)
    software_updates = optional(bool, true)
    auto_tune        = optional(bool, true)
    save_capacity    = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(range(24), var.maintenance.start_hour) && contains(range(60), var.maintenance.start_minute)
    error_message = "maintenance.start_hour must be 0 to 23 and start_minute 0 to 59. Got ${var.maintenance.start_hour} and ${var.maintenance.start_minute}."
  }

  validation {
    condition     = !var.standby || var.maintenance.auto_tune
    error_message = "standby needs maintenance.auto_tune = true."
  }
}

variable "advanced_options" {
  description = "Settings of OpenSearch that AWS lets you change, as strings: rest.action.multi.allow_explicit_index, indices.fielddata.cache.size, indices.query.bool.max_clause_count and override_main_response_version. Empty (default) keeps the values of AWS."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setsubtract(keys(var.advanced_options), ["rest.action.multi.allow_explicit_index", "indices.fielddata.cache.size", "indices.query.bool.max_clause_count", "override_main_response_version"])) == 0
    error_message = "advanced_options takes only rest.action.multi.allow_explicit_index, indices.fielddata.cache.size, indices.query.bool.max_clause_count and override_main_response_version. Got ${join(", ", keys(var.advanced_options))}."
  }
}

variable "packages" {
  description = "Own dictionaries and plugins from S3, by a label: bucket, key, and type dictionary (default, a text file) or plugin (a zip file for this engine_version). A dictionary must not be encrypted with a KMS key. A new file at the same key is not seen: use a new key. At most 32 characters for <domain>-<label>."
  type = map(object({
    bucket = string
    key    = string
    type   = optional(string, "dictionary")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, package in var.packages : can(regex("^[a-z][a-z0-9-]*$", label)) && length("${local.domain_name}-${label}") <= 32 && contains(["dictionary", "plugin"], package.type)])
    error_message = "packages need labels with lowercase letters, digits and -, with at most 32 characters for ${local.domain_name}-<label>, and type dictionary or plugin. Got ${jsonencode({ for label, package in var.packages : label => package.type })}."
  }

  validation {
    condition     = alltrue([for package in values(var.packages) : can(regex("^[a-z0-9.-]{3,63}$", package.bucket)) && length(package.key) > 0 && endswith(package.key, package.type == "plugin" ? ".zip" : ".txt")])
    error_message = "packages[*].bucket must be the name of a bucket, and key ends with .txt for a dictionary and .zip for a plugin."
  }
}

variable "vpc_endpoints" {
  description = "Entrances to the domain in other VPCs of this account, by a label: subnet_ids, one for each zone, and security_group_ids that allow port 443. Each one is paid by the hour. Only for a domain in a VPC."
  type = map(object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for endpoint in values(var.vpc_endpoints) : length(endpoint.subnet_ids) > 0 && length(endpoint.security_group_ids) > 0 && alltrue([for id in endpoint.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && alltrue([for id in endpoint.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])])
    error_message = "vpc_endpoints[*] need subnet_ids, subnet-..., and security_group_ids, sg-..."
  }

  validation {
    condition     = length(var.vpc_endpoints) + length(var.vpc_endpoint_accounts) == 0 || var.public_access == null
    error_message = "vpc_endpoints and vpc_endpoint_accounts work only for a domain in a VPC, without public_access."
  }
}

variable "vpc_endpoint_accounts" {
  description = "Other accounts that may make an entrance to this domain in their own VPC. Their roles also need an entry in clients."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.vpc_endpoint_accounts : can(regex("^[0-9]{12}$", id))])
    error_message = "vpc_endpoint_accounts must be account IDs with 12 digits. Got ${join(", ", var.vpc_endpoint_accounts)}."
  }
}

variable "connections" {
  description = "Other domains that this one may search or copy from, by a label that you use in the query as <label>:<index>: domain_arn, and skip_when_down = true to answer without it when it cannot be reached. Not with T3. A domain of this account and Region is accepted here; the owner of any other one accepts it with accept_connections."
  type = map(object({
    domain_arn     = string
    skip_when_down = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, connection in var.connections : can(regex("^[a-z][a-z0-9-]{1,99}$", label)) && can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]{2,27}$", connection.domain_arn))])
    error_message = "connections need labels with 2 to 100 lowercase letters, digits and -, and domain_arn as the ARN of a domain. Got ${jsonencode(var.connections)}."
  }

  validation {
    condition     = length(var.connections) == 0 || !startswith(var.data_nodes.type, "t3.")
    error_message = "connections do not work with T3. Take another data_nodes.type. Got ${var.data_nodes.type}."
  }
}

variable "accept_connections" {
  description = "Connections that a domain of another account or Region asked for, by a label: the ID from its output connection_ids."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for id in values(var.accept_connections) : length(id) >= 10 && length(id) <= 256])
    error_message = "accept_connections must be IDs of connections, 10 to 256 characters."
  }
}

variable "logs" {
  description = "Logs of the domain in CloudWatch, off by default: set create = true. types: errors, slow_searches and slow_writes (default), and audit, which says who did what. Each has its own log group for retention_in_days (3). Slow logs and audit also need a setting inside OpenSearch, see the README."
  type = object({
    create            = optional(bool, false)
    types             = optional(set(string), ["errors", "slow_searches", "slow_writes"])
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.logs.types) > 0 && length(setsubtract(var.logs.types, ["errors", "slow_searches", "slow_writes", "audit"])) == 0
    error_message = "logs.types must be errors, slow_searches, slow_writes or audit. Got ${join(", ", var.logs.types)}."
  }

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a number that CloudWatch allows, such as 3, 7, 14, 30, 90 or 365. Got ${var.logs.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys and defaults are in the README, such as cluster_red, disk_space (25 percent of the disk left), cpu (80 percent) and node_missing. nodes that you do not have get no alarm."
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

variable "alerts" {
  description = "Messages to an SNS topic about events that have no metric, by your own label, off by default. events: cluster (red cluster repaired from a backup), warnings (disk, shards, memory, a server that is replaced), software (updates of AWS), auto_tune, domain (key or change problems) and vpc_endpoints. Default: cluster, warnings, software and domain. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["cluster", "warnings", "software", "domain"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : can(regex("^[a-z][a-z0-9-]*$", label)) && length("${local.rendered_name}-opensearch-${label}") <= 64])
    error_message = "alerts labels have only lowercase letters, digits and -, and ${local.rendered_name}-opensearch-<label> at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, keys(local.alert_types))) == 0])
    error_message = "alerts[*].events must be from ${join(", ", keys(local.alert_types))}."
  }
}
