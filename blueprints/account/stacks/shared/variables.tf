variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Label for the group of environments in this account: dev for the lower ones, prod for the higher ones."
  type        = string
  nullable    = false
}

variable "domain_name" {
  description = "Domain or subdomain for the apps of this account, such as dev.example.com. Null makes no zone."
  type        = string
  default     = null
}

variable "images" {
  description = "Names of the container repositories, such as shop/web. Only in one account: the same image runs in every environment."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "image_reader_account_ids" {
  description = "Other accounts that run these images."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "pipelines" {
  description = "Pipelines that work in this account without a key, by label: issuer github or gitlab, subjects such as repo:my-company/shop-infra:environment:prod, and managed_policy_arns with what they may do."
  type = map(object({
    issuer              = optional(string, "github")
    subjects            = set(string)
    managed_policy_arns = list(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for pipeline in values(var.pipelines) : contains(["github", "gitlab"], pipeline.issuer)])
    error_message = "pipelines[*].issuer must be github or gitlab."
  }
}

variable "outside_programs" {
  description = "Only for programs outside AWS that cannot use a role. By label of a group of rights: programs that have them, from_ranges with the public addresses that they call from, and allow with exact actions and resources. Each program gets a user without a password and without a key."
  type = map(object({
    programs    = set(string)
    from_ranges = list(string)
    allow = map(object({
      actions   = list(string)
      resources = list(string)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for item in values(var.outside_programs) : length(item.programs) > 0 && length(item.allow) > 0])
    error_message = "outside_programs[*] needs at least one name in programs and one entry in allow."
  }

  validation {
    condition     = alltrue([for item in values(var.outside_programs) : length(item.from_ranges) > 0 && alltrue([for range in item.from_ranges : can(cidrhost(range, 0)) && !endswith(range, "/0")])])
    error_message = "outside_programs[*].from_ranges needs the addresses of the program, such as 203.0.113.0/24, and never the whole internet."
  }

  validation {
    condition     = length(distinct(flatten([for item in values(var.outside_programs) : tolist(item.programs)]))) == length(flatten([for item in values(var.outside_programs) : tolist(item.programs)]))
    error_message = "outside_programs: a program may be in only one group."
  }
}

variable "licenses" {
  description = "Licenses that you bought outside AWS, by label: counting_type vCPU, Instance, Core or Socket, count, rules of the contract, and image_arns with the images that have the software, by label. Every server from such an image counts."
  type = map(object({
    counting_type = string
    count         = number
    rules         = optional(map(string), {})
    image_arns    = optional(map(string), {})
  }))
  default  = {}
  nullable = false
}
