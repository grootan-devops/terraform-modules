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
    ipv6       = { enabled = true }
    subnets    = { servers = { type = "isolated", cidr_blocks = { us-east-1a = "10.93.0.0/24", us-east-1b = "10.93.1.0/24" }, ipv6_subnet_numbers = { us-east-1a = 0, us-east-1b = 1 } } }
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

run "setup_snapshot" {
  state_key = "snapshot"

  module {
    source = "./tests/sandbox/snapshot"
  }

  variables {
    zone = "us-east-1a"
  }
}

run "setup_license" {
  state_key = "license"

  module {
    source = "../../management/license-manager"
  }

  variables {
    name     = "license"
    licenses = { servers = { counting_type = "Instance" } }
  }
}

run "single" {
  state_key = "single"

  variables {
    name                = "one"
    maintenance_times   = { weekend = { days = ["saturday", "sunday"], start_hour = 23, hours = 2 } }
    security_group_ids  = [run.setup_security_group.id]
    kms_key_arn         = run.setup_kms.arn
    ipv6                = { addresses = 1, primary = true }
    metadata            = { ipv6 = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 45 }
    placement           = { strategy = "partition", partitions = 2, partition_number = 2 }

    data_disks = {
      files = { device_name = "/dev/sdf", size = 1 }
      copy  = { device_name = "/dev/sdg", snapshot_id = run.setup_snapshot.id, initialization_rate = 100 }
    }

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

  assert {
    condition     = length(aws_network_interface.this["this"].ipv6_addresses) == 1 && aws_instance.this["this"].placement_partition_number == 2
    error_message = "The server must have one IPv6 address and run in partition 2."
  }

  assert {
    condition     = startswith(aws_ebs_volume.this["copy"].id, "vol-") && aws_ebs_volume.this["copy"].size == 1
    error_message = "The disk must take its size from the snapshot."
  }

  assert {
    condition     = strcontains(aws_cloudcontrolapi_resource.maintenance[0].id, ":instance-event-window/iew-")
    error_message = "The maintenance times must exist, and their ID must be the end of the ARN."
  }
}

run "single_again" {
  state_key = "single"
  command   = plan

  variables {
    name                = "one"
    maintenance_times   = { weekend = { days = ["saturday", "sunday"], start_hour = 23, hours = 2 } }
    security_group_ids  = [run.setup_security_group.id]
    kms_key_arn         = run.setup_kms.arn
    ipv6                = { addresses = 1, primary = true }
    metadata            = { ipv6 = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 45 }
    placement           = { strategy = "partition", partitions = 2, partition_number = 2 }

    data_disks = {
      files = { device_name = "/dev/sdf", size = 1 }
      copy  = { device_name = "/dev/sdg", snapshot_id = run.setup_snapshot.id, initialization_rate = 100 }
    }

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

run "single_stop_protection" {
  state_key = "single"

  variables {
    name                = "one"
    maintenance_times   = { weekend = { days = ["saturday", "sunday"], start_hour = 23, hours = 2 } }
    security_group_ids  = [run.setup_security_group.id]
    kms_key_arn         = run.setup_kms.arn
    ipv6                = { addresses = 1, primary = true }
    metadata            = { ipv6 = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 45 }
    placement           = { strategy = "partition", partitions = 2, partition_number = 2 }

    data_disks = {
      files = { device_name = "/dev/sdf", size = 1 }
      copy  = { device_name = "/dev/sdg", snapshot_id = run.setup_snapshot.id, initialization_rate = 100 }
    }

    single = {
      subnet_id              = run.setup_vpc.subnet_ids["servers"][0]
      termination_protection = false
      final_snapshots        = false
      stop_protection        = true
      schedule               = { start = "cron(0 7 ? * MON-FRI *)" }
    }
  }

  assert {
    condition     = output.id == run.single.id && aws_instance.this["this"].disable_api_stop
    error_message = "The protection must turn on without a new server."
  }
}

# Terraform cannot destroy a server with stop_protection, so this run must come after the one that turns it on.
run "single_stop_protection_off" {
  state_key = "single"

  variables {
    name                = "one"
    maintenance_times   = { weekend = { days = ["saturday", "sunday"], start_hour = 23, hours = 2 } }
    security_group_ids  = [run.setup_security_group.id]
    kms_key_arn         = run.setup_kms.arn
    ipv6                = { addresses = 1, primary = true }
    metadata            = { ipv6 = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 45 }
    placement           = { strategy = "partition", partitions = 2, partition_number = 2 }

    data_disks = {
      files = { device_name = "/dev/sdf", size = 1 }
      copy  = { device_name = "/dev/sdg", snapshot_id = run.setup_snapshot.id, initialization_rate = 100 }
    }

    single = {
      subnet_id              = run.setup_vpc.subnet_ids["servers"][0]
      termination_protection = false
      final_snapshots        = false
      schedule               = { stop = "cron(0 19 ? * MON-FRI *)" }
    }
  }

  assert {
    condition     = output.id == run.single.id && !aws_instance.this["this"].disable_api_stop
    error_message = "The protection must turn off again without a new server."
  }
}

run "group" {
  state_key = "group"

  variables {
    name                = "many"
    maintenance_times   = { sunday = { days = ["sunday"], start_hour = 0, hours = 24 } }
    encryption          = "aws_key"
    security_group_ids  = [run.setup_security_group.id]
    data_disks          = { copy = { device_name = "/dev/sdf", snapshot_id = run.setup_snapshot.id, initialization_rate = 100 } }
    ipv6                = { addresses = 1, primary = true }
    metadata            = { ipv6 = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 45 }
    rolling_update      = { standby_servers = "Terminate" }

    lifecycle_hooks = {
      ready = { on = "launch", wait_seconds = 30, if_no_answer = "CONTINUE" }
      drain = { on = "terminate", wait_seconds = 30, if_no_answer = "CONTINUE" }
    }

    scaling = {
      metrics               = { busy = { target = 50, namespace = "ec2-sbx", name = "Busy", unit = "Percent", period = 10 } }
      scale_in              = false
      forecast              = "watch"
      forecast_lead_seconds = 600
    }

    group = {
      subnet_ids          = run.setup_vpc.subnet_ids["servers"]
      min_size            = 1
      max_size            = 2
      on_abandoned_hook   = "retain"
      suspended_processes = ["AZRebalance"]
    }
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].desired_capacity == 1 && output.launch_template_id != null
    error_message = "The group must run one server from its template."
  }

  assert {
    condition     = startswith(aws_autoscaling_policy.metric["busy"].arn, "arn:") && startswith(aws_autoscaling_policy.forecast[0].arn, "arn:")
    error_message = "AWS must accept the own metric and the forecast."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].instance_lifecycle_policy[0].retention_triggers[0].terminate_hook_abandon == "retain"
    error_message = "The group must keep a server whose hook is abandoned."
  }
}

run "group_rolling_update" {
  state_key = "group"

  variables {
    name                = "many"
    maintenance_times   = { sunday = { days = ["sunday"], start_hour = 0, hours = 24 } }
    encryption          = "aws_key"
    security_group_ids  = [run.setup_security_group.id]
    data_disks          = { copy = { device_name = "/dev/sdf", snapshot_id = run.setup_snapshot.id, initialization_rate = 100 } }
    ipv6                = { addresses = 1, primary = true }
    metadata            = { ipv6 = true, tags = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 45 }
    rolling_update      = { standby_servers = "Terminate" }

    lifecycle_hooks = {
      ready = { on = "launch", wait_seconds = 30, if_no_answer = "CONTINUE" }
      drain = { on = "terminate", wait_seconds = 30, if_no_answer = "CONTINUE" }
    }

    scaling = {
      metrics               = { busy = { target = 50, namespace = "ec2-sbx", name = "Busy", unit = "Percent", period = 10 } }
      scale_in              = false
      forecast              = "watch"
      forecast_lead_seconds = 600
    }

    group = {
      subnet_ids        = run.setup_vpc.subnet_ids["servers"]
      min_size          = 1
      max_size          = 2
      on_abandoned_hook = "terminate"
    }
  }

  assert {
    condition     = output.launch_template_id == run.group.launch_template_id && aws_launch_template.this["this"].latest_version == 2
    error_message = "The template must have a second version, which starts the rolling update."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].instance_lifecycle_policy[0].retention_triggers[0].terminate_hook_abandon == "terminate" && try(length(aws_autoscaling_group.this["this"].suspended_processes), 0) == 0
    error_message = "The group must end servers again, and no part of it may be paused."
  }
}

run "enclaves_and_license" {
  state_key = "enclaves"

  variables {
    name               = "enclaves"
    instance_type      = "c8g.large"
    encryption         = "aws_key"
    security_group_ids = [run.setup_security_group.id]
    nitro_enclaves     = true
    cpu_options        = { cores = 2, threads_per_core = 1 }

    group = {
      subnet_ids          = run.setup_vpc.subnet_ids["servers"]
      min_size            = 1
      max_size            = 1
      bandwidth_weighting = "vpc-1"
      license_arns        = [run.setup_license.license_arns["servers"]]
    }
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].desired_capacity == 1 && startswith(output.launch_template_id, "lt-")
    error_message = "The group must start a server with all of these settings."
  }
}

run "nested_virtualization" {
  state_key = "nested"

  variables {
    name               = "nested"
    instance_type      = "c8i-flex.large"
    encryption         = "aws_key"
    security_group_ids = [run.setup_security_group.id]
    cpu_options        = { cores = 1, threads_per_core = 1, nested_virtualization = true }

    single = {
      subnet_id              = run.setup_vpc.subnet_ids["servers"][0]
      termination_protection = false
      final_snapshots        = false
    }
  }

  assert {
    condition     = aws_instance.this["this"].instance_state == "running" && aws_instance.this["this"].cpu_options[0].nested_virtualization == "enabled" && aws_instance.this["this"].cpu_options[0].threads_per_core == 1
    error_message = "The server must run with nested virtualization and one thread."
  }
}
