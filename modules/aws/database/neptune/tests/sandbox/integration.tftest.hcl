provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "second"
  region = "us-west-2"
}

variables {
  application         = "neptune-sbx"
  environment         = "dev"
  name                = "it"
  engine_version      = "1.4.8.1"
  instance_class      = "db.serverless"
  serverless          = { min_capacity = 1, max_capacity = 2.5 }
  deletion_protection = false
  final_snapshot      = false
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block        = "10.90.0.0/16"
    encryption        = "aws_key"
    flow_logs         = { cloudwatch = { enabled = false } }
    gateway_endpoints = { s3 = { enabled = true } }

    subnets = {
      graph  = { type = "isolated", cidr_blocks = { us-east-1a = "10.90.0.0/24", us-east-1b = "10.90.1.0/24", us-east-1c = "10.90.2.0/24" } }
      public = { type = "public", cidr_blocks = { us-east-1a = "10.90.3.0/24", us-east-1b = "10.90.4.0/24" } }
    }
  }
}

run "setup_vpc_second" {
  state_key = "vpc_second"

  module {
    source = "../../network/vpc"
  }

  providers = { aws = aws.second }

  variables {
    name       = "second"
    cidr_block = "10.91.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { graph = { type = "isolated", cidr_blocks = { us-west-2a = "10.91.0.0/24", us-west-2b = "10.91.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    description = "Neptune sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.90.0.0/16", from_port = 8182 }, analytics = { cidr_ipv4 = "10.90.0.0/16", from_port = 443 } }
  }
}

run "setup_security_group_second" {
  state_key = "security_group_second"

  module {
    source = "../../network/security-group"
  }

  providers = { aws = aws.second }

  variables {
    name        = "second"
    description = "Neptune sandbox test"
    vpc_id      = run.setup_vpc_second.id
    ingress     = { vpc = { cidr_ipv4 = "10.91.0.0/16", from_port = 8182 } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/neptune/neptune-sbx-*"] }]
      }
    }

    service_principals = {
      rds_events = {
        service            = "events.rds.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
        encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:${split(":", run.setup_vpc.arn)[4]}:neptune-sbx-dev-it" }
      }
    }
  }
}

run "setup_kms_second" {
  state_key = "kms_second"

  module {
    source = "../../security/kms"
  }

  providers = { aws = aws.second }

  variables {
    name                    = "second"
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn

    publishers = {
      clusters  = "arn:aws:rds:us-east-1:${split(":", run.setup_vpc.arn)[4]}:cluster:neptune-sbx-*"
      instances = "arn:aws:rds:us-east-1:${split(":", run.setup_vpc.arn)[4]}:db:neptune-sbx-*"
    }
  }
}

run "setup_load_role" {
  state_key = "load_role"

  module {
    source = "../../security/iam/role"
  }

  variables {
    name                = "it-load"
    trusted_services    = ["rds.amazonaws.com"]
    managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"]
  }
}

run "defaults" {
  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
  }

  assert {
    condition     = output.id == "neptune-sbx-dev-it" && output.port == 8182 && can(regex("^neptune-sbx-dev-it\\.cluster-[a-z0-9]+\\.us-east-1\\.neptune\\.amazonaws\\.com$", output.endpoint)) && can(regex("^cluster-[A-Z0-9]+$", output.resource_id))
    error_message = "AWS must create the cluster. Got ${output.endpoint} and ${output.resource_id}."
  }

  assert {
    condition     = length(aws_neptune_cluster_instance.this) == 1 && aws_neptune_cluster_instance.this["a"].writer
    error_message = "AWS must make one instance, and it must write."
  }
}

run "no_change" {
  command = plan

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
  }

  assert {
    condition     = aws_neptune_cluster.this.engine_version == "1.4.8.1" && output.endpoint == run.defaults.endpoint && aws_neptune_cluster.this.network_type == "IPV4"
    error_message = "A second plan must keep the cluster."
  }
}

run "everything" {
  variables {
    instances           = { a = {}, b = {} }
    subnet_ids          = run.setup_vpc.subnet_ids["graph"]
    security_group_ids  = [run.setup_security_group.id]
    kms_key_arn         = run.setup_kms.arn
    updates             = { immediately = true }
    associated_roles    = { load = run.setup_load_role.arn }
    parameters          = { neptune_query_timeout = "60000", neptune_streams = "1", neptune_slow_query_log_threshold = "1000", neptune_result_cache = "1" }
    backup_window       = "01:00-02:00"
    maintenance_window  = "sun:03:00-sun:04:00"
    reader_auto_scaling = { max_readers = 1, scale_in = false }
    logs                = { create = true }
    alarms              = { create = true, thresholds = { cache_hit_ratio = 99, client_errors = 1, free_memory = 1, global_lag = 60000 } }
    alerts = {
      all = {
        sns_topic_arn = run.setup_topic.arn
        events        = ["availability", "backup", "configuration change", "creation", "deletion", "failover", "failure", "low storage", "maintenance", "notification", "read replica", "recovery", "restoration"]
      }
    }

    endpoints = {
      first = { type = "any", instances = ["a"] }
      rest  = { excluded_instances = ["a"] }
    }
  }

  assert {
    condition     = output.arn == run.defaults.arn && length(output.custom_endpoints) == 2 && length(output.alarm_arns) == 10
    error_message = "AWS must change the same cluster and accept every part."
  }

  assert {
    condition     = length(distinct([for instance in aws_neptune_cluster_instance.this : instance.availability_zone])) == 2
    error_message = "AWS must put the second instance into another zone."
  }

  assert {
    condition     = startswith(aws_appautoscaling_policy.readers[0].arn, "arn:") && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].disable_scale_in
    error_message = "AWS must keep that no reader is taken away."
  }
}

run "back_again" {
  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    updates            = { immediately = true }
  }

  assert {
    condition     = output.arn == run.defaults.arn && length(output.custom_endpoints) == 0 && length(output.alarm_arns) == 0
    error_message = "Every optional part must go, and the cluster must stay."
  }
}

run "analytics_import_role" {
  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    analytics_import   = { bucket_arn = "arn:aws:s3:::neptune-sbx-files", kms_key_arn = run.setup_kms.arn }
  }

  assert {
    condition     = startswith(output.analytics_import_role_arn, "arn:")
    error_message = "AWS must accept the service and the policy of the import role."
  }
}

run "major_upgrade" {
  variables {
    engine_version     = "1.5.0.1"
    subnet_ids         = run.setup_vpc.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    updates            = { immediately = true, allow_major = true }
  }

  assert {
    condition     = output.arn == run.defaults.arn && startswith(aws_neptune_cluster.this.engine_version, "1.5.") && aws_neptune_cluster_parameter_group.this.family == "neptune1.5"
    error_message = "AWS must upgrade the same cluster with the new parameter groups."
  }
}

run "public_with_aws_key" {
  state_key = "public"

  variables {
    name               = "public"
    instances          = { a = {} }
    subnet_ids         = run.setup_vpc.subnet_ids["public"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    public_access      = true
  }

  assert {
    condition     = aws_neptune_cluster_instance.this["a"].publicly_accessible && aws_neptune_cluster.this.storage_encrypted
    error_message = "AWS must accept a public instance and encrypt it with its own key."
  }
}

run "global_first" {
  state_key = "global_first"

  variables {
    name               = "global"
    engine_version     = "1.5.0.1"
    instance_class     = "db.r6g.large"
    serverless         = null
    instances          = { a = {} }
    subnet_ids         = run.setup_vpc.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    global             = { create = true }
  }

  assert {
    condition     = output.global_id == "neptune-sbx-dev-global-global"
    error_message = "AWS must make a global database from the cluster."
  }
}

run "global_second" {
  state_key = "global_second"
  providers = { aws = aws.second }

  variables {
    name               = "second"
    engine_version     = "1.5.0.1"
    instance_class     = "db.r6g.large"
    serverless         = null
    instances          = { a = {} }
    subnet_ids         = run.setup_vpc_second.subnet_ids["graph"]
    security_group_ids = [run.setup_security_group_second.id]
    kms_key_arn        = run.setup_kms_second.arn
    global             = { id = run.global_first.global_id }
  }

  assert {
    condition     = aws_neptune_cluster.this.global_cluster_identifier == run.global_first.global_id
    error_message = "The cluster of the second Region must join."
  }
}
