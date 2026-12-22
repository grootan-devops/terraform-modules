variable "application" {
  description = "Application name. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.application))
    error_message = "application must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or check depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name of this VPN connection within the application and environment. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.name))
    error_message = "name must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Caller tags. Merged before the governance tags, so the governance tags win on a key collision."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "customer_gateway" {
  description = "On-premises device. ip_address is its public IPv4 address. bgp_asn is required by the AWS API; it is used only in BGP mode (routing.static_routes empty)."
  type = object({
    ip_address  = string
    bgp_asn     = number
    device_name = optional(string)
  })
  nullable = false

  validation {
    condition     = can(cidrhost("${var.customer_gateway.ip_address}/32", 0))
    error_message = "customer_gateway.ip_address must be an IPv4 address. Got \"${var.customer_gateway.ip_address}\"."
  }

  validation {
    condition     = var.customer_gateway.bgp_asn >= 1 && var.customer_gateway.bgp_asn <= 4294967295
    error_message = "customer_gateway.bgp_asn must be 1 to 4294967295. Got ${var.customer_gateway.bgp_asn}."
  }
}

variable "target" {
  description = "What the VPN connection attaches to. Set exactly one: transit_gateway_id (a transit gateway, with the VPN attachment on it) or vpc_id (a new virtual private gateway attached to the VPC)."
  type = object({
    transit_gateway_id = optional(string)
    vpc_id             = optional(string)
  })
  nullable = false

  validation {
    condition     = (var.target.transit_gateway_id == null) != (var.target.vpc_id == null)
    error_message = "Set exactly one of target.transit_gateway_id or target.vpc_id."
  }

  validation {
    condition     = var.target.transit_gateway_id == null || can(regex("^tgw-[0-9a-f]{8,17}$", var.target.transit_gateway_id))
    error_message = "target.transit_gateway_id must be a transit gateway ID (tgw-...)."
  }

  validation {
    condition     = var.target.vpc_id == null || can(regex("^vpc-[0-9a-f]{8,17}$", var.target.vpc_id))
    error_message = "target.vpc_id must be a VPC ID (vpc-...)."
  }
}

variable "routing" {
  description = <<-EOT
    Routing for the VPN. static_routes (IPv4 CIDRs) selects static routing; when empty, the connection uses BGP. For a transit gateway target, static routes are written to transit_gateway_route_table_id. propagate_* lists route tables that receive the VPN routes; empty means no propagation. Route table IDs must be known at plan time.
  EOT
  type = object({
    static_routes                                = optional(list(string), [])
    transit_gateway_route_table_id               = optional(string)
    propagate_to_transit_gateway_route_table_ids = optional(list(string), [])
    propagate_to_vpc_route_table_ids             = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for cidr in var.routing.static_routes : can(cidrnetmask(cidr)) && cidrsubnet(cidr, 0, 0) == cidr])
    error_message = "routing.static_routes must be IPv4 CIDRs in canonical form (for example 10.0.0.0/16)."
  }

  validation {
    condition     = var.routing.transit_gateway_route_table_id == null || can(regex("^tgw-rtb-[0-9a-f]{8,17}$", var.routing.transit_gateway_route_table_id))
    error_message = "routing.transit_gateway_route_table_id must be a transit gateway route table ID (tgw-rtb-...)."
  }
}

variable "tunnels" {
  description = <<-EOT
    IKE and IPsec options for each tunnel. Defaults are the AWS-recommended set: IKEv2, AES256, SHA2-256, DH group 20 for both phases. inside_cidr is an optional /30 in 169.254.0.0/16 (AWS picks one when null). Pre-shared keys are a separate sensitive input, tunnel_preshared_keys.
  EOT
  type = object({
    tunnel1 = optional(object({
      inside_cidr                  = optional(string)
      ike_versions                 = optional(list(string), ["ikev2"])
      phase1_encryption_algorithms = optional(list(string), ["AES256"])
      phase1_integrity_algorithms  = optional(list(string), ["SHA2-256"])
      phase1_dh_group_numbers      = optional(list(number), [20])
      phase2_encryption_algorithms = optional(list(string), ["AES256"])
      phase2_integrity_algorithms  = optional(list(string), ["SHA2-256"])
      phase2_dh_group_numbers      = optional(list(number), [20])
    }), {})
    tunnel2 = optional(object({
      inside_cidr                  = optional(string)
      ike_versions                 = optional(list(string), ["ikev2"])
      phase1_encryption_algorithms = optional(list(string), ["AES256"])
      phase1_integrity_algorithms  = optional(list(string), ["SHA2-256"])
      phase1_dh_group_numbers      = optional(list(number), [20])
      phase2_encryption_algorithms = optional(list(string), ["AES256"])
      phase2_integrity_algorithms  = optional(list(string), ["SHA2-256"])
      phase2_dh_group_numbers      = optional(list(number), [20])
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for t in [var.tunnels.tunnel1, var.tunnels.tunnel2] :
      t.inside_cidr == null || (can(cidrnetmask(t.inside_cidr)) && startswith(t.inside_cidr, "169.254.") && endswith(t.inside_cidr, "/30"))
    ])
    error_message = "tunnels.tunnelN.inside_cidr must be a /30 in 169.254.0.0/16 or null."
  }

  validation {
    condition = alltrue([
      for t in [var.tunnels.tunnel1, var.tunnels.tunnel2] :
      alltrue([for v in t.ike_versions : contains(["ikev1", "ikev2"], v)])
    ])
    error_message = "tunnels.tunnelN.ike_versions must be ikev1 or ikev2 values."
  }
}

variable "tunnel_preshared_keys" {
  description = <<-EOT
    Customer-provided IKE pre-shared key per tunnel, created manually outside Terraform and passed in (for example from the stack's secret store). A null tunnel gets a key generated by AWS. Each key is 8 to 64 characters of letters, digits, periods and underscores, and must not start with 0. The key is stored in Terraform state either way (see README, standard 06 waiver).
  EOT
  type = object({
    tunnel1 = optional(string)
    tunnel2 = optional(string)
  })
  default   = {}
  nullable  = false
  sensitive = true

  # Messages do not echo the keys.
  validation {
    condition     = alltrue([for key in [var.tunnel_preshared_keys.tunnel1, var.tunnel_preshared_keys.tunnel2] : length(key) >= 8 && length(key) <= 64 if key != null])
    error_message = "tunnel_preshared_keys.tunnel1 and tunnel2 must each be 8 to 64 characters long, or null for an AWS-generated key."
  }

  validation {
    condition     = alltrue([for key in [var.tunnel_preshared_keys.tunnel1, var.tunnel_preshared_keys.tunnel2] : can(regex("^[0-9A-Za-z_.]+$", key)) if key != null])
    error_message = "tunnel_preshared_keys.tunnel1 and tunnel2 may contain only letters, digits, periods (.) and underscores (_)."
  }

  validation {
    condition     = alltrue([for key in [var.tunnel_preshared_keys.tunnel1, var.tunnel_preshared_keys.tunnel2] : !startswith(key, "0") if key != null])
    error_message = "tunnel_preshared_keys.tunnel1 and tunnel2 must not start with 0."
  }
}
