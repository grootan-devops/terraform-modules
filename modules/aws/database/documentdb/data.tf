data "aws_caller_identity" "current" {}

data "aws_kms_key" "this" {
  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn ${var.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
  }
}

# Keyed by list position so subnet IDs that are unknown until apply still plan.
data "aws_subnet" "this" {
  for_each = { for index, id in var.network.subnet_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "network.subnet_ids[${each.key}] ${each.value} is in VPC ${self.vpc_id}. Allowed: subnets of network.vpc_id ${var.network.vpc_id}."
    }
  }
}

data "aws_docdb_engine_version" "this" {
  engine  = "docdb"
  version = var.engine_version

  lifecycle {
    postcondition {
      condition     = length(setsubtract(var.logging.exports, self.exportable_log_types)) == 0
      error_message = "logging.exports ${jsonencode(var.logging.exports)} has types that DocumentDB ${var.engine_version} cannot export. Exportable: ${jsonencode(self.exportable_log_types)}."
    }
  }
}

data "aws_docdb_orderable_db_instance" "this" {
  engine         = "docdb"
  engine_version = data.aws_docdb_engine_version.this.version
  instance_class = var.instance_class
  vpc            = true

  # The lookup itself fails when no offering matches. This check adds the subnets: the class must be
  # offered in enough of their Availability Zones to place the instances (two, or fewer when there are
  # fewer instances or subnet AZs; the subnet group checks the AZ count itself).
  lifecycle {
    postcondition {
      condition = length(setintersection(toset(self.availability_zones), [for subnet in values(data.aws_subnet.this) : subnet.availability_zone])) >= min(
        2, var.ha.instance_count, length(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone]))
      )
      error_message = "instance_class ${var.instance_class} with DocumentDB ${var.engine_version} is offered in ${jsonencode(self.availability_zones)}, which covers too few of the subnet Availability Zones ${jsonencode(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone]))} for ${var.ha.instance_count} instances. Allowed: a class offered in at least two of them (one with a single instance); see aws docdb describe-orderable-db-instance-options --engine docdb --engine-version ${var.engine_version}."
    }
  }
}
