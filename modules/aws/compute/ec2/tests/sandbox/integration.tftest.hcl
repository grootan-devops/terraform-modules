# Sandbox integration test. Creates real instances, volumes, a backup vault and plan that cost money
# while they exist. Run only in a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_vpc_id=<vpc-...>' \
#     -var 'sandbox_subnet_ids=["<subnet in AZ a>","<subnet in AZ b>"]' \
#     -var 'sandbox_vpc_cidr=<VPC CIDR>' \
#     -var 'sandbox_unencrypted_ami_id=<ami-... with an unencrypted root snapshot>' \
#     -var 'sandbox_bad_ami_id=<ami-... whose instances fail health checks>' \
#     -var 'sandbox_custom_service_linked_role_arn=<arn of AWSServiceRoleForAutoScaling_<suffix>>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites: the key is created beforehand with security/kms in sandbox_region with KP1 and KP2
# from the module README for the default Auto Scaling service-linked role (which exists in the
# account); the private subnets reach SSM through interface endpoints (ssm, ssmmessages, ec2messages)
# inside sandbox_vpc_cidr; AWS Backup opt-in for EBS is on in the Region.
#
# Facts from the spec's open questions. Terraform asserts what it can see; the rest are CLI checks to
# run while the fleet of a run exists (between runs, with -verbose, or by pausing the test):
#   OQ12  Every volume of an instance launched from an unencrypted AMI is encrypted with the key:
#         aws ec2 describe-volumes --filters Name=tag:Backup,Values=ec2sbx-dev-itest \
#           --query 'Volumes[].[VolumeId,Encrypted,KmsKeyId]'  -> all true, KmsKeyId = the key ARN.
#   IMDS  An IMDSv1 request fails on an instance (SSM session): curl -s -o /dev/null -w '%%{http_code}'
#         http://169.254.169.254/latest/meta-data/ -> 401. With a token it returns 200.
#   R7    No public IP: aws ec2 describe-instances --filters Name=tag:aws:autoscaling:groupName,Values=ec2sbx-dev-itest
#           --query 'Reservations[].Instances[].PublicIpAddress' -> empty.
#   A34   SSM reachability: aws ssm describe-instance-information shows each instance Online.
#   R4    Refresh with auto rollback on a bad AMI (run "bad_ami_rolls_back"): describe-instance-refreshes
#         ends in RollbackSuccessful and the instances keep the previous launch template version.
#   OQ20  Refresh of a group of one (run "single_instance_refresh"): note the downtime with min 90 / max 100.
#   A16   Warm pool Stopped (run "warm_pool"): describe-warm-pool lists Warmed:Stopped instances.
#   OQ4   The backup selection picks volumes only: start an on-demand job for the plan's selection, then
#         list-recovery-points-by-backup-vault shows EBS recovery points and no EC2 instance ones.
#         Restore one to a new volume (start-restore-job, resource type EBS) and attach it to a test
#         instance; the restored volume is encrypted with the key.
#   OQ9   Repeat run "fleet_default" with a multi-Region key (mrk-) and check the volumes encrypt.
#   V2    A disabled key fails at plan: disable the key, run `terraform plan` on the fleet, expect
#         "must name an enabled key"; re-enable it.
#   A19   Alarm metrics exist: aws cloudwatch list-metrics --namespace AWS/AutoScaling
#           --dimensions Name=AutoScalingGroupName,Value=ec2sbx-dev-itest
#   KP1   Custom-suffix service-linked role: create AWSServiceRoleForAutoScaling_ec2sbx, add it to the
#         key policy (KP1, KP2) and run "custom_service_linked_role" with its ARN.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "ec2sbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  network = {
    vpc_id     = var.sandbox_vpc_id
    subnet_ids = var.sandbox_subnet_ids
  }
  image = {
    id = var.sandbox_unencrypted_ami_id
  }
  security_group = {
    egress = {
      https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = var.sandbox_vpc_cidr }
    }
  }
  data_volumes = {
    data = { device_name = "/dev/sdf", size = 10 }
  }
  group = {
    min_size = 2
    max_size = 2
  }
}

# Two instances over two AZs from an unencrypted AMI; every mapping encrypted with the key (OQ12).
run "fleet_default" {
  assert {
    condition     = aws_autoscaling_group.this.min_size == 2 && length(aws_autoscaling_group.this.availability_zones) == 2
    error_message = "The group reached two instances over two AZs."
  }

  assert {
    condition     = alltrue([for mapping in aws_launch_template.this.block_device_mappings : mapping.ebs[0].encrypted == "true" && mapping.ebs[0].kms_key_id == var.sandbox_kms_key_arn])
    error_message = "Every launch template mapping is encrypted with the key."
  }

  assert {
    condition     = aws_launch_template.this.metadata_options[0].http_tokens == "required" && aws_launch_template.this.network_interfaces[0].associate_public_ip_address == "false"
    error_message = "IMDSv2 required and no public IP."
  }

  assert {
    condition     = output.backup_plan_arn != null && output.backup_vault_arn != null && output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The backup plan and vault exist; the key is read back."
  }
}

# Alarm metrics and alarms exist for the group (A19).
run "alarms" {
  variables {
    alarms = { create = true }
  }

  assert {
    condition     = length(output.alarm_arns) == 3
    error_message = "With min_size = max_size, three alarms exist (max_capacity_reached is omitted)."
  }
}

# A bad AMI starts a refresh that fails its health checks and rolls back (R4).
run "bad_ami_rolls_back" {
  variables {
    image = { id = var.sandbox_bad_ami_id }
    group = {
      min_size                  = 2
      max_size                  = 2
      health_check_grace_period = 120
    }
    instance_refresh = {
      min_healthy_percentage = 50
      instance_warmup        = 60
    }
  }

  assert {
    condition     = aws_autoscaling_group.this.instance_refresh[0].preferences[0].auto_rollback
    error_message = "Auto rollback is on; check describe-instance-refreshes for RollbackSuccessful."
  }
}

# A group of one in one AZ, then a refresh (OQ20).
run "single_instance_refresh" {
  variables {
    network = {
      vpc_id     = var.sandbox_vpc_id
      subnet_ids = [var.sandbox_subnet_ids[0]]
    }
    ha    = { multi_az = false }
    group = { min_size = 1, max_size = 1 }
    instance = {
      user_data = "#!/bin/bash\necho refresh-1 > /etc/motd\n"
    }
  }

  assert {
    condition     = aws_autoscaling_group.this.max_size == 1 && length(aws_autoscaling_group.this.vpc_zone_identifier) == 1
    error_message = "A single instance is a group of one."
  }
}

# Warm pool in the Stopped state (A16).
run "warm_pool" {
  variables {
    warm_pool = { create = true, min_size = 1 }
  }

  assert {
    condition     = aws_autoscaling_group.this.warm_pool[0].pool_state == "Stopped"
    error_message = "A Stopped warm pool exists."
  }
}

# Custom-suffix service-linked role with KP1 and KP2 for that role in the key policy.
run "custom_service_linked_role" {
  variables {
    group = {
      min_size                = 2
      max_size                = 2
      service_linked_role_arn = var.sandbox_custom_service_linked_role_arn
    }
  }

  assert {
    condition     = aws_autoscaling_group.this.service_linked_role_arn == var.sandbox_custom_service_linked_role_arn
    error_message = "The group launches with the custom-suffix service-linked role."
  }
}
