variable "sandbox_zone" {
  type = string
}

variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "efs-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.98.0.0/16"
    ipv6       = { enabled = true }
    flow_logs  = { cloudwatch = { enabled = false } }

    subnets = {
      files = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.98.0.0/24" }, ipv6_subnet_numbers = { (var.sandbox_zone) = 1 } }
    }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../network/security-group"
  }

  variables {
    vpc_id = run.setup_vpc.id
  }
}

run "files" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnets            = run.setup_vpc.subnet_ids_by_zone["files"]
    security_group_ids = [run.setup_security_group.id]
    automatic_backup   = false
    access_points      = { app = {} }
    alarms             = { create = true }
  }

  assert {
    condition     = startswith(output.id, "fs-") && length(output.access_point_arns) == 1 && length(output.alarm_arns) == 2
    error_message = "AWS must accept the file system, its policy, an entrance, an access point and the alarms."
  }
}

run "only_one_role" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnets            = run.setup_vpc.subnet_ids_by_zone["files"]
    security_group_ids = [run.setup_security_group.id]
    automatic_backup   = false
    access_points      = { app = {} }
    clients            = { app = { role_arns = [var.sandbox_principal_arn], access_point = "app" } }
  }

  assert {
    condition     = output.id == run.files.id
    error_message = "A new policy must keep the files."
  }
}

run "own_addresses_in_the_same_subnet" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnets            = run.setup_vpc.subnet_ids_by_zone["files"]
    security_group_ids = [run.setup_security_group.id]
    automatic_backup   = false
    access_points      = { app = {} }
    ip_type            = "dualstack"
    fixed_ips          = { (var.sandbox_zone) = { ipv4 = "10.98.0.20", ipv6 = cidrhost(cidrsubnet(run.setup_vpc.ipv6_cidr_block, 8, 1), 32) } }
  }

  assert {
    condition     = output.id == run.files.id && output.mount_target_ids[var.sandbox_zone] != run.files.mount_target_ids[var.sandbox_zone]
    error_message = "Own addresses must make the entrance again and keep the files."
  }

  assert {
    condition     = aws_efs_mount_target.this[var.sandbox_zone].ip_address == "10.98.0.20" && cidrhost("${aws_efs_mount_target.this[var.sandbox_zone].ipv6_address}/128", 0) == cidrhost(cidrsubnet(run.setup_vpc.ipv6_cidr_block, 8, 1), 32)
    error_message = "AWS must give the entrance your IPv4 and IPv6 address."
  }
}
