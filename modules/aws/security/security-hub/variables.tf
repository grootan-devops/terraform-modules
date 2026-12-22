variable "application" {
  description = "Application label. Renders the base name application-environment-name and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application must be lowercase letters, digits and hyphens, and start and end with a letter or digit. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging, prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Short name of this Security Hub stack. Renders the base name application-environment-name, used in the Name tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name must be lowercase letters, digits and hyphens, and start and end with a letter or digit. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The rendered name ${var.application}-${var.environment}-${var.name} is ${length("${var.application}-${var.environment}-${var.name}")} characters; the maximum is 64."
  }
}

variable "tags" {
  description = "Caller tags merged into every taggable resource. The mandatory tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags plus the four mandatory tags must be 46 keys or fewer. Got ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))}."
  }
}

variable "account" {
  description = "Security Hub V2 enablement for the account and Region. create = true enables it; destroying it disables Security Hub V2."
  type = object({
    create = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "aggregator" {
  description = "Security Hub V2 aggregator in this (the aggregation) Region. Required before any connector. linked_regions is required for SPECIFIED_REGIONS and ALL_REGIONS_EXCEPT_SPECIFIED and must be empty for ALL_REGIONS."
  type = object({
    create              = optional(bool, false)
    region_linking_mode = optional(string, "ALL_REGIONS")
    linked_regions      = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ALL_REGIONS", "ALL_REGIONS_EXCEPT_SPECIFIED", "SPECIFIED_REGIONS"], var.aggregator.region_linking_mode)
    error_message = "aggregator.region_linking_mode must be one of ALL_REGIONS, ALL_REGIONS_EXCEPT_SPECIFIED, SPECIFIED_REGIONS. Got \"${var.aggregator.region_linking_mode}\"."
  }

  validation {
    condition = alltrue([
      for region in var.aggregator.linked_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))
      ]) && (
      var.aggregator.region_linking_mode == "ALL_REGIONS" ? length(var.aggregator.linked_regions) == 0 : length(var.aggregator.linked_regions) > 0
    )
    error_message = "aggregator.linked_regions must be Region codes (for example eu-west-1), non-empty when region_linking_mode is SPECIFIED_REGIONS or ALL_REGIONS_EXCEPT_SPECIFIED, and empty when it is ALL_REGIONS. Got region_linking_mode = \"${var.aggregator.region_linking_mode}\", linked_regions = [${join(", ", var.aggregator.linked_regions)}]."
  }
}

variable "features" {
  description = "Security Hub V2 opt-in features keyed by feature name. The only feature name is NETWORK_SCANNING. Needs Security Hub V2 enabled in the account (account.create here, or already on)."
  type = map(object({
    feature_status = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for feature in keys(var.features) : contains(["NETWORK_SCANNING"], feature)])
    error_message = "features keys must be NETWORK_SCANNING. Got [${join(", ", keys(var.features))}]."
  }

  validation {
    condition     = alltrue([for feature in values(var.features) : contains(["ENABLED", "DISABLED"], feature.feature_status)])
    error_message = "features.*.feature_status must be ENABLED or DISABLED. Got [${join(", ", [for key, feature in var.features : "${key}=${feature.feature_status}"])}]."
  }
}

variable "automation_rules" {
  description = "Security Hub V2 automation rules keyed by rule name. criteria.ocsf_finding_criteria_json is the JSON-encoded OCSF finding criteria. action.type FINDING_FIELDS_UPDATE needs finding_fields_update; EXTERNAL_INTEGRATION needs external_integration_configuration. description defaults to a rendered text."
  type = map(object({
    description = optional(string, null)
    rule_order  = number
    rule_status = optional(string, "ENABLED")
    criteria = object({
      ocsf_finding_criteria_json = string
    })
    action = object({
      type = string
      finding_fields_update = optional(object({
        comment     = optional(string, null)
        severity_id = optional(number, null)
        status_id   = optional(number, null)
      }), null)
      external_integration_configuration = optional(object({
        connector_arn = string
      }), null)
    })
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.automation_rules) : can(regex("^[A-Za-z0-9 _.-]{1,128}$", key))])
    error_message = "automation_rules keys (the rule name) must be 1 to 128 letters, digits, spaces, underscores, periods or hyphens. Got [${join(", ", keys(var.automation_rules))}]."
  }

  validation {
    condition     = alltrue([for rule in values(var.automation_rules) : rule.description == null ? true : length(trimspace(rule.description)) > 0])
    error_message = "automation_rules.*.description must be non-empty when set. Empty in [${join(", ", [for key, rule in var.automation_rules : key if rule.description != null && try(length(trimspace(rule.description)) == 0, false)])}]."
  }

  validation {
    condition     = alltrue([for rule in values(var.automation_rules) : rule.rule_order >= 1 && rule.rule_order <= 1000])
    error_message = "automation_rules.*.rule_order must be from 1.0 to 1000.0 (fractional values allowed, AWS RuleOrder range). Got [${join(", ", [for key, rule in var.automation_rules : "${key}=${rule.rule_order}"])}]."
  }

  validation {
    condition     = alltrue([for rule in values(var.automation_rules) : contains(["ENABLED", "DISABLED"], rule.rule_status)])
    error_message = "automation_rules.*.rule_status must be ENABLED or DISABLED. Got [${join(", ", [for key, rule in var.automation_rules : "${key}=${coalesce(rule.rule_status, "null")}"])}]."
  }

  validation {
    condition     = alltrue([for rule in values(var.automation_rules) : rule.criteria != null && rule.action != null])
    error_message = "automation_rules.*.criteria and automation_rules.*.action must be set. Missing in [${join(", ", [for key, rule in var.automation_rules : key if rule.criteria == null || rule.action == null])}]."
  }

  validation {
    condition     = alltrue([for rule in values(var.automation_rules) : rule.criteria == null ? true : try(can(jsondecode(rule.criteria.ocsf_finding_criteria_json)) && length(trimspace(rule.criteria.ocsf_finding_criteria_json)) > 0, false)])
    error_message = "automation_rules.*.criteria.ocsf_finding_criteria_json must be a JSON document (use jsonencode). Invalid in [${join(", ", [for key, rule in var.automation_rules : key if rule.criteria == null ? false : !try(can(jsondecode(rule.criteria.ocsf_finding_criteria_json)) && length(trimspace(rule.criteria.ocsf_finding_criteria_json)) > 0, false)])}]."
  }

  validation {
    condition = alltrue([
      for rule in values(var.automation_rules) : try(
        rule.action.type == "FINDING_FIELDS_UPDATE" ? rule.action.finding_fields_update != null && rule.action.external_integration_configuration == null : (
          rule.action.type == "EXTERNAL_INTEGRATION" ? rule.action.external_integration_configuration != null && rule.action.finding_fields_update == null : false
        ),
        true
      )
    ])
    error_message = "automation_rules.*.action.type must be FINDING_FIELDS_UPDATE (with finding_fields_update only) or EXTERNAL_INTEGRATION (with external_integration_configuration only). Got [${join(", ", [for key, rule in var.automation_rules : "${key}=${try(rule.action.type, "null")}"])}]."
  }

  validation {
    condition = alltrue([
      for rule in values(var.automation_rules) : try(
        rule.action.external_integration_configuration == null ? true : can(regex("^arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:.+$", rule.action.external_integration_configuration.connector_arn)),
        true
      )
    ])
    error_message = "automation_rules.*.action.external_integration_configuration.connector_arn must be a Security Hub connector ARN (arn:<partition>:securityhub:<region>:<account>:...). Got [${join(", ", [for key, rule in var.automation_rules : "${key}=${try(rule.action.external_integration_configuration.connector_arn, "null")}"])}]."
  }
}

variable "connectors" {
  description = "Security Hub V2 third-party connectors keyed by connector name. Set exactly one of connector_provider.jira_cloud, service_now or azure. Needs aggregator.create = true. Encrypted with kms_key_arn. name, connector_provider and kms_key_arn force a new connector, which repeats the OAuth authorization."
  type = map(object({
    description = optional(string, null)
    connector_provider = object({
      jira_cloud = optional(object({
        project_key = string
      }), null)
      service_now = optional(object({
        instance_name = string
        secret_arn    = string
      }), null)
      azure = optional(object({
        aws_config_connector_arn = string
        azure_regions            = set(string)
        scope_configuration = object({
          scope_type   = string
          scope_values = optional(set(string), [])
        })
      }), null)
    })
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.connectors) : can(regex("^[A-Za-z0-9_-]{3,128}$", key))])
    error_message = "connectors keys (the connector name) must be 3 to 128 letters, digits, underscores or hyphens. Got [${join(", ", keys(var.connectors))}]."
  }

  validation {
    condition = alltrue([
      for connector in values(var.connectors) : length([
        for provider in [connector.connector_provider.jira_cloud, connector.connector_provider.service_now, connector.connector_provider.azure] : provider if provider != null
      ]) == 1
    ])
    error_message = "connectors.*.connector_provider must set exactly one of jira_cloud, service_now, azure. Wrong in [${join(", ", [for key, connector in var.connectors : key if length([for provider in [connector.connector_provider.jira_cloud, connector.connector_provider.service_now, connector.connector_provider.azure] : provider if provider != null]) != 1])}]."
  }

  validation {
    condition = alltrue([
      for connector in values(var.connectors) : connector.connector_provider.jira_cloud == null ? true : length(trimspace(connector.connector_provider.jira_cloud.project_key)) > 0
    ])
    error_message = "connectors.*.connector_provider.jira_cloud.project_key must be non-empty. Empty in [${join(", ", [for key, connector in var.connectors : key if try(length(trimspace(connector.connector_provider.jira_cloud.project_key)) == 0, false)])}]."
  }

  validation {
    condition = alltrue([
      for connector in values(var.connectors) : connector.connector_provider.service_now == null ? true : (
        length(trimspace(connector.connector_provider.service_now.instance_name)) > 0 &&
        can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", connector.connector_provider.service_now.secret_arn))
      )
    ])
    error_message = "connectors.*.connector_provider.service_now needs a non-empty instance_name and secret_arn as a Secrets Manager secret ARN (arn:<partition>:secretsmanager:<region>:<account>:secret:<name>). Pass the ARN only, never the secret value. Wrong in [${join(", ", [for key, connector in var.connectors : "${key} (instance_name=\"${connector.connector_provider.service_now.instance_name}\", secret_arn=\"${connector.connector_provider.service_now.secret_arn}\")" if connector.connector_provider.service_now != null])}]."
  }

  validation {
    condition = alltrue([
      for connector in values(var.connectors) : connector.connector_provider.azure == null ? true : (
        can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{12}:.+$", connector.connector_provider.azure.aws_config_connector_arn)) &&
        length(connector.connector_provider.azure.azure_regions) > 0
      )
    ])
    error_message = "connectors.*.connector_provider.azure needs aws_config_connector_arn as an ARN (arn:<partition>:<service>:<region>:<account>:...) and at least one azure_regions entry. Wrong in [${join(", ", [for key, connector in var.connectors : "${key} (aws_config_connector_arn=\"${connector.connector_provider.azure.aws_config_connector_arn}\", azure_regions=${length(connector.connector_provider.azure.azure_regions)})" if connector.connector_provider.azure != null])}]."
  }

  validation {
    condition = alltrue([
      for connector in values(var.connectors) : connector.connector_provider.azure == null ? true : (
        connector.connector_provider.azure.scope_configuration.scope_type == "TENANT" ? length(connector.connector_provider.azure.scope_configuration.scope_values) == 0 : (
          connector.connector_provider.azure.scope_configuration.scope_type == "SUBSCRIPTION" ? length(connector.connector_provider.azure.scope_configuration.scope_values) > 0 : false
        )
      )
    ])
    error_message = "connectors.*.connector_provider.azure.scope_configuration.scope_type must be TENANT (scope_values empty) or SUBSCRIPTION (scope_values non-empty). Wrong in [${join(", ", [for key, connector in var.connectors : "${key} (scope_type=${connector.connector_provider.azure.scope_configuration.scope_type}, scope_values=${length(connector.connector_provider.azure.scope_configuration.scope_values)})" if connector.connector_provider.azure != null])}]."
  }

  validation {
    condition     = length(var.connectors) == 0 || var.aggregator.create
    error_message = "connectors need the Security Hub V2 aggregator in this Region: set aggregator.create = true. Got ${length(var.connectors)} connectors with aggregator.create = ${var.aggregator.create}."
  }

  validation {
    condition = alltrue([
      for connector in values(var.connectors) : length(setunion(keys(var.tags), keys(connector.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    ])
    error_message = "tags plus connectors.*.tags plus the four mandatory tags must be 46 keys or fewer per connector. Too many in [${join(", ", [for key, connector in var.connectors : key if length(setunion(keys(var.tags), keys(connector.tags), ["Application", "Environment", "Name", "ManagedBy"])) > 46])}]."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts every resource this module creates that takes a key (the connectors; the other Security Hub V2 resources have no key argument). Required. Create the key with security/kms at the root of your stack and pass its arn. The connector receives the key ARN read back from KMS."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}
