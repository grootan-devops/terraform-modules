variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "sandbox, dev, test, qa, uat, staging, preprod or prod. Only a label: the other inputs decide what you get."
  type        = string
  nullable    = false
}

variable "uses" {
  description = "What the projects need: postgres, postgres-proxy, documents, graph, memory, items, wide-tables and search. The other stacks get the same list."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.uses) > 0 && length(setsubtract(var.uses, ["postgres", "postgres-proxy", "documents", "graph", "memory", "items", "wide-tables", "search"])) == 0
    error_message = "uses takes postgres, postgres-proxy, documents, graph, memory, items, wide-tables and search, at least one. Got ${join(", ", var.uses)}."
  }

  validation {
    condition     = !contains(var.uses, "postgres-proxy") || contains(var.uses, "postgres")
    error_message = "uses: postgres-proxy needs postgres."
  }
}

variable "private_endpoints" {
  description = "AWS services that the apps reach without the internet, by their short names, such as logs. S3 is always there, DynamoDB comes with items and Keyspaces with wide-tables."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(setintersection(var.private_endpoints, ["elasticache", "cassandra", "s3", "dynamodb"])) == 0
    error_message = "private_endpoints: s3, dynamodb and cassandra are made by this stack, and AWS says that an endpoint for elasticache breaks DAX. Got ${join(", ", var.private_endpoints)}."
  }
}

variable "endpoint_zones" {
  description = "Zones with a paid private endpoint. 1 is the cheapest: when that zone fails, the endpoints are gone."
  type        = number
  nullable    = false
}

variable "cidr_block" {
  description = "Address range of the network, a /16. Each environment needs its own."
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrhost(var.cidr_block, 0)) && endswith(var.cidr_block, "/16")
    error_message = "cidr_block must be a /16, such as 10.10.0.0/16. Got \"${var.cidr_block}\"."
  }
}

variable "zones" {
  description = "Zones to run in, two or three."
  type        = list(string)
  nullable    = false

  validation {
    condition     = contains([2, 3], length(distinct(var.zones)))
    error_message = "zones needs two or three different zones, such as eu-west-1a. Got ${join(", ", var.zones)}."
  }
}

variable "alarm_email" {
  description = "Address that gets the alarms. The person must click the link in the first mail. Null sends none."
  type        = string
  default     = null
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "protect" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key nobody can read the logs any more."
  type        = bool
  nullable    = false
}
