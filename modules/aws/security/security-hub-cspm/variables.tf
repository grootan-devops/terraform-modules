variable "application" {
  description = "Application label. Rendered into the governance name application-environment-name (output name)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.application))
    error_message = "application \"${var.application}\" must be lowercase letters, digits and single hyphens, for example \"security\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or behaviour depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment \"${var.environment}\" is not allowed. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of this module instance. Rendered into application-environment-name (output name). Security Hub CSPM resources here take no name or tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name \"${var.name}\" must be lowercase letters, digits and single hyphens, for example \"cspm\"."
  }
}

variable "account" {
  description = "Security Hub CSPM account settings. enable_default_standards defaults to false (the module subscribes only to the standards you list); auto_enable_controls defaults to true; control_finding_generator is SECURITY_CONTROL or STANDARD_CONTROL, null keeps the AWS setting."
  type = object({
    enable_default_standards  = optional(bool, false)
    auto_enable_controls      = optional(bool, true)
    control_finding_generator = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.account.control_finding_generator == null ? true : contains(["SECURITY_CONTROL", "STANDARD_CONTROL"], var.account.control_finding_generator)
    error_message = "account.control_finding_generator \"${coalesce(var.account.control_finding_generator, "null")}\" is not allowed. Allowed values: SECURITY_CONTROL, STANDARD_CONTROL, or null."
  }
}

variable "standards" {
  description = "Standards ARNs to subscribe to, for example arn:aws:securityhub:<region>::standards/aws-foundational-security-best-practices/v/1.0.0 or arn:aws:securityhub:::ruleset/cis-aws-foundations-benchmark/v/1.2.0."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for standards_arn in var.standards : can(regex("^arn:aws[a-z-]*:securityhub:([a-z0-9-]+)?::(standards|ruleset)/[a-z0-9-]+/v/[0-9.]+$", standards_arn))])
    error_message = "standards [${join(", ", [for standards_arn in var.standards : standards_arn if !can(regex("^arn:aws[a-z-]*:securityhub:([a-z0-9-]+)?::(standards|ruleset)/[a-z0-9-]+/v/[0-9.]+$", standards_arn))])}] are not standards ARNs. Expected arn:<partition>:securityhub:<region>::standards/<name>/v/<version> or arn:<partition>:securityhub:::ruleset/<name>/v/<version>."
  }
}

variable "control_overrides" {
  description = "Control states to set, keyed by standards control ARN (arn:<partition>:securityhub:<region>:<account>:control/<standard>/v/<version>/<control>). control_status is ENABLED or DISABLED; DISABLED needs disabled_reason. The control's standard must be subscribed (in standards or otherwise)."
  type = map(object({
    control_status  = string
    disabled_reason = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for control_arn in keys(var.control_overrides) : can(regex("^arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:control/[a-z0-9-]+(/v/[0-9.]+)?/[A-Za-z0-9._-]+$", control_arn))])
    error_message = "control_overrides keys [${join(", ", [for control_arn in keys(var.control_overrides) : control_arn if !can(regex("^arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:control/[a-z0-9-]+(/v/[0-9.]+)?/[A-Za-z0-9._-]+$", control_arn))])}] are not standards control ARNs. Expected arn:<partition>:securityhub:<region>:<12-digit account>:control/<standard>/v/<version>/<control>; a control ID such as IAM.1 alone is not accepted."
  }

  validation {
    condition     = alltrue([for override in values(var.control_overrides) : contains(["ENABLED", "DISABLED"], override.control_status)])
    error_message = "control_overrides control_status values [${join(", ", distinct([for override in values(var.control_overrides) : override.control_status]))}] include an invalid value. Allowed values: ENABLED, DISABLED."
  }

  validation {
    condition     = alltrue([for override in values(var.control_overrides) : override.control_status == "DISABLED" ? trimspace(override.disabled_reason == null ? "" : override.disabled_reason) != "" : true])
    error_message = "control_overrides [${join(", ", [for control_arn, override in var.control_overrides : control_arn if override.control_status == "DISABLED" && trimspace(override.disabled_reason == null ? "" : override.disabled_reason) == ""])}] set control_status = \"DISABLED\" without a disabled_reason. A DISABLED control needs a non-empty disabled_reason."
  }
}

variable "members" {
  description = "Classic invitation members keyed by 12-digit account ID, for accounts outside an AWS Organization. invite defaults to true for the listed members. Emails are stored in state; the module outputs none."
  type = map(object({
    email  = string
    invite = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for account_id in keys(var.members) : can(regex("^[0-9]{12}$", account_id))])
    error_message = "members keys [${join(", ", [for account_id in keys(var.members) : account_id if !can(regex("^[0-9]{12}$", account_id))])}] are not 12-digit AWS account IDs."
  }

  validation {
    condition     = alltrue([for member in values(var.members) : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", member.email))])
    error_message = "members email values for accounts [${join(", ", [for account_id, member in var.members : account_id if !can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", member.email))])}] are not email addresses (expected <local>@<domain>.<tld>)."
  }
}

variable "organization" {
  description = "Organization settings. delegated_admin_account_id: set from the management account only. configuration, finding_aggregator, configuration_policies (keyed by policy name: 1 to 128 letters, digits, spaces and _ . ! * / -) and policy_associations (target ID => policy key, policy UUID, policy ARN or SELF_MANAGED_SECURITY_HUB): set from the delegated administrator account only. Each part is off when null or empty."
  type = object({
    delegated_admin_account_id = optional(string, null)
    configuration = optional(object({
      configuration_type    = optional(string, "LOCAL")
      auto_enable           = optional(bool, false)
      auto_enable_standards = optional(string, "NONE")
    }), null)
    finding_aggregator = optional(object({
      linking_mode      = string
      specified_regions = optional(set(string), [])
    }), null)
    configuration_policies = optional(map(object({
      description                  = optional(string, null)
      service_enabled              = bool
      enabled_standard_arns        = optional(set(string), [])
      enabled_control_identifiers  = optional(set(string))
      disabled_control_identifiers = optional(set(string))
    })), {})
    policy_associations = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.organization.delegated_admin_account_id == null ? true : can(regex("^[0-9]{12}$", var.organization.delegated_admin_account_id))
    error_message = "organization.delegated_admin_account_id \"${coalesce(var.organization.delegated_admin_account_id, "null")}\" is not a 12-digit AWS account ID."
  }

  validation {
    condition = var.organization.configuration == null ? true : (
      contains(["LOCAL", "CENTRAL"], var.organization.configuration.configuration_type) &&
      contains(["NONE", "DEFAULT"], var.organization.configuration.auto_enable_standards)
    )
    error_message = "organization.configuration has configuration_type \"${try(var.organization.configuration.configuration_type, "null")}\" and auto_enable_standards \"${try(var.organization.configuration.auto_enable_standards, "null")}\". Allowed: configuration_type LOCAL or CENTRAL; auto_enable_standards NONE or DEFAULT."
  }

  validation {
    condition = var.organization.configuration == null ? true : (
      var.organization.configuration.configuration_type != "CENTRAL" ? true : (
        var.organization.configuration.auto_enable == false && var.organization.configuration.auto_enable_standards == "NONE"
      )
    )
    error_message = "organization.configuration uses CENTRAL with auto_enable = ${try(var.organization.configuration.auto_enable, "null")} and auto_enable_standards = \"${try(var.organization.configuration.auto_enable_standards, "null")}\". CENTRAL requires auto_enable = false and auto_enable_standards = \"NONE\"."
  }

  validation {
    condition = var.organization.configuration == null ? true : (
      var.organization.configuration.configuration_type != "CENTRAL" ? true : var.organization.finding_aggregator != null
    )
    error_message = "organization.configuration uses CENTRAL but organization.finding_aggregator is null. CENTRAL configuration requires a finding aggregator in the home Region."
  }

  validation {
    condition     = var.organization.configuration == null ? true : (var.organization.configuration.configuration_type != "LOCAL" ? true : length(var.organization.configuration_policies) == 0 && length(var.organization.policy_associations) == 0)
    error_message = "organization.configuration uses LOCAL, but configuration_policies or policy_associations are set. Configuration policies need configuration_type = \"CENTRAL\"."
  }

  validation {
    condition = var.organization.finding_aggregator == null ? true : contains(
      ["ALL_REGIONS", "ALL_REGIONS_EXCEPT_SPECIFIED", "SPECIFIED_REGIONS", "NO_REGIONS"],
      var.organization.finding_aggregator.linking_mode,
    )
    error_message = "organization.finding_aggregator.linking_mode \"${try(var.organization.finding_aggregator.linking_mode, "null")}\" is not allowed. Allowed values: ALL_REGIONS, ALL_REGIONS_EXCEPT_SPECIFIED, SPECIFIED_REGIONS, NO_REGIONS."
  }

  validation {
    condition = var.organization.finding_aggregator == null ? true : (
      contains(["ALL_REGIONS_EXCEPT_SPECIFIED", "SPECIFIED_REGIONS"], var.organization.finding_aggregator.linking_mode)
      ? length(var.organization.finding_aggregator.specified_regions) > 0
      : length(var.organization.finding_aggregator.specified_regions) == 0
    )
    error_message = "organization.finding_aggregator linking_mode \"${try(var.organization.finding_aggregator.linking_mode, "null")}\" with ${try(length(var.organization.finding_aggregator.specified_regions), 0)} specified_regions. ALL_REGIONS_EXCEPT_SPECIFIED and SPECIFIED_REGIONS need at least one Region; ALL_REGIONS and NO_REGIONS take none."
  }

  validation {
    condition     = var.organization.finding_aggregator == null ? true : alltrue([for region in var.organization.finding_aggregator.specified_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "organization.finding_aggregator.specified_regions [${join(", ", try(tolist(var.organization.finding_aggregator.specified_regions), []))}] include a value that is not a Region code such as eu-west-1."
  }

  validation {
    condition     = alltrue([for policy_key in keys(var.organization.configuration_policies) : can(regex("^[A-Za-z0-9 _.!*/-]{1,128}$", policy_key)) && trimspace(policy_key) != ""])
    error_message = "organization.configuration_policies keys [${join(", ", [for policy_key in keys(var.organization.configuration_policies) : "\"${policy_key}\"" if !(can(regex("^[A-Za-z0-9 _.!*/-]{1,128}$", policy_key)) && trimspace(policy_key) != "")])}] are not valid policy names. Allowed: 1 to 128 characters from A-Z a-z 0-9 space _ . ! * / -, at least one of them not a space."
  }

  validation {
    condition     = alltrue([for policy in values(var.organization.configuration_policies) : policy.service_enabled ? length(policy.enabled_standard_arns) > 0 : true])
    error_message = "organization.configuration_policies [${join(", ", [for policy_key, policy in var.organization.configuration_policies : policy_key if policy.service_enabled && length(policy.enabled_standard_arns) == 0])}] have service_enabled = true and no enabled_standard_arns. An enabled policy must list at least one standard."
  }

  validation {
    condition     = alltrue(flatten([for policy in values(var.organization.configuration_policies) : [for standards_arn in policy.enabled_standard_arns : can(regex("^arn:aws[a-z-]*:securityhub:([a-z0-9-]+)?::(standards|ruleset)/[a-z0-9-]+/v/[0-9.]+$", standards_arn))]]))
    error_message = "organization.configuration_policies enabled_standard_arns [${join(", ", flatten([for policy in values(var.organization.configuration_policies) : [for standards_arn in policy.enabled_standard_arns : standards_arn if !can(regex("^arn:aws[a-z-]*:securityhub:([a-z0-9-]+)?::(standards|ruleset)/[a-z0-9-]+/v/[0-9.]+$", standards_arn))]]))}] are not standards ARNs."
  }

  validation {
    condition     = alltrue([for policy in values(var.organization.configuration_policies) : policy.service_enabled ? (policy.enabled_control_identifiers != null) != (policy.disabled_control_identifiers != null) : true])
    error_message = "organization.configuration_policies [${join(", ", [for policy_key, policy in var.organization.configuration_policies : policy_key if policy.service_enabled && ((policy.enabled_control_identifiers != null) == (policy.disabled_control_identifiers != null))])}] must set exactly one of enabled_control_identifiers or disabled_control_identifiers. Use disabled_control_identifiers = [] to enable every control."
  }

  validation {
    condition     = alltrue([for policy in values(var.organization.configuration_policies) : policy.service_enabled ? true : length(policy.enabled_standard_arns) == 0 && policy.enabled_control_identifiers == null && policy.disabled_control_identifiers == null])
    error_message = "organization.configuration_policies [${join(", ", [for policy_key, policy in var.organization.configuration_policies : policy_key if !policy.service_enabled && (length(policy.enabled_standard_arns) > 0 || policy.enabled_control_identifiers != null || policy.disabled_control_identifiers != null)])}] have service_enabled = false but list standards or controls. A disabled policy takes neither."
  }

  validation {
    condition     = alltrue([for target_id in keys(var.organization.policy_associations) : can(regex("^([0-9]{12}|r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})$", target_id))])
    error_message = "organization.policy_associations keys [${join(", ", [for target_id in keys(var.organization.policy_associations) : target_id if !can(regex("^([0-9]{12}|r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})$", target_id))])}] are not target IDs. Allowed: a 12-digit account ID, a root ID (r-...), or an OU ID (ou-...-...)."
  }

  validation {
    condition = alltrue([
      for policy_id in values(var.organization.policy_associations) :
      contains(keys(var.organization.configuration_policies), policy_id) || policy_id == "SELF_MANAGED_SECURITY_HUB" || can(regex("^(arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:configuration-policy/)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", policy_id))
    ])
    error_message = "organization.policy_associations values [${join(", ", [for policy_id in values(var.organization.policy_associations) : policy_id if !(contains(keys(var.organization.configuration_policies), policy_id) || policy_id == "SELF_MANAGED_SECURITY_HUB" || can(regex("^(arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:configuration-policy/)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", policy_id)))])}] are not policy references. Allowed: a configuration_policies key [${join(", ", keys(var.organization.configuration_policies))}], a policy UUID, a configuration policy ARN (arn:<partition>:securityhub:<region>:<account>:configuration-policy/<UUID>), or SELF_MANAGED_SECURITY_HUB."
  }
}
