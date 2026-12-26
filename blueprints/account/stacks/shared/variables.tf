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
