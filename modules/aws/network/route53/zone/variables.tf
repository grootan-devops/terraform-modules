variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. It is not the name of the domain."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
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
  description = "Name of the domain, such as example.com or corp.internal, in lowercase and without a dot at the end. With existing_zone, the name of that zone. A change makes a new zone and deletes the old one."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^([a-z0-9_-]{1,63}\\.)*[a-z0-9_-]{1,63}$", var.domain_name)) && length(var.domain_name) <= 255
    error_message = "domain_name must have labels of 1 to 63 lowercase letters, digits, _ or -, with dots between them and none at the end, at most 255 characters. Got \"${var.domain_name}\"."
  }
}

variable "type" {
  description = "public answers everybody on the internet. private answers only inside the VPCs of main_vpc, vpcs and authorized_vpcs. A change makes a new zone."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["public", "private"], var.type)
    error_message = "type must be public or private. Got \"${var.type}\"."
  }
}

variable "existing_zone" {
  description = "A zone that exists already, as { id }. The module then makes no zone, and only adds records, health checks and VPCs to it. For an app team in the zone of a central team, or for a VPC of another account."
  type        = object({ id = string })
  default     = null

  validation {
    condition     = var.existing_zone == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", var.existing_zone.id))
    error_message = "existing_zone.id must be the ID of a hosted zone, such as Z0123456789ABCDEFGHIJ. Got \"${try(coalesce(var.existing_zone.id, "null"), "null")}\"."
  }

  validation {
    condition     = var.existing_zone == null || (length(var.authorized_vpcs) == 0 && !var.delegation_set.create && var.delegation_set.id == null && !var.dnssec.create && !var.query_logs.create && !var.accelerated_recovery && !var.force_destroy && !var.exclusive_records && var.comment == null)
    error_message = "With existing_zone, leave out authorized_vpcs, delegation_set, dnssec, query_logs, accelerated_recovery, force_destroy, exclusive_records and comment. They belong to the call that makes the zone."
  }
}

variable "comment" {
  description = "Comment of the zone, at most 256 characters. Null writes Managed by Terraform."
  type        = string
  default     = null

  validation {
    condition     = var.comment == null ? true : length(var.comment) <= 256
    error_message = "comment must be at most 256 characters. Got ${try(length(var.comment), 0)}."
  }
}

variable "force_destroy" {
  description = "Delete the zone also when it has records that this module did not make. With false, AWS refuses."
  type        = bool
  default     = false
  nullable    = false
}

variable "main_vpc" {
  description = "First VPC of a private zone: id from network/vpc, and region if it is not the Region of the provider. Needed for type private. It cannot change later, because AWS never leaves a private zone without a VPC. The VPC must have DNS support and DNS host names on, as network/vpc has."
  type = object({
    id     = string
    region = optional(string, null)
  })
  default = null

  validation {
    condition     = (var.main_vpc != null) == (var.type == "private" && var.existing_zone == null)
    error_message = "main_vpc is needed for a new private zone, and must be left out with type public and with existing_zone."
  }

  validation {
    condition     = var.main_vpc == null ? true : can(regex("^vpc-[0-9a-f]{8,17}$", var.main_vpc.id)) && (var.main_vpc.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.main_vpc.region)))
    error_message = "main_vpc needs id, a VPC ID (vpc-...), and region, a Region or null."
  }
}

variable "vpcs" {
  description = "More VPCs of this account that use the private zone, by a label: id, and region if it is not the Region of the provider. With existing_zone, the VPCs of this account that join it."
  type = map(object({
    id     = string
    region = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.vpcs) == 0 || var.type == "private"
    error_message = "vpcs works only with type private."
  }

  validation {
    condition     = length([for key, value in var.vpcs : key if !can(regex("^vpc-[0-9a-f]{8,17}$", value.id)) || !try(value.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.region)), false)]) == 0
    error_message = "vpcs need id, a VPC ID (vpc-...), and region, a Region or null. Invalid keys: ${join(", ", [for key, value in var.vpcs : key if !can(regex("^vpc-[0-9a-f]{8,17}$", value.id)) || !try(value.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.region)), false)])}."
  }

  validation {
    condition     = length(distinct(concat([for vpc in values(var.vpcs) : vpc.id], var.main_vpc[*].id))) == length(var.vpcs) + length(var.main_vpc[*])
    error_message = "vpcs and main_vpc name the same VPC twice."
  }
}

variable "authorized_vpcs" {
  description = "VPCs of other accounts that may join this private zone, by a label: id and region. The other account then calls this module with existing_zone and vpcs. You can remove an entry after the VPC has joined, and it stays joined."
  type = map(object({
    id     = string
    region = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.authorized_vpcs) == 0 || var.type == "private"
    error_message = "authorized_vpcs works only with type private."
  }

  validation {
    condition     = length([for key, value in var.authorized_vpcs : key if !can(regex("^vpc-[0-9a-f]{8,17}$", value.id)) || !try(value.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.region)), false)]) == 0
    error_message = "authorized_vpcs need id, a VPC ID (vpc-...), and region, a Region or null. Invalid keys: ${join(", ", [for key, value in var.authorized_vpcs : key if !can(regex("^vpc-[0-9a-f]{8,17}$", value.id)) || !try(value.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.region)), false)])}."
  }
}

variable "delegation_set" {
  description = "The same name servers for several public zones. create makes a set and uses it here, id uses the delegation_set_id of another call. A change makes a new zone."
  type = object({
    create = optional(bool, false)
    id     = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.delegation_set.create && var.delegation_set.id != null)
    error_message = "delegation_set takes create or id, not both."
  }

  validation {
    condition     = var.type == "public" || (!var.delegation_set.create && var.delegation_set.id == null)
    error_message = "delegation_set works only with type public."
  }
}

variable "accelerated_recovery" {
  description = "Keep a copy of a public zone in Oregon, so that records can be changed again within about 60 minutes when us-east-1 is down. Turn it off and apply before you delete the zone."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.accelerated_recovery || var.type == "public"
    error_message = "accelerated_recovery works only with type public."
  }
}

variable "records" {
  description = "Records of the zone, by a label of your choice. description says why the record exists and is required: AWS has no such field, so it is kept in the Terraform state and shown in the plan. name is the part before the domain, or the full name; leave it out for the domain itself. type, ttl (300 seconds) and values, or alias for a load balancer, CloudFront and other AWS targets: name, zone_id (left out: this zone) and evaluate_target_health. routing makes one of several answers for the same name and type, and takes exactly one of weight, latency_region, failover, geolocation, geoproximity, ip_based and multivalue. health_check is a key of health_checks, health_check_id an ID from another module. set_identifier is the label unless you set it. allow_overwrite takes over a record that exists. protected = true lets nobody change or delete the record, also not Terraform, until it is false again: see Protected records in the README."
  type = map(object({
    description     = string
    name            = optional(string, "")
    type            = string
    ttl             = optional(number, null)
    values          = optional(list(string), [])
    set_identifier  = optional(string, null)
    health_check    = optional(string, null)
    health_check_id = optional(string, null)
    allow_overwrite = optional(bool, false)
    protected       = optional(bool, false)
    alias = optional(object({
      name                   = string
      zone_id                = optional(string, null)
      evaluate_target_health = optional(bool, false)
    }), null)
    routing = optional(object({
      weight         = optional(number, null)
      latency_region = optional(string, null)
      failover       = optional(string, null)
      multivalue     = optional(bool, null)
      geolocation = optional(object({
        continent   = optional(string, null)
        country     = optional(string, null)
        subdivision = optional(string, null)
      }), null)
      geoproximity = optional(object({
        aws_region       = optional(string, null)
        local_zone_group = optional(string, null)
        bias             = optional(number, null)
        coordinates = optional(object({
          latitude  = string
          longitude = string
        }), null)
      }), null)
      ip_based = optional(object({
        collection    = optional(string, null)
        collection_id = optional(string, null)
        location      = string
      }), null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.records : key if !try(length(trimspace(value.description)) >= 3 && length(value.description) <= 256, false)]) == 0
    error_message = "records[*].description is required: 3 to 256 characters that say why the record exists. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(length(trimspace(value.description)) >= 3 && length(value.description) <= 256, false)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !contains(["A", "AAAA", "CAA", "CNAME", "DS", "HTTPS", "MX", "NAPTR", "NS", "PTR", "SRV", "SSHFP", "SVCB", "TLSA", "TXT"], value.type)]) == 0
    error_message = "records[*].type must be A, AAAA, CAA, CNAME, DS, HTTPS, MX, NAPTR, NS, PTR, SRV, SSHFP, SVCB, TLSA or TXT. AWS makes the SOA record itself, and SPF belongs in a TXT record. Invalid keys: ${join(", ", [for key, value in var.records : key if !contains(["A", "AAAA", "CAA", "CNAME", "DS", "HTTPS", "MX", "NAPTR", "NS", "PTR", "SRV", "SSHFP", "SVCB", "TLSA", "TXT"], value.type)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !can(regex("^$|^(\\*|[A-Za-z0-9_-]{1,63})(\\.[A-Za-z0-9_-]{1,63})*\\.?$", value.name))]) == 0
    error_message = "records[*].name must have labels of letters, digits, _ and -, and may start with *. Invalid keys: ${join(", ", [for key, value in var.records : key if !can(regex("^$|^(\\*|[A-Za-z0-9_-]{1,63})(\\.[A-Za-z0-9_-]{1,63})*\\.?$", value.name))])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if(value.alias == null) == (length(value.values) == 0)]) == 0
    error_message = "records need exactly one of values and alias. Invalid keys: ${join(", ", [for key, value in var.records : key if(value.alias == null) == (length(value.values) == 0)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if value.alias != null && value.ttl != null]) == 0
    error_message = "records[*].ttl does not work with alias: AWS takes the TTL of the target. Invalid keys: ${join(", ", [for key, value in var.records : key if value.alias != null && value.ttl != null])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.ttl == null ? true : value.ttl >= 0 && value.ttl <= 2147483647 && floor(value.ttl) == value.ttl, false)]) == 0
    error_message = "records[*].ttl must be a whole number from 0 to 2147483647. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.ttl == null ? true : value.ttl >= 0 && value.ttl <= 2147483647 && floor(value.ttl) == value.ttl, false)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if length(value.values) > 400]) == 0
    error_message = "records[*].values can have at most 400 entries. Invalid keys: ${join(", ", [for key, value in var.records : key if length(value.values) > 400])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if value.type == "CNAME" && length(value.values) > 1]) == 0
    error_message = "A CNAME record has exactly one value. Invalid keys: ${join(", ", [for key, value in var.records : key if value.type == "CNAME" && length(value.values) > 1])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if contains(["CNAME", "NS"], value.type) && contains(["", var.domain_name], lower(trimsuffix(value.name, ".")))]) == 0
    error_message = "CNAME and NS records cannot be on the domain itself. Use an alias record, or delegation_set for the name servers. Invalid keys: ${join(", ", [for key, value in var.records : key if contains(["CNAME", "NS"], value.type) && contains(["", var.domain_name], lower(trimsuffix(value.name, ".")))])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if value.health_check != null && value.health_check_id != null]) == 0
    error_message = "records take health_check or health_check_id, not both. Invalid keys: ${join(", ", [for key, value in var.records : key if value.health_check != null && value.health_check_id != null])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.health_check == null ? true : contains(keys(var.health_checks), value.health_check), false)]) == 0
    error_message = "records[*].health_check must be a key of health_checks. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.health_check == null ? true : contains(keys(var.health_checks), value.health_check), false)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if var.type == "private" && value.routing == null && (value.health_check != null || value.health_check_id != null)]) == 0
    error_message = "In a private zone a health check works only on records with routing. Invalid keys: ${join(", ", [for key, value in var.records : key if var.type == "private" && value.routing == null && (value.health_check != null || value.health_check_id != null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if value.routing == null ? value.set_identifier != null : length([for given in [value.routing.weight != null, value.routing.latency_region != null, value.routing.failover != null, value.routing.multivalue == true, value.routing.geolocation != null, value.routing.geoproximity != null, value.routing.ip_based != null] : given if given]) != 1]) == 0
    error_message = "records[*].routing needs exactly one of weight, latency_region, failover, multivalue, geolocation, geoproximity and ip_based, and set_identifier works only with routing. Invalid keys: ${join(", ", [for key, value in var.records : key if value.routing == null ? value.set_identifier != null : length([for given in [value.routing.weight != null, value.routing.latency_region != null, value.routing.failover != null, value.routing.multivalue == true, value.routing.geolocation != null, value.routing.geoproximity != null, value.routing.ip_based != null] : given if given]) != 1])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.set_identifier == null ? true : length(value.set_identifier) >= 1 && length(value.set_identifier) <= 128, false) || length(key) > 128]) == 0
    error_message = "records[*].set_identifier, or the label, must be 1 to 128 characters. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.set_identifier == null ? true : length(value.set_identifier) >= 1 && length(value.set_identifier) <= 128, false) || length(key) > 128])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if value.routing != null && contains(["DS", "NS"], value.type) || try(value.routing.multivalue == true && value.type == "CNAME", false)]) == 0
    error_message = "DS and NS records take no routing, and multivalue does not work with CNAME. Invalid keys: ${join(", ", [for key, value in var.records : key if value.routing != null && contains(["DS", "NS"], value.type) || try(value.routing.multivalue == true && value.type == "CNAME", false)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if try(value.routing.multivalue == true && value.alias != null, false)]) == 0
    error_message = "multivalue does not work with alias. Invalid keys: ${join(", ", [for key, value in var.records : key if try(value.routing.multivalue == true && value.alias != null, false)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.weight == null ? true : value.routing.weight >= 0 && value.routing.weight <= 255 && floor(value.routing.weight) == value.routing.weight, value.routing == null)]) == 0
    error_message = "records[*].routing.weight must be a whole number from 0 to 255. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.weight == null ? true : value.routing.weight >= 0 && value.routing.weight <= 255 && floor(value.routing.weight) == value.routing.weight, value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.failover == null ? true : contains(["PRIMARY", "SECONDARY"], value.routing.failover), value.routing == null)]) == 0
    error_message = "records[*].routing.failover must be PRIMARY or SECONDARY. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.failover == null ? true : contains(["PRIMARY", "SECONDARY"], value.routing.failover), value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if try(value.routing.failover == "PRIMARY", false) && value.health_check == null && value.health_check_id == null && !try(value.alias.evaluate_target_health, false)]) == 0
    error_message = "A PRIMARY failover record needs a health check, or an alias with evaluate_target_health = true. Without it Route 53 never fails over. Invalid keys: ${join(", ", [for key, value in var.records : key if try(value.routing.failover == "PRIMARY", false) && value.health_check == null && value.health_check_id == null && !try(value.alias.evaluate_target_health, false)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.latency_region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.routing.latency_region)), value.routing == null)]) == 0
    error_message = "records[*].routing.latency_region must be an AWS Region. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.latency_region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.routing.latency_region)), value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.geolocation == null ? true : (value.routing.geolocation.continent != null) != (value.routing.geolocation.country != null) && (value.routing.geolocation.subdivision == null || value.routing.geolocation.country != null), value.routing == null)]) == 0
    error_message = "records[*].routing.geolocation needs exactly one of continent and country, and subdivision only with country. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.geolocation == null ? true : (value.routing.geolocation.continent != null) != (value.routing.geolocation.country != null) && (value.routing.geolocation.subdivision == null || value.routing.geolocation.country != null), value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.geolocation == null ? true : (value.routing.geolocation.continent == null || contains(["AF", "AN", "AS", "EU", "NA", "OC", "SA"], value.routing.geolocation.continent)) && (value.routing.geolocation.country == null || can(regex("^([A-Z]{2}|\\*)$", value.routing.geolocation.country))), value.routing == null)]) == 0
    error_message = "records[*].routing.geolocation.continent must be AF, AN, AS, EU, NA, OC or SA, and country two capital letters or *. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.geolocation == null ? true : (value.routing.geolocation.continent == null || contains(["AF", "AN", "AS", "EU", "NA", "OC", "SA"], value.routing.geolocation.continent)) && (value.routing.geolocation.country == null || can(regex("^([A-Z]{2}|\\*)$", value.routing.geolocation.country))), value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.geoproximity == null ? true : length([for given in [value.routing.geoproximity.aws_region, value.routing.geoproximity.local_zone_group, value.routing.geoproximity.coordinates] : true if given != null]) == 1, value.routing == null)]) == 0
    error_message = "records[*].routing.geoproximity needs exactly one of aws_region, local_zone_group and coordinates. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.geoproximity == null ? true : length([for given in [value.routing.geoproximity.aws_region, value.routing.geoproximity.local_zone_group, value.routing.geoproximity.coordinates] : true if given != null]) == 1, value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.geoproximity.bias == null ? true : value.routing.geoproximity.bias >= -99 && value.routing.geoproximity.bias <= 99 && floor(value.routing.geoproximity.bias) == value.routing.geoproximity.bias, try(value.routing.geoproximity, null) == null)]) == 0
    error_message = "records[*].routing.geoproximity.bias must be a whole number from -99 to 99. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.geoproximity.bias == null ? true : value.routing.geoproximity.bias >= -99 && value.routing.geoproximity.bias <= 99 && floor(value.routing.geoproximity.bias) == value.routing.geoproximity.bias, try(value.routing.geoproximity, null) == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.geoproximity.coordinates == null ? true : can(regex("^[-+]?[0-9]{1,2}(\\.[0-9]{0,2})?$", value.routing.geoproximity.coordinates.latitude)) && can(regex("^[-+]?[0-9]{1,3}(\\.[0-9]{0,2})?$", value.routing.geoproximity.coordinates.longitude)), try(value.routing.geoproximity, null) == null)]) == 0
    error_message = "records[*].routing.geoproximity.coordinates must be numbers with at most two decimals, such as latitude 52.52 and longitude 13.40. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.geoproximity.coordinates == null ? true : can(regex("^[-+]?[0-9]{1,2}(\\.[0-9]{0,2})?$", value.routing.geoproximity.coordinates.latitude)) && can(regex("^[-+]?[0-9]{1,3}(\\.[0-9]{0,2})?$", value.routing.geoproximity.coordinates.longitude)), try(value.routing.geoproximity, null) == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.ip_based == null ? true : (value.routing.ip_based.collection != null) != (value.routing.ip_based.collection_id != null), value.routing == null)]) == 0
    error_message = "records[*].routing.ip_based needs exactly one of collection and collection_id. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.ip_based == null ? true : (value.routing.ip_based.collection != null) != (value.routing.ip_based.collection_id != null), value.routing == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if !try(value.routing.ip_based.collection == null ? true : contains(keys(var.cidr_collections), value.routing.ip_based.collection) && (value.routing.ip_based.location == "*" || contains(keys(var.cidr_collections[value.routing.ip_based.collection].locations), value.routing.ip_based.location)), try(value.routing.ip_based, null) == null)]) == 0
    error_message = "records[*].routing.ip_based.collection must be a key of cidr_collections, and location one of its locations or *. Invalid keys: ${join(", ", [for key, value in var.records : key if !try(value.routing.ip_based.collection == null ? true : contains(keys(var.cidr_collections), value.routing.ip_based.collection) && (value.routing.ip_based.location == "*" || contains(keys(var.cidr_collections[value.routing.ip_based.collection].locations), value.routing.ip_based.location)), try(value.routing.ip_based, null) == null)])}."
  }

  validation {
    condition     = length([for key, value in var.records : key if var.type == "private" && try(value.routing.ip_based != null, false)]) == 0
    error_message = "ip_based routing does not work in a private zone. Invalid keys: ${join(", ", [for key, value in var.records : key if var.type == "private" && try(value.routing.ip_based != null, false)])}."
  }
}

variable "exclusive_records" {
  description = "Delete every record of the zone that is not in records, at each apply. This also deletes records of other stacks, such as those of security/acm. The first NS and SOA records stay."
  type        = bool
  default     = false
  nullable    = false
}

variable "health_checks" {
  description = "Health checks that decide if a record gets traffic, by a label. Each has exactly one of: endpoint, a public address that Route 53 calls from outside (protocol HTTPS, HTTP or TCP, domain_name or ip_address, port, path, search_string, interval_seconds 30 or 10, failure_threshold 3, regions, measure_latency), or with private = { source } or { source_id } an address inside your network; alarm, a CloudWatch alarm (name, region, when_no_data, triggers); calculated, which combines others (health_checks as labels, health_check_ids, healthy_threshold); routing_control, a switch of network/arc (arn). inverted turns the result around, disabled counts as healthy."
  type = map(object({
    inverted = optional(bool, false)
    disabled = optional(bool, false)
    endpoint = optional(object({
      protocol          = optional(string, "HTTPS")
      domain_name       = optional(string, null)
      ip_address        = optional(string, null)
      port              = optional(number, null)
      path              = optional(string, "/")
      search_string     = optional(string, null)
      interval_seconds  = optional(number, 30)
      failure_threshold = optional(number, 3)
      measure_latency   = optional(bool, false)
      regions           = optional(set(string), null)
      private = optional(object({
        source    = optional(string, null)
        source_id = optional(string, null)
      }), null)
    }), null)
    alarm = optional(object({
      name         = string
      region       = string
      when_no_data = optional(string, "LastKnownStatus")
      triggers     = optional(map(string), {})
    }), null)
    calculated = optional(object({
      health_checks     = optional(set(string), [])
      health_check_ids  = optional(set(string), [])
      healthy_threshold = number
    }), null)
    routing_control = optional(object({ arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.health_checks : key if !can(regex("^[a-z][a-z0-9_-]{0,62}$", key))]) == 0
    error_message = "health_checks keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 63. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !can(regex("^[a-z][a-z0-9_-]{0,62}$", key))])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if length([for given in [value.endpoint != null, value.alarm != null, value.calculated != null, value.routing_control != null] : given if given]) != 1]) == 0
    error_message = "health_checks need exactly one of endpoint, alarm, calculated and routing_control. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if length([for given in [value.endpoint != null, value.alarm != null, value.calculated != null, value.routing_control != null] : given if given]) != 1])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(contains(["HTTPS", "HTTP", "TCP"], value.endpoint.protocol), value.endpoint == null)]) == 0
    error_message = "health_checks[*].endpoint.protocol must be HTTPS, HTTP or TCP. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(contains(["HTTPS", "HTTP", "TCP"], value.endpoint.protocol), value.endpoint == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(value.endpoint.domain_name != null || value.endpoint.ip_address != null, false) && value.endpoint != null]) == 0
    error_message = "health_checks[*].endpoint needs domain_name, ip_address or both. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(value.endpoint.domain_name != null || value.endpoint.ip_address != null, false) && value.endpoint != null])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if try(value.endpoint.private == null, false) && can(regex("^(10\\.|127\\.|169\\.254\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", value.endpoint.ip_address))]) == 0
    error_message = "health_checks[*].endpoint.ip_address must be public: Route 53 calls it from outside. For a private server set private. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if try(value.endpoint.private == null, false) && can(regex("^(10\\.|127\\.|169\\.254\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", value.endpoint.ip_address))])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(value.endpoint.protocol != "TCP" || (value.endpoint.port != null && value.endpoint.search_string == null), value.endpoint == null)]) == 0
    error_message = "health_checks[*].endpoint with TCP needs port, and takes no search_string. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(value.endpoint.protocol != "TCP" || (value.endpoint.port != null && value.endpoint.search_string == null), value.endpoint == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(value.endpoint.port == null ? true : value.endpoint.port >= 1 && value.endpoint.port <= 65535, value.endpoint == null)]) == 0
    error_message = "health_checks[*].endpoint.port must be from 1 to 65535. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(value.endpoint.port == null ? true : value.endpoint.port >= 1 && value.endpoint.port <= 65535, value.endpoint == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(startswith(value.endpoint.path, "/") && length(value.endpoint.path) <= 255 && length(coalesce(value.endpoint.search_string, "-")) <= 255, value.endpoint == null)]) == 0
    error_message = "health_checks[*].endpoint.path must start with /, and path and search_string have at most 255 characters. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(startswith(value.endpoint.path, "/") && length(value.endpoint.path) <= 255 && length(coalesce(value.endpoint.search_string, "-")) <= 255, value.endpoint == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(contains([10, 30], value.endpoint.interval_seconds) && value.endpoint.failure_threshold >= 1 && value.endpoint.failure_threshold <= 10, value.endpoint == null)]) == 0
    error_message = "health_checks[*].endpoint.interval_seconds must be 30 or 10 (paid), and failure_threshold from 1 to 10. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(contains([10, 30], value.endpoint.interval_seconds) && value.endpoint.failure_threshold >= 1 && value.endpoint.failure_threshold <= 10, value.endpoint == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(value.endpoint.regions == null ? true : length(value.endpoint.regions) >= 3 && length(setsubtract(value.endpoint.regions, ["us-east-1", "us-west-1", "us-west-2", "eu-west-1", "ap-southeast-1", "ap-southeast-2", "ap-northeast-1", "sa-east-1"])) == 0, value.endpoint == null)]) == 0
    error_message = "health_checks[*].endpoint.regions needs at least three of us-east-1, us-west-1, us-west-2, eu-west-1, ap-southeast-1, ap-southeast-2, ap-northeast-1 and sa-east-1. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(value.endpoint.regions == null ? true : length(value.endpoint.regions) >= 3 && length(setsubtract(value.endpoint.regions, ["us-east-1", "us-west-1", "us-west-2", "eu-west-1", "ap-southeast-1", "ap-southeast-2", "ap-northeast-1", "sa-east-1"])) == 0, value.endpoint == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(value.alarm == null ? true : contains(["Healthy", "Unhealthy", "LastKnownStatus"], value.alarm.when_no_data) && can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.alarm.region)) && length(value.alarm.name) >= 1, false)]) == 0
    error_message = "health_checks[*].alarm needs name and region, and when_no_data must be Healthy, Unhealthy or LastKnownStatus. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(value.alarm == null ? true : contains(["Healthy", "Unhealthy", "LastKnownStatus"], value.alarm.when_no_data) && can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", value.alarm.region)) && length(value.alarm.name) >= 1, false)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(alltrue([for child in value.calculated.health_checks : var.health_checks[child].calculated == null]), value.calculated == null)]) == 0
    error_message = "health_checks[*].calculated.health_checks must be keys of health_checks that are not calculated themselves. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(alltrue([for child in value.calculated.health_checks : var.health_checks[child].calculated == null]), value.calculated == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(length(value.calculated.health_checks) + length(value.calculated.health_check_ids) >= 1 && length(value.calculated.health_checks) + length(value.calculated.health_check_ids) <= 255, value.calculated == null)]) == 0
    error_message = "health_checks[*].calculated needs 1 to 255 health checks. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(length(value.calculated.health_checks) + length(value.calculated.health_check_ids) >= 1 && length(value.calculated.health_checks) + length(value.calculated.health_check_ids) <= 255, value.calculated == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if try(value.endpoint.private != null, false) && !try((value.endpoint.private.source == null) != (value.endpoint.private.source_id == null) && (value.endpoint.private.source == null ? true : contains(keys(var.health_check_sources), value.endpoint.private.source)), false)]) == 0
    error_message = "health_checks[*].endpoint.private needs exactly one of source, a key of health_check_sources, and source_id. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if try(value.endpoint.private != null, false) && !try((value.endpoint.private.source == null) != (value.endpoint.private.source_id == null) && (value.endpoint.private.source == null ? true : contains(keys(var.health_check_sources), value.endpoint.private.source)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if try(value.endpoint.private.source_id, null) == null ? false : !can(regex("^[^/: ]{1,64}$", value.endpoint.private.source_id))]) == 0
    error_message = "health_checks[*].endpoint.private.source_id must be the ID of a health check source, not its ARN. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if try(value.endpoint.private.source_id, null) == null ? false : !can(regex("^[^/: ]{1,64}$", value.endpoint.private.source_id))])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if try(value.endpoint.private != null, false) && (value.disabled || try(value.endpoint.regions, null) != null)]) == 0
    error_message = "A private health check takes no regions, because it runs in the Region of its source, and Cloud Control cannot disable one: take it off the record instead. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if try(value.endpoint.private != null, false) && (value.disabled || try(value.endpoint.regions, null) != null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if try(value.endpoint.private != null, false) && can(regex("^(0\\.|127\\.|169\\.254\\.|22[4-9]\\.|23[0-9]\\.|::|fe[89ab][0-9a-f]:|ff[0-9a-f]{2}:|fd00:0?ec2:)", lower(value.endpoint.ip_address)))]) == 0
    error_message = "A private health check cannot call loopback, link-local or multicast addresses, or those that AWS keeps for itself. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if try(value.endpoint.private != null, false) && can(regex("^(0\\.|127\\.|169\\.254\\.|22[4-9]\\.|23[0-9]\\.|::|fe[89ab][0-9a-f]:|ff[0-9a-f]{2}:|fd00:0?ec2:)", lower(value.endpoint.ip_address)))])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if value.calculated == null ? false : length([for child in value.calculated.health_checks : child if try(var.health_checks[child].endpoint.private != null, false)]) > 0]) == 0
    error_message = "AWS cannot use a private health check in a calculated one. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if value.calculated == null ? false : length([for child in value.calculated.health_checks : child if try(var.health_checks[child].endpoint.private != null, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if !try(value.calculated.healthy_threshold >= 0 && value.calculated.healthy_threshold <= 256, value.calculated == null)]) == 0
    error_message = "health_checks[*].calculated.healthy_threshold must be from 0 to 256. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if !try(value.calculated.healthy_threshold >= 0 && value.calculated.healthy_threshold <= 256, value.calculated == null)])}."
  }

  validation {
    condition     = length([for key, value in var.health_checks : key if value.routing_control == null ? false : !can(regex("^arn:aws[a-z-]*:route53-recovery-control::[0-9]{12}:controlpanel/[0-9a-f]+/routingcontrol/[0-9a-f]+$", value.routing_control.arn))]) == 0
    error_message = "health_checks[*].routing_control.arn must be the ARN of a routing control, from routing_control_arns of network/arc. Invalid keys: ${join(", ", [for key, value in var.health_checks : key if value.routing_control == null ? false : !can(regex("^arn:aws[a-z-]*:route53-recovery-control::[0-9]{12}:controlpanel/[0-9a-f]+/routingcontrol/[0-9a-f]+$", value.routing_control.arn))])}."
  }
}

variable "health_check_sources" {
  description = "Places in your VPC from which Route 53 calls private addresses, by a label. subnet_ids: one subnet in each of three Availability Zones of one VPC, two in us-west-1. security_group_ids: 1 to 10, which must let the calls out. Each source has a fixed price by the hour and serves 200 health checks, so share one with health_check_source_ids. A change makes a new source. Off by default."
  type = map(object({
    subnet_ids         = list(string)
    security_group_ids = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key in keys(var.health_check_sources) : key if !can(regex("^[a-z][a-z0-9_-]{0,62}$", key))]) == 0
    error_message = "health_check_sources keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 63. Invalid keys: ${join(", ", [for key in keys(var.health_check_sources) : key if !can(regex("^[a-z][a-z0-9_-]{0,62}$", key))])}."
  }

  validation {
    condition     = length([for key, value in var.health_check_sources : key if !try(length(value.subnet_ids) >= 2 && length(value.subnet_ids) <= 3 && alltrue([for id in value.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]), false)]) == 0
    error_message = "health_check_sources[*].subnet_ids needs three subnet IDs, or two in us-west-1. Invalid keys: ${join(", ", [for key, value in var.health_check_sources : key if !try(length(value.subnet_ids) >= 2 && length(value.subnet_ids) <= 3 && alltrue([for id in value.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]), false)])}."
  }

  validation {
    condition     = length([for key, value in var.health_check_sources : key if !try(length(value.security_group_ids) >= 1 && length(value.security_group_ids) <= 10 && alltrue([for id in value.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]), false)]) == 0
    error_message = "health_check_sources[*].security_group_ids needs 1 to 10 security group IDs. Invalid keys: ${join(", ", [for key, value in var.health_check_sources : key if !try(length(value.security_group_ids) >= 1 && length(value.security_group_ids) <= 10 && alltrue([for id in value.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]), false)])}."
  }

  validation {
    condition     = length(var.health_check_sources) == 0 || length(var.tags) <= 6
    error_message = "With health_check_sources, tags allows at most 6 entries: AWS takes 10 for a source, and the module adds 4. Got ${length(var.tags)}."
  }
}

variable "cidr_collections" {
  description = "Address ranges of your visitors for ip_based routing, by a label. locations gives each group of ranges a name of at most 16 characters, such as office. IPv4 ranges from /0 to /24 and IPv6 from /0 to /48."
  type        = map(object({ locations = map(set(string)) }))
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.cidr_collections : key if !can(regex("^[a-z][a-z0-9_-]{0,62}$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 64]) == 0
    error_message = "cidr_collections keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, and <application>-<environment>-<name>-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.cidr_collections : key if !can(regex("^[a-z][a-z0-9_-]{0,62}$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.cidr_collections : key if length([for location in keys(value.locations) : location if !can(regex("^[0-9A-Za-z_-]{1,16}$", location))]) > 0]) == 0
    error_message = "cidr_collections[*].locations names must be 1 to 16 letters, digits, _ and -. Invalid keys: ${join(", ", [for key, value in var.cidr_collections : key if length([for location in keys(value.locations) : location if !can(regex("^[0-9A-Za-z_-]{1,16}$", location))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.cidr_collections : key if length(flatten([for ranges in values(value.locations) : [for range in ranges : range if !try(can(cidrhost(range, 0)) && tonumber(split("/", range)[1]) <= (strcontains(range, ":") ? 48 : 24), false)]])) > 0 || anytrue([for ranges in values(value.locations) : length(ranges) == 0])]) == 0
    error_message = "cidr_collections[*].locations need at least one range each: IPv4 from /0 to /24, IPv6 from /0 to /48. Invalid keys: ${join(", ", [for key, value in var.cidr_collections : key if length(flatten([for ranges in values(value.locations) : [for range in ranges : range if !try(can(cidrhost(range, 0)) && tonumber(split("/", range)[1]) <= (strcontains(range, ":") ? 48 : 24), false)]])) > 0 || anytrue([for ranges in values(value.locations) : length(ranges) == 0])])}."
  }
}

variable "dnssec" {
  description = "DNSSEC for a public zone, off by default: set create = true. key_signing_keys has one key, or two while you change it. The label is the name of the key in Route 53, kms_key_arn an ECC_NIST_P256 key for SIGN_VERIFY in us-east-1, and status ACTIVE or INACTIVE. signing_status NOT_SIGNING stops signing. Read the README before you turn it off."
  type = object({
    create         = optional(bool, false)
    signing_status = optional(string, "SIGNING")
    key_signing_keys = optional(map(object({
      kms_key_arn = string
      status      = optional(string, "ACTIVE")
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.dnssec.create || var.type == "public"
    error_message = "dnssec works only with type public."
  }

  validation {
    condition     = var.dnssec.create ? length(var.dnssec.key_signing_keys) >= 1 && length(var.dnssec.key_signing_keys) <= 2 : length(var.dnssec.key_signing_keys) == 0
    error_message = "dnssec needs one or two key_signing_keys with create = true, and none without it. Got ${length(var.dnssec.key_signing_keys)}."
  }

  validation {
    condition     = contains(["SIGNING", "NOT_SIGNING"], var.dnssec.signing_status)
    error_message = "dnssec.signing_status must be SIGNING or NOT_SIGNING. Got \"${var.dnssec.signing_status}\"."
  }

  validation {
    condition     = length([for key, value in var.dnssec.key_signing_keys : key if !can(regex("^[A-Za-z0-9_]{3,128}$", key)) || !contains(["ACTIVE", "INACTIVE"], value.status) || !can(regex("^arn:aws[a-z-]*:kms:us-east-1:[0-9]{12}:key/[0-9a-z-]+$", value.kms_key_arn))]) == 0
    error_message = "dnssec.key_signing_keys need a name of 3 to 128 letters, digits and _, a status ACTIVE or INACTIVE, and kms_key_arn of a key in us-east-1. Invalid keys: ${join(", ", [for key, value in var.dnssec.key_signing_keys : key if !can(regex("^[A-Za-z0-9_]{3,128}$", key)) || !contains(["ACTIVE", "INACTIVE"], value.status) || !can(regex("^arn:aws[a-z-]*:kms:us-east-1:[0-9]{12}:key/[0-9a-z-]+$", value.kms_key_arn))])}."
  }

  validation {
    condition     = !(var.dnssec.create && var.dnssec.signing_status == "SIGNING") || anytrue([for signing_key in values(var.dnssec.key_signing_keys) : signing_key.status == "ACTIVE"])
    error_message = "dnssec with signing_status SIGNING needs a key with status ACTIVE."
  }
}

variable "query_logs" {
  description = "Log of the DNS queries of a public zone in CloudWatch Logs in us-east-1, off by default: set create = true. retention_in_days is 3. For a private zone use query_logs of network/route53/resolver."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.query_logs.create || var.type == "public"
    error_message = "query_logs works only with type public. For a private zone use query_logs of network/route53/resolver."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.query_logs.retention_in_days)
    error_message = "query_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.query_logs.retention_in_days}."
  }
}

variable "encryption" {
  description = "Encryption of the log group of query_logs: customer_key uses kms_key_arn, aws_key uses the key of AWS. Nothing else in this module takes a key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the log group of query_logs. Needed only when the module makes the log group and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^(arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/)(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(var.query_logs.create) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. They are in us-east-1, and so must be the SNS topic. Those of private health checks are in the Region of the provider and need private_sns_topic_arn, a topic there. Keys: <health check>_unhealthy, dnssec_internal_failure and dnssec_key_needs_action, and dns_queries, which exists only with an entry in thresholds. disabled skips single keys."
  type = object({
    create                = optional(bool, false)
    sns_topic_arn         = optional(string, null)
    private_sns_topic_arn = optional(string, null)
    disabled              = optional(set(string), [])
    thresholds            = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = var.alarms.private_sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.private_sns_topic_arn))
    error_message = "alarms.private_sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.private_sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = !var.alarms.create || length(local.private_checks) == 0 || (var.alarms.sns_topic_arn == null) == (var.alarms.private_sns_topic_arn == null)
    error_message = "Set alarms.sns_topic_arn and alarms.private_sns_topic_arn together: the alarms of private health checks are in the Region of the provider, and cannot use a topic of us-east-1. When the provider is in us-east-1, use the same topic for both."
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
