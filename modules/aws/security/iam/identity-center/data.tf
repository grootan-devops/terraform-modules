data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_ssoadmin_instances" "current" {
  lifecycle {
    postcondition {
      condition     = length(self.arns) == 1
      error_message = "Found ${length(self.arns)} Identity Center instances in this account and Region. Switch Identity Center on in the console first, and use a provider in its Region, in the management or the delegated administrator account."
    }
  }
}

data "aws_identitystore_group" "existing" {
  for_each = local.existing_groups

  identity_store_id = local.identity_store_id

  alternate_identifier {
    unique_attribute {
      attribute_path  = "DisplayName"
      attribute_value = each.value
    }
  }
}

data "aws_identitystore_user" "existing" {
  for_each = local.existing_users

  identity_store_id = local.identity_store_id

  alternate_identifier {
    unique_attribute {
      attribute_path  = "UserName"
      attribute_value = each.value
    }
  }
}

data "aws_ssoadmin_permission_set" "existing" {
  for_each = local.existing_permission_sets

  instance_arn = local.instance_arn
  name         = each.value
}
