provider "aws" {
  region = "us-east-1"
}

variables {
  application   = "ec2-sbx"
  environment   = "dev"
  name          = "it"
  instance_type = "t4g.micro"
  single        = null
  group         = null
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.93.0.0/16"
    encryption = "aws_key"
    subnets    = { servers = { type = "isolated", cidr_blocks = { us-east-1a = "10.93.0.0/24", us-east-1b = "10.93.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    description = "EC2 sandbox test"
    vpc_id      = run.setup_vpc.id
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "key"
    deletion_window_in_days = 7
  }
}

run "single" {
  state_key = "single"

  variables {
    name               = "one"
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    data_disks         = { files = { device_name = "/dev/sdf", size = 1 } }
    single = {
      subnet_id              = run.setup_vpc.subnet_ids["servers"][0]
      termination_protection = false
      final_snapshots        = false
      schedule               = { stop = "cron(0 19 ? * MON-FRI *)" }
    }
  }

  assert {
    condition     = aws_instance.this["this"].instance_state == "running" && aws_instance.this["this"].public_ip == ""
    error_message = "The server must run and have no public address."
  }

  assert {
    condition     = aws_instance.this["this"].root_block_device[0].kms_key_id == run.setup_kms.arn && aws_ebs_volume.this["files"].encrypted
    error_message = "The disks must be encrypted with the key."
  }
}

run "single_again" {
  state_key = "single"
  command   = plan

  variables {
    name               = "one"
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    data_disks         = { files = { device_name = "/dev/sdf", size = 1 } }
    single = {
      subnet_id              = run.setup_vpc.subnet_ids["servers"][0]
      termination_protection = false
      final_snapshots        = false
      schedule               = { stop = "cron(0 19 ? * MON-FRI *)" }
    }
  }

  assert {
    condition     = aws_instance.this["this"].id == run.single.id
    error_message = "A second plan must keep the server."
  }
}

run "group" {
  state_key = "group"

  variables {
    name               = "many"
    encryption         = "aws_key"
    security_group_ids = [run.setup_security_group.id]
    lifecycle_hooks    = { ready = { on = "launch", wait_seconds = 30, if_no_answer = "CONTINUE" } }
    group = {
      subnet_ids = run.setup_vpc.subnet_ids["servers"]
      min_size   = 1
      max_size   = 2
    }
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].desired_capacity == 1 && output.launch_template_id != null
    error_message = "The group must run one server from its template."
  }
}
