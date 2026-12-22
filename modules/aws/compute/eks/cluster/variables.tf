variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>, which is the cluster name, and the Application tag. Starts with a letter or digit; letters, digits, - and _ only (the EKS cluster name character set)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.application))
    error_message = "application must start with a letter or digit and contain only letters, digits, - and _ (the EKS cluster name character set). Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which is the cluster name (1 to 100 characters). Letters, digits, - and _ only. Changing it replaces the cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, - and _ (the EKS cluster name character set). Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The rendered cluster name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters (\"${var.application}-${var.environment}-${var.name}\"). Allowed: at most 100 characters (EKS cluster name limit)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource (cluster, cluster role, security group, log group, access entries, alarms, and the backup vault, plan and role). At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws: in any case, must be unique ignoring case, and must not be a case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS allows 50 per resource and the module adds 4 governance tags). Got ${length(var.tags)}."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition     = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "tags keys must be unique ignoring case (IAM, which tags the cluster role, treats tag keys case-insensitively). Got: ${join(", ", keys(var.tags))}."
  }

  validation {
    condition = alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must not differ only by case from a governance tag (Application, Environment, Name, ManagedBy). Invalid: ${join(", ", [for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the cluster's Kubernetes API data (envelope encryption), the control-plane log group and the backup vault (backup.vault = \"create\"). Required. ARN form only (EKS and CloudWatch Logs take the key ARN; no key ID, no alias). The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, customer managed and in the cluster's account, Region and partition. Create the key with security/kms at the root of your stack and pass its arn. Changing it replaces the cluster."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.kms_key_arn) <= 256 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id>, where <key-id> is a 36-character key ID or mrk-<32 hex> for a multi-Region key). Key IDs, aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN (20 to 2,048 characters, in the current partition) set as the permissions boundary of the cluster role and of the AWS Backup service role (backup.create). null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "kubernetes" {
  description = "Kubernetes settings. version (required, for example 1.33) must be in EKS standard support; the upgrade policy is fixed to STANDARD, so EKS upgrades the cluster at the end of standard support and extended support is never used. ip_family is ipv4 (default) or ipv6. service_ipv4_cidr (ipv4 only, optional) is a /12 to /24 inside 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16 that does not overlap the VPC. ip_family and service_ipv4_cidr replace the cluster when changed."
  type = object({
    version           = string
    ip_family         = optional(string, "ipv4")
    service_ipv4_cidr = optional(string)
  })
  nullable = false

  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.kubernetes.version))
    error_message = "kubernetes.version must be a Kubernetes minor version such as 1.33 (^1\\.[0-9]{2}$). Got \"${var.kubernetes.version}\"."
  }

  validation {
    condition     = contains(["ipv4", "ipv6"], var.kubernetes.ip_family)
    error_message = "kubernetes.ip_family must be ipv4 or ipv6. Got \"${var.kubernetes.ip_family}\"."
  }

  validation {
    condition     = var.kubernetes.service_ipv4_cidr == null || var.kubernetes.ip_family == "ipv4"
    error_message = "kubernetes.service_ipv4_cidr can only be set with ip_family ipv4; an ipv6 cluster takes its service range from fc00::/7. Got ip_family \"${var.kubernetes.ip_family}\" and service_ipv4_cidr \"${coalesce(var.kubernetes.service_ipv4_cidr, "null")}\"."
  }

  validation {
    condition = var.kubernetes.service_ipv4_cidr == null ? true : (
      can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}/[0-9]{1,2}$", var.kubernetes.service_ipv4_cidr)) &&
      try(cidrsubnet(var.kubernetes.service_ipv4_cidr, 0, 0) == var.kubernetes.service_ipv4_cidr, false) &&
      try(tonumber(split("/", var.kubernetes.service_ipv4_cidr)[1]) >= 12 && tonumber(split("/", var.kubernetes.service_ipv4_cidr)[1]) <= 24, false) &&
      try(anytrue([
        for block in local.private_ipv4_blocks :
        tonumber(split("/", var.kubernetes.service_ipv4_cidr)[1]) >= tonumber(split("/", block)[1]) &&
        cidrsubnet("${split("/", var.kubernetes.service_ipv4_cidr)[0]}/${split("/", block)[1]}", 0, 0) == block
      ]), false)
    )
    error_message = "kubernetes.service_ipv4_cidr must be an IPv4 network address (host bits zero) with a prefix from /12 to /24 inside ${join(", ", local.private_ipv4_blocks)}. Got \"${coalesce(var.kubernetes.service_ipv4_cidr, "null")}\"."
  }
}

variable "network" {
  description = "Cluster network. vpc_id is the cluster VPC (DNS support and DNS hostnames must be on). subnet_ids are at least 2 subnets of that VPC in at least 2 Availability Zones, each with at least 6 free IP addresses, not on Outposts and not in the AZ IDs EKS does not support (use1-az3, usw1-az2, cac1-az3). security_group_ids are extra security groups for the control-plane network interfaces; with the module's own group at most 4 in total."
  type = object({
    vpc_id             = string
    subnet_ids         = list(string)
    security_group_ids = optional(list(string), [])
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8}([0-9a-f]{9})?$", var.network.vpc_id))
    error_message = "network.vpc_id must be a VPC ID (vpc- followed by 8 or 17 hex characters). Got \"${var.network.vpc_id}\"."
  }

  validation {
    condition     = length(var.network.subnet_ids) >= 2 && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids must hold at least 2 distinct subnet IDs (EKS needs subnets in at least 2 Availability Zones). Got ${jsonencode(var.network.subnet_ids)}."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8}([0-9a-f]{9})?$", id))])
    error_message = "network.subnet_ids must be subnet IDs (subnet- followed by 8 or 17 hex characters). Invalid: ${join(", ", [for id in var.network.subnet_ids : id if !can(regex("^subnet-[0-9a-f]{8}([0-9a-f]{9})?$", id))])}."
  }

  validation {
    condition     = alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8}([0-9a-f]{9})?$", id))]) && length(distinct(var.network.security_group_ids)) == length(var.network.security_group_ids)
    error_message = "network.security_group_ids must be distinct security group IDs (sg- followed by 8 or 17 hex characters). Got ${jsonencode(var.network.security_group_ids)}."
  }

  validation {
    condition     = length(var.network.security_group_ids) + (var.security_group.create ? 1 : 0) <= 4
    error_message = "The cluster takes at most 4 control-plane security groups (EKS limit). Got ${length(var.network.security_group_ids)} in network.security_group_ids plus ${var.security_group.create ? 1 : 0} created by the module (security_group.create = ${var.security_group.create})."
  }
}

variable "security_group" {
  description = "Additional control-plane security group owned by the module. create (default true) creates it with no egress rules (the EKS-managed cluster security group carries egress). api_ingress adds TCP 443 ingress rules to it, keyed by a stable name; each rule has exactly one source: cidr_ipv4, cidr_ipv6, prefix_list_id or security_group_id. api_ingress needs create = true."
  type = object({
    create = optional(bool, true)
    api_ingress = optional(map(object({
      description       = optional(string)
      cidr_ipv4         = optional(string)
      cidr_ipv6         = optional(string)
      prefix_list_id    = optional(string)
      security_group_id = optional(string)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.security_group.create || length(var.security_group.api_ingress) == 0
    error_message = "security_group.api_ingress rules need the module's security group (security_group.create = true). Got create = false with rules ${join(", ", keys(var.security_group.api_ingress))}."
  }

  validation {
    condition     = !var.security_group.create || !startswith(lower(var.application), "sg-") && lower(var.application) != "sg"
    error_message = "The security group name ${var.application}-${var.environment}-${var.name}-control-plane would start with sg-, which AWS reserves. Change application or set security_group.create = false."
  }

  validation {
    condition     = alltrue([for key in keys(var.security_group.api_ingress) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "security_group.api_ingress keys must match ^[a-z][a-z0-9_-]{0,63}$. Invalid: ${join(", ", [for key in keys(var.security_group.api_ingress) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition = alltrue([
      for rule in values(var.security_group.api_ingress) :
      length([for source in [rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.security_group_id] : source if source != null]) == 1
    ])
    error_message = "Each security_group.api_ingress rule needs exactly one source of cidr_ipv4, cidr_ipv6, prefix_list_id or security_group_id. Invalid: ${join(", ", [for key, rule in var.security_group.api_ingress : key if length([for source in [rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.security_group_id] : source if source != null]) != 1])}."
  }

  validation {
    condition = alltrue([
      for rule in values(var.security_group.api_ingress) : alltrue([
        rule.cidr_ipv4 == null ? true : can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}/[0-9]{1,2}$", rule.cidr_ipv4)) && try(cidrsubnet(rule.cidr_ipv4, 0, 0) == rule.cidr_ipv4, false),
        rule.cidr_ipv6 == null ? true : strcontains(rule.cidr_ipv6, ":") && try(cidrsubnet(rule.cidr_ipv6, 0, 0) == rule.cidr_ipv6, false),
        rule.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]{8}([0-9a-f]{9})?$", rule.prefix_list_id)),
        rule.security_group_id == null ? true : can(regex("^sg-[0-9a-f]{8}([0-9a-f]{9})?$", rule.security_group_id)),
      ])
    ])
    error_message = "security_group.api_ingress sources must be an IPv4 network CIDR, an IPv6 network CIDR in canonical lowercase form, a prefix list ID (pl-...) or a security group ID (sg-...). Invalid rules: ${join(", ", [for key, rule in var.security_group.api_ingress : key if !alltrue([
      rule.cidr_ipv4 == null ? true : can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}/[0-9]{1,2}$", rule.cidr_ipv4)) && try(cidrsubnet(rule.cidr_ipv4, 0, 0) == rule.cidr_ipv4, false),
      rule.cidr_ipv6 == null ? true : strcontains(rule.cidr_ipv6, ":") && try(cidrsubnet(rule.cidr_ipv6, 0, 0) == rule.cidr_ipv6, false),
      rule.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]{8}([0-9a-f]{9})?$", rule.prefix_list_id)),
      rule.security_group_id == null ? true : can(regex("^sg-[0-9a-f]{8}([0-9a-f]{9})?$", rule.security_group_id)),
    ])])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.security_group.api_ingress) : rule.description == null ? true : can(regex("^[A-Za-z0-9. _:/()#,@\\[\\]+=&;{}!$*-]{1,255}$", rule.description))])
    error_message = "security_group.api_ingress descriptions must be 1 to 255 characters of letters, digits, spaces and . _ - : / ( ) # , @ [ ] + = & ; { } ! $ *. Invalid: ${join(", ", [for key, rule in var.security_group.api_ingress : key if rule.description == null ? false : !can(regex("^[A-Za-z0-9. _:/()#,@\\[\\]+=&;{}!$*-]{1,255}$", rule.description))])}."
  }
}

variable "endpoint" {
  description = "API server endpoint access. private_access (default true) and public_access (default false); at least one must be on. public_access needs explicit public_access_cidrs (at most 40, IPv6 only on an ipv6 cluster); 0.0.0.0/0 or ::/0 also needs allow_any_cidr = true. public_access_cidrs must be empty while public_access is off."
  type = object({
    private_access      = optional(bool, true)
    public_access       = optional(bool, false)
    public_access_cidrs = optional(list(string), [])
    allow_any_cidr      = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.endpoint.private_access || var.endpoint.public_access
    error_message = "endpoint.private_access and endpoint.public_access cannot both be false; EKS supports private only, public and private, or public only. Got private_access = false, public_access = false."
  }

  validation {
    condition     = !var.endpoint.public_access || length(var.endpoint.public_access_cidrs) > 0
    error_message = "endpoint.public_access = true needs explicit endpoint.public_access_cidrs (EKS would otherwise open the endpoint to 0.0.0.0/0). Got an empty list."
  }

  validation {
    condition     = var.endpoint.public_access || length(var.endpoint.public_access_cidrs) == 0
    error_message = "endpoint.public_access_cidrs must be empty while endpoint.public_access = false. Got ${jsonencode(var.endpoint.public_access_cidrs)}."
  }

  validation {
    condition     = var.endpoint.allow_any_cidr || length(setintersection(var.endpoint.public_access_cidrs, ["0.0.0.0/0", "::/0"])) == 0
    error_message = "endpoint.public_access_cidrs contains ${join(", ", setintersection(var.endpoint.public_access_cidrs, ["0.0.0.0/0", "::/0"]))}, which opens the API endpoint to the internet. Set endpoint.allow_any_cidr = true to accept it."
  }

  validation {
    condition     = alltrue([for cidr in var.endpoint.public_access_cidrs : try(cidrsubnet(cidr, 0, 0) == cidr, false)]) && length(distinct(var.endpoint.public_access_cidrs)) == length(var.endpoint.public_access_cidrs)
    error_message = "endpoint.public_access_cidrs must be distinct network CIDRs (host bits zero, IPv6 in canonical lowercase form). Invalid: ${join(", ", [for cidr in var.endpoint.public_access_cidrs : cidr if !try(cidrsubnet(cidr, 0, 0) == cidr, false)])}."
  }

  validation {
    condition     = var.kubernetes.ip_family == "ipv6" || alltrue([for cidr in var.endpoint.public_access_cidrs : !strcontains(cidr, ":")])
    error_message = "endpoint.public_access_cidrs holds IPv6 CIDRs (${join(", ", [for cidr in var.endpoint.public_access_cidrs : cidr if strcontains(cidr, ":")])}) on an ipv4 cluster. Allowed: IPv4 CIDRs, or set kubernetes.ip_family = ipv6."
  }

  validation {
    condition     = length(var.endpoint.public_access_cidrs) <= 40
    error_message = "endpoint.public_access_cidrs allows at most 40 CIDRs per cluster (EKS limit). Got ${length(var.endpoint.public_access_cidrs)}."
  }
}

variable "access" {
  description = "Cluster access through access entries (authentication mode API is fixed; no aws-auth ConfigMap). bootstrap_cluster_creator_admin (default false) gives the identity that creates the cluster admin access and cannot be changed later. entries maps a stable key to an access entry: principal_arn (IAM role or user ARN), type (STANDARD default, EC2, EC2_LINUX, EC2_WINDOWS, FARGATE_LINUX, HYBRID_LINUX, HYPERPOD_LINUX), optional user_name and kubernetes_groups (STANDARD only), policies (STANDARD only; key to policy_arn, scope_type cluster or namespace, namespaces) and tags. With bootstrap_cluster_creator_admin = false at least one STANDARD entry must hold AmazonEKSClusterAdminPolicy with cluster scope."
  type = object({
    bootstrap_cluster_creator_admin = optional(bool, false)
    entries = optional(map(object({
      principal_arn     = string
      type              = optional(string, "STANDARD")
      user_name         = optional(string)
      kubernetes_groups = optional(list(string), [])
      policies = optional(map(object({
        policy_arn = string
        scope_type = optional(string, "cluster")
        namespaces = optional(list(string), [])
      })), {})
      tags = optional(map(string), {})
    })), {})
  })
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.access.entries) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "access.entries keys must match ^[a-z][a-z0-9_]{0,63}$. Invalid: ${join(", ", [for key in keys(var.access.entries) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])}."
  }

  validation {
    condition = alltrue([
      for entry in values(var.access.entries) :
      can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9_+=,.@/-]+$", entry.principal_arn)) && !strcontains(entry.principal_arn, ":role/aws-service-role/")
    ])
    error_message = "access.entries principal_arn must be an IAM role or user ARN (arn:<partition>:iam::<account>:role/<path><name> or :user/...). STS session ARNs and service-linked roles (role/aws-service-role/...) are not accepted. Invalid: ${join(", ", [for key, entry in var.access.entries : "${key}=${entry.principal_arn}" if !(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9_+=,.@/-]+$", entry.principal_arn)) && !strcontains(entry.principal_arn, ":role/aws-service-role/"))])}."
  }

  validation {
    condition     = length(distinct([for entry in values(var.access.entries) : entry.principal_arn])) == length(var.access.entries)
    error_message = "access.entries must not repeat a principal_arn (an IAM principal can be in one access entry only). Repeated: ${join(", ", distinct([for entry in values(var.access.entries) : entry.principal_arn if length([for other in values(var.access.entries) : other if other.principal_arn == entry.principal_arn]) > 1]))}."
  }

  validation {
    condition     = alltrue([for entry in values(var.access.entries) : contains(["STANDARD", "EC2", "EC2_LINUX", "EC2_WINDOWS", "FARGATE_LINUX", "HYBRID_LINUX", "HYPERPOD_LINUX"], entry.type)])
    error_message = "access.entries type must be one of STANDARD, EC2, EC2_LINUX, EC2_WINDOWS, FARGATE_LINUX, HYBRID_LINUX, HYPERPOD_LINUX. Invalid: ${join(", ", [for key, entry in var.access.entries : "${key}=${entry.type}" if !contains(["STANDARD", "EC2", "EC2_LINUX", "EC2_WINDOWS", "FARGATE_LINUX", "HYBRID_LINUX", "HYPERPOD_LINUX"], entry.type)])}."
  }

  validation {
    condition = alltrue([
      for entry in values(var.access.entries) :
      entry.type == "STANDARD" || (entry.user_name == null && length(entry.kubernetes_groups) == 0 && length(entry.policies) == 0 && strcontains(entry.principal_arn, ":role/"))
    ])
    error_message = "access.entries of a type other than STANDARD take an IAM role ARN and no user_name, kubernetes_groups or policies (EKS sets the node identity). Invalid: ${join(", ", [for key, entry in var.access.entries : "${key} (type ${entry.type})" if !(entry.type == "STANDARD" || (entry.user_name == null && length(entry.kubernetes_groups) == 0 && length(entry.policies) == 0 && strcontains(entry.principal_arn, ":role/")))])}."
  }

  validation {
    condition = alltrue([
      for entry in values(var.access.entries) : entry.user_name == null ? true : (
        length(entry.user_name) > 0 &&
        !anytrue([for prefix in ["system:", "eks:", "aws:", "amazon:", "iam:"] : startswith(lower(entry.user_name), prefix)]) &&
        (!strcontains(entry.user_name, "{{SessionName") || can(regex(":.*\\{\\{SessionName(Raw)?\\}\\}", entry.user_name)))
      )
    ])
    error_message = "access.entries user_name must be non-empty, must not start with system:, eks:, aws:, amazon: or iam:, and needs a colon somewhere before {{SessionName}} or {{SessionNameRaw}}. Invalid: ${join(", ", [for key, entry in var.access.entries : "${key}=${entry.user_name}" if entry.user_name == null ? false : !(length(entry.user_name) > 0 && !anytrue([for prefix in ["system:", "eks:", "aws:", "amazon:", "iam:"] : startswith(lower(entry.user_name), prefix)]) && (!strcontains(entry.user_name, "{{SessionName") || can(regex(":.*\\{\\{SessionName(Raw)?\\}\\}", entry.user_name))))])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.access.entries) : alltrue([for group in entry.kubernetes_groups : length(trimspace(group)) > 0]) && length(distinct(entry.kubernetes_groups)) == length(entry.kubernetes_groups)])
    error_message = "access.entries kubernetes_groups must be distinct, non-empty names. Invalid entries: ${join(", ", [for key, entry in var.access.entries : key if !(alltrue([for group in entry.kubernetes_groups : length(trimspace(group)) > 0]) && length(distinct(entry.kubernetes_groups)) == length(entry.kubernetes_groups))])}."
  }

  validation {
    condition = alltrue(flatten([
      for entry in values(var.access.entries) : [
        for key, policy in entry.policies :
        can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && can(regex("^arn:aws[a-z-]*:eks::aws:cluster-access-policy/[A-Za-z0-9]+$", policy.policy_arn))
      ]
    ]))
    error_message = "access.entries policies keys must match ^[a-z][a-z0-9_]{0,63}$ and policy_arn must be an EKS access policy ARN (arn:<partition>:eks::aws:cluster-access-policy/<name>). Invalid: ${join(", ", flatten([for entry_key, entry in var.access.entries : [for key, policy in entry.policies : "${entry_key}.${key}=${policy.policy_arn}" if !(can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && can(regex("^arn:aws[a-z-]*:eks::aws:cluster-access-policy/[A-Za-z0-9]+$", policy.policy_arn)))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for entry in values(var.access.entries) : [for policy in values(entry.policies) : contains(["cluster", "namespace"], policy.scope_type)]]))
    error_message = "access.entries policies scope_type must be cluster or namespace. Invalid: ${join(", ", flatten([for entry_key, entry in var.access.entries : [for key, policy in entry.policies : "${entry_key}.${key}=${policy.scope_type}" if !contains(["cluster", "namespace"], policy.scope_type)]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for entry in values(var.access.entries) : [
        for policy in values(entry.policies) :
        policy.scope_type == "namespace" ? length(policy.namespaces) > 0 && alltrue([for namespace in policy.namespaces : can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", namespace))]) : length(policy.namespaces) == 0
      ]
    ]))
    error_message = "access.entries policies with scope_type namespace need at least one namespace (RFC 1123 labels: lowercase letters, digits and -, at most 63 characters); scope_type cluster takes no namespaces. Invalid: ${join(", ", flatten([for entry_key, entry in var.access.entries : [for key, policy in entry.policies : "${entry_key}.${key} (${policy.scope_type}, namespaces ${jsonencode(policy.namespaces)})" if !(policy.scope_type == "namespace" ? length(policy.namespaces) > 0 && alltrue([for namespace in policy.namespaces : can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", namespace))]) : length(policy.namespaces) == 0)]]))}."
  }

  validation {
    condition = var.access.bootstrap_cluster_creator_admin || anytrue(flatten([
      for entry in values(var.access.entries) : [
        for policy in values(entry.policies) :
        entry.type == "STANDARD" && policy.scope_type == "cluster" && endswith(policy.policy_arn, ":cluster-access-policy/AmazonEKSClusterAdminPolicy")
      ]
    ]))
    error_message = "With access.bootstrap_cluster_creator_admin = false at least one STANDARD access entry must hold arn:<partition>:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy with scope_type cluster, or nobody can administer the cluster. Got entries: ${jsonencode(keys(var.access.entries))}."
  }

  validation {
    condition = alltrue([
      for entry in values(var.access.entries) :
      length(merge(var.tags, entry.tags)) <= 46 &&
      alltrue([for key, value in entry.tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)) && !startswith(lower(key), "aws:")])
    ])
    error_message = "access.entries tags: keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -, no aws: prefix, and at most 46 together with var.tags. Invalid entries: ${join(", ", [for key, entry in var.access.entries : key if !(length(merge(var.tags, entry.tags)) <= 46 && alltrue([for tag_key, value in entry.tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", tag_key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)) && !startswith(lower(tag_key), "aws:")]))])}."
  }
}

variable "logging" {
  description = "Control-plane logging. types (default all five: api, audit, authenticator, controllerManager, scheduler) are sent to the log group /aws/eks/<cluster>/cluster, which the module creates encrypted with kms_key_arn. An empty set turns control-plane logging off and creates no log group. retention_in_days (default 90) is one of the CloudWatch Logs values; 0 never expires."
  type = object({
    types             = optional(set(string), ["api", "audit", "authenticator", "controllerManager", "scheduler"])
    retention_in_days = optional(number, 90)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for type in var.logging.types : contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], type)])
    error_message = "logging.types must be a subset of api, audit, authenticator, controllerManager, scheduler. Invalid: ${join(", ", [for type in var.logging.types : type if !contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], type)])}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${var.logging.retention_in_days}."
  }
}

variable "control_plane" {
  description = "Optional control-plane component settings; null keeps the EKS default. The scaling tier is fixed to standard and egress mode to AWS_MANAGED (not inputs). event_ttl is a single-unit duration from 10m to 60m (for example 30m or 1h). service_node_port_range has min_port and max_port from 10260 to 32767, min_port <= max_port. terminated_pod_gc_threshold is 0 to 12500. scheduler_scoring_strategy sets the NodeResourcesFit type (LeastAllocated or MostAllocated) and resource_weights (resource name to weight 1 to 100). Version-specific limits come from EKS at apply."
  type = object({
    event_ttl = optional(string)
    service_node_port_range = optional(object({
      min_port = optional(number, 30000)
      max_port = optional(number, 32767)
    }))
    terminated_pod_gc_threshold = optional(number)
    scheduler_scoring_strategy = optional(object({
      type             = optional(string, "LeastAllocated")
      resource_weights = optional(map(number), {})
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition = var.control_plane.event_ttl == null ? true : try(
      tonumber(regex("^([1-9][0-9]*)(s|m|h)$", var.control_plane.event_ttl)[0]) * lookup({ s = 1, m = 60, h = 3600 }, regex("^([1-9][0-9]*)(s|m|h)$", var.control_plane.event_ttl)[1]) >= 600 &&
      tonumber(regex("^([1-9][0-9]*)(s|m|h)$", var.control_plane.event_ttl)[0]) * lookup({ s = 1, m = 60, h = 3600 }, regex("^([1-9][0-9]*)(s|m|h)$", var.control_plane.event_ttl)[1]) <= 3600,
      false
    )
    error_message = "control_plane.event_ttl must be a single-unit duration (number followed by s, m or h) from 10m to 60m, for example 30m or 1h. Got \"${coalesce(var.control_plane.event_ttl, "null")}\"."
  }

  validation {
    condition = var.control_plane.service_node_port_range == null ? true : (
      floor(var.control_plane.service_node_port_range.min_port) == var.control_plane.service_node_port_range.min_port &&
      floor(var.control_plane.service_node_port_range.max_port) == var.control_plane.service_node_port_range.max_port &&
      var.control_plane.service_node_port_range.min_port >= 10260 && var.control_plane.service_node_port_range.max_port <= 32767 &&
      var.control_plane.service_node_port_range.min_port <= var.control_plane.service_node_port_range.max_port
    )
    error_message = "control_plane.service_node_port_range needs whole-number ports from 10260 to 32767 with min_port <= max_port. Got ${jsonencode(var.control_plane.service_node_port_range)}."
  }

  validation {
    condition     = var.control_plane.terminated_pod_gc_threshold == null ? true : floor(var.control_plane.terminated_pod_gc_threshold) == var.control_plane.terminated_pod_gc_threshold && var.control_plane.terminated_pod_gc_threshold >= 0 && var.control_plane.terminated_pod_gc_threshold <= 12500
    error_message = "control_plane.terminated_pod_gc_threshold must be a whole number from 0 to 12500. Got ${coalesce(var.control_plane.terminated_pod_gc_threshold, -1) == -1 ? "null" : var.control_plane.terminated_pod_gc_threshold}."
  }

  validation {
    condition = var.control_plane.scheduler_scoring_strategy == null ? true : (
      contains(["LeastAllocated", "MostAllocated"], var.control_plane.scheduler_scoring_strategy.type) &&
      alltrue([for resource, weight in var.control_plane.scheduler_scoring_strategy.resource_weights : length(trimspace(resource)) > 0 && floor(weight) == weight && weight >= 1 && weight <= 100])
    )
    error_message = "control_plane.scheduler_scoring_strategy type must be LeastAllocated or MostAllocated and each resource_weights entry a non-empty resource name with a whole-number weight from 1 to 100. Got ${jsonencode(var.control_plane.scheduler_scoring_strategy)}."
  }
}

variable "ha" {
  description = "High availability. zonal_shift (default true) lets Amazon Application Recovery Controller shift cluster traffic away from an impaired Availability Zone. Multi-AZ for the control plane is built in; the subnet checks require at least 2 AZs."
  type = object({
    zonal_shift = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "protection" {
  description = "Deletion safeguards. deletion_protection (default true) blocks DeleteCluster in AWS; set it to false and apply before destroying or replacing the cluster."
  type = object({
    deletion_protection = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "backup" {
  description = "AWS Backup of the cluster through storage/backup (on by default). AWS Backup takes a composite recovery point of the cluster state (Kubernetes objects and cluster configuration) and of the persistent volumes (EBS, EFS, S3) its CSI drivers provision. vault = \"create\" (default) creates a vault <application>-<environment>-<name> encrypted with kms_key_arn; \"existing\" uses vault_arn. One daily rule (schedule cron(0 5 ? * * *) UTC) keeps recovery points retention_days (35). The plan selects this cluster by ARN. copy_to_vault_arn copies each recovery point to another vault (off by default). No AWS Backup opt-in is needed for EKS. Clusters that keep no state can set create = false."
  type = object({
    create            = optional(bool, true)
    vault             = optional(string, "create")
    vault_arn         = optional(string)
    retention_days    = optional(number, 35)
    schedule          = optional(string, "cron(0 5 ? * * *)")
    copy_to_vault_arn = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["create", "existing"], var.backup.vault) && (var.backup.vault == "existing" ? var.backup.vault_arn != null : var.backup.vault_arn == null)
    error_message = "backup.vault is ${jsonencode(var.backup.vault)} with vault_arn ${jsonencode(var.backup.vault_arn)}. Allowed: vault = \"create\" with no vault_arn, or vault = \"existing\" with the vault_arn of an existing vault."
  }

  validation {
    condition     = var.backup.retention_days >= 1 && floor(var.backup.retention_days) == var.backup.retention_days
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number of days >= 1."
  }

  validation {
    condition     = can(regex("^cron\\(.+\\)$", var.backup.schedule))
    error_message = "backup.schedule is ${jsonencode(var.backup.schedule)}. Allowed: a cron(...) expression, for example cron(0 5 ? * * *)."
  }

  validation {
    condition     = alltrue([for arn in compact([var.backup.vault_arn, var.backup.copy_to_vault_arn]) : can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", arn))])
    error_message = "backup has vault_arn ${jsonencode(var.backup.vault_arn)} and copy_to_vault_arn ${jsonencode(var.backup.copy_to_vault_arn)}. Allowed: null or a Backup vault ARN (arn:<partition>:backup:<region>:<account>:backup-vault:<name>)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: apiserver_5xx, apiserver_throttled_429, scheduler_errors, unschedulable_pods, etcd_db_in_use. sns_topic_arn is the alarm and OK action."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(keys(local.alarm_definitions), key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(keys(local.alarm_definitions), key)])}. Allowed: ${join(", ", keys(local.alarm_definitions))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(keys(local.alarm_definitions), key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(keys(local.alarm_definitions), key)])}. Allowed: ${join(", ", keys(local.alarm_definitions))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value > 0])
    error_message = "alarms.thresholds values must be greater than 0. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>). Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
