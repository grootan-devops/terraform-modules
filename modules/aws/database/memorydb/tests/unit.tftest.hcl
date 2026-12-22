mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  mock_data "aws_memorydb_acl" {
    defaults = {
      user_names = ["shared-reader"]
    }
  }

  mock_data "aws_memorydb_snapshot" {
    defaults = {
      cluster_configuration = [
        {
          description              = "seed"
          engine                   = "valkey"
          engine_version           = "7.3"
          maintenance_window       = "sun:05:00-sun:06:00"
          name                     = "app-dev-seed"
          node_type                = "db.t4g.small"
          num_shards               = 1
          parameter_group_name     = "default.memorydb-valkey7"
          port                     = 6379
          snapshot_retention_limit = 7
          snapshot_window          = "03:00-04:00"
          subnet_group_name        = "app-dev-seed"
          topic_arn                = ""
          vpc_id                   = "vpc-0123456789abcdef0"
        }
      ]
    }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      arn = "arn:aws:memorydb:us-east-1:111122223333:cluster/app-dev-cache"
      cluster_endpoint = [
        {
          address = "clustercfg.app-dev-cache.abcdef.memorydb.us-east-1.amazonaws.com"
          port    = 6379
        }
      ]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = {
      arn = "arn:aws:memorydb:us-east-1:111122223333:user/app-dev-cache-app"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0fedcba9876543210"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:app-dev-cache"
    }
  }
}

# The second subnet sits in another AZ, so the Multi-AZ default passes.
override_data {
  target = data.aws_subnet.this["1"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1b"
  }
}

variables {
  application = "app"
  environment = "dev"
  name        = "cache"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network = {
    vpc_id                     = "vpc-0123456789abcdef0"
    subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    ingress_security_group_ids = { app = "sg-0aaaaaaaaaaaaaaaa" }
  }
  access = {
    users = {
      app = {}
    }
  }
}

# ---------------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_memorydb_cluster.this.name == "app-dev-cache" && output.name == "app-dev-cache" && length(aws_memorydb_cluster.this.name) <= 40
    error_message = "The cluster name must be the rendered name app-dev-cache, at most 40 characters."
  }

  assert {
    condition     = aws_memorydb_cluster.this.engine == "valkey" && aws_memorydb_cluster.this.engine_version == "7.3" && aws_memorydb_cluster.this.node_type == "db.t4g.small"
    error_message = "Defaults must be engine valkey, version 7.3 and node type db.t4g.small."
  }

  assert {
    condition     = aws_memorydb_cluster.this.tls_enabled == true && aws_memorydb_cluster.this.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "TLS must be on and the cluster encrypted with the checked key ARN from the data source."
  }

  assert {
    condition     = aws_memorydb_cluster.this.data_tiering == false && aws_memorydb_cluster.this.port == 6379 && aws_memorydb_cluster.this.network_type == "ipv4"
    error_message = "Data tiering must be off for t4g; port 6379 and IPv4 are fixed."
  }

  assert {
    condition     = aws_memorydb_cluster.this.num_shards == 1 && aws_memorydb_cluster.this.num_replicas_per_shard == 1
    error_message = "One shard with one replica by default (Multi-AZ)."
  }

  assert {
    condition     = aws_memorydb_cluster.this.description == "Managed by Terraform: app-dev-cache"
    error_message = "The description is fixed."
  }

  assert {
    condition     = aws_memorydb_parameter_group.this.family == "memorydb_valkey7" && aws_memorydb_parameter_group.this.name == "app-dev-cache-memorydb-valkey7" && aws_memorydb_cluster.this.parameter_group_name == "app-dev-cache-memorydb-valkey7"
    error_message = "The module-owned parameter group must use family memorydb_valkey7 and embed it in its name."
  }

  assert {
    condition     = aws_memorydb_subnet_group.this.name == "app-dev-cache" && aws_memorydb_cluster.this.subnet_group_name == "app-dev-cache"
    error_message = "The module-owned subnet group must be attached."
  }

  assert {
    condition     = aws_memorydb_cluster.this.snapshot_retention_limit == 7 && aws_memorydb_cluster.this.final_snapshot_name == "app-dev-cache-final" && aws_memorydb_cluster.this.snapshot_name == null
    error_message = "Backups must default to 7 days and a final snapshot app-dev-cache-final, with no restore."
  }

  assert {
    condition     = aws_memorydb_cluster.this.auto_minor_version_upgrade == true
    error_message = "Maintenance default: auto minor upgrades on."
  }

  assert {
    condition     = aws_memorydb_cluster.this.sns_topic_arn == null && aws_memorydb_cluster.this.multi_region_cluster_name == null
    error_message = "No notification topic and no multi-Region membership by default."
  }

  assert {
    condition     = length(aws_memorydb_acl.this) == 1 && aws_memorydb_acl.this[0].name == "app-dev-cache-acl" && aws_memorydb_cluster.this.acl_name == "app-dev-cache-acl"
    error_message = "One module ACL named <rendered>-acl must be created and attached."
  }

  assert {
    condition     = aws_memorydb_acl.this[0].user_names == toset(["app-dev-cache-app"]) && length(data.aws_memorydb_acl.existing) == 0
    error_message = "The ACL must hold the module user only; no existing ACL is read."
  }

  assert {
    condition     = aws_memorydb_user.this["app"].user_name == "app-dev-cache-app" && aws_memorydb_user.this["app"].authentication_mode[0].type == "iam" && aws_memorydb_user.this["app"].authentication_mode[0].passwords == null
    error_message = "The module user must use IAM authentication without passwords."
  }

  assert {
    condition     = aws_memorydb_user.this["app"].access_string == "on ~* -@all +@read"
    error_message = "The default access string must be read-only."
  }

  assert {
    condition     = length(local.alarms) == 0 && length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = aws_memorydb_cluster.this.tags["Application"] == "app" && aws_memorydb_cluster.this.tags["Environment"] == "dev" && aws_memorydb_cluster.this.tags["Name"] == "app-dev-cache" && aws_memorydb_cluster.this.tags["ManagedBy"] == "Terraform"
    error_message = "The four mandatory tags must be set."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_arn output must echo the checked key ARN."
  }
}

# B4 environment label: prod changes only the labels (names and the Environment tag).
run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_memorydb_cluster.this.name == "app-prod-cache" && aws_memorydb_cluster.this.tags["Environment"] == "prod" && output.name == "app-prod-cache"
    error_message = "prod must change the rendered name and the Environment tag."
  }

  assert {
    condition = alltrue([
      aws_memorydb_cluster.this.engine == "valkey",
      aws_memorydb_cluster.this.engine_version == "7.3",
      aws_memorydb_cluster.this.node_type == "db.t4g.small",
      aws_memorydb_cluster.this.tls_enabled == true,
      aws_memorydb_cluster.this.data_tiering == false,
      aws_memorydb_cluster.this.port == 6379,
      aws_memorydb_cluster.this.num_shards == 1,
      aws_memorydb_cluster.this.num_replicas_per_shard == 1,
      aws_memorydb_cluster.this.snapshot_retention_limit == 7,
      aws_memorydb_cluster.this.final_snapshot_name == "app-prod-cache-final",
      aws_memorydb_cluster.this.auto_minor_version_upgrade == true,
      aws_memorydb_cluster.this.sns_topic_arn == null,
      aws_memorydb_parameter_group.this.family == "memorydb_valkey7",
      aws_memorydb_user.this["app"].access_string == "on ~* -@all +@read",
      aws_memorydb_user.this["app"].authentication_mode[0].type == "iam",
      length(aws_vpc_security_group_ingress_rule.sg) == 1,
      length(local.alarms) == 0,
    ])
    error_message = "prod must use the same settings as the defaults run."
  }

  assert {
    condition     = output.kms_key_arn == run.defaults.kms_key_arn && output.alarm_arns == run.defaults.alarm_arns
    error_message = "prod outputs must match the defaults run apart from labels."
  }
}

run "outputs" {
  command = apply

  assert {
    condition     = output.endpoint == "clustercfg.app-dev-cache.abcdef.memorydb.us-east-1.amazonaws.com" && output.endpoint == aws_memorydb_cluster.this.cluster_endpoint[0].address
    error_message = "endpoint must be the cluster configuration endpoint address."
  }

  assert {
    condition     = output.port == 6379 && output.kms_key_arn != null && output.id == aws_memorydb_cluster.this.id && output.arn == "arn:aws:memorydb:us-east-1:111122223333:cluster/app-dev-cache"
    error_message = "port must be 6379, kms_key_arn never null, id and arn from the cluster."
  }

  assert {
    condition     = output.security_group_id == "sg-0fedcba9876543210" && output.subnet_group_name == "app-dev-cache" && output.parameter_group_name == "app-dev-cache-memorydb-valkey7" && output.acl_name == "app-dev-cache-acl"
    error_message = "Security group, subnet group, parameter group and ACL outputs are wrong."
  }

  assert {
    condition     = keys(output.user_arns) == ["app"] && output.connect_policy_json != null && output.alarm_arns == {}
    error_message = "user_arns must hold the module user, connect_policy_json must be set and alarm_arns empty."
  }
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Name = "caller-name", ManagedBy = "someone", team = "core" }
  }

  assert {
    condition     = aws_memorydb_cluster.this.tags["Name"] == "app-dev-cache" && aws_memorydb_cluster.this.tags["ManagedBy"] == "Terraform" && aws_memorydb_cluster.this.tags["team"] == "core"
    error_message = "Caller tags merge first; mandatory tags win."
  }

  assert {
    condition     = aws_security_group.this.tags["Name"] == "app-dev-cache-sg" && aws_security_group.this.tags["team"] == "core" && aws_memorydb_acl.this[0].tags["Name"] == "app-dev-cache-acl" && aws_memorydb_user.this["app"].tags["Name"] == "app-dev-cache-app"
    error_message = "Sub-resources override only Name."
  }

  assert {
    condition = alltrue([
      aws_memorydb_subnet_group.this.tags["team"] == "core",
      aws_memorydb_parameter_group.this.tags["team"] == "core",
      aws_memorydb_user.this["app"].tags["team"] == "core",
      aws_memorydb_acl.this[0].tags["team"] == "core",
      aws_vpc_security_group_ingress_rule.sg["app"].tags["team"] == "core",
      aws_vpc_security_group_ingress_rule.self.tags["team"] == "core",
      aws_vpc_security_group_egress_rule.self.tags["team"] == "core",
    ])
    error_message = "Caller tags must reach every taggable resource."
  }
}

run "long_name" {
  command = plan

  variables {
    application = "orders"
    environment = "staging"
    name        = "session-store-for-checkout-service"
    access = {
      users = { reporting-reader = {} }
    }
  }

  assert {
    condition     = length(aws_memorydb_cluster.this.name) == 40 && !endswith(aws_memorydb_cluster.this.name, "-") && !strcontains(aws_memorydb_cluster.this.name, "--")
    error_message = "Long names must truncate to exactly 40 characters without a trailing or double hyphen."
  }

  assert {
    condition     = aws_memorydb_cluster.this.name == "orders-staging-session-store-for-c-${substr(md5("orders-staging-session-store-for-checkout-service"), 0, 5)}"
    error_message = "Truncation keeps a 34-character prefix plus - and a 5-character MD5 of the full name."
  }

  assert {
    condition     = length(aws_memorydb_acl.this[0].name) <= 40 && aws_memorydb_acl.this[0].name != aws_memorydb_cluster.this.name && !strcontains(aws_memorydb_acl.this[0].name, "--")
    error_message = "The ACL name must be at most 40 characters and differ from the cluster name."
  }

  assert {
    condition     = length(aws_memorydb_user.this["reporting-reader"].user_name) <= 40 && !strcontains(aws_memorydb_user.this["reporting-reader"].user_name, "--") && !endswith(aws_memorydb_user.this["reporting-reader"].user_name, "-")
    error_message = "User names must be at most 40 characters, with no double or trailing hyphen."
  }

  assert {
    condition     = aws_memorydb_cluster.this.tags["Name"] == "orders-staging-session-store-for-checkout-service" && aws_memorydb_cluster.this.final_snapshot_name == "${aws_memorydb_cluster.this.name}-final"
    error_message = "The Name tag keeps the full rendered name; the final snapshot follows the truncated name."
  }
}

run "iam_users" {
  command = apply

  variables {
    access = {
      users = {
        reader = {}
        writer = { access_string = "on ~app:* +@all -@dangerous" }
      }
    }
  }

  override_resource {
    target = aws_memorydb_user.this["reader"]
    values = {
      arn = "arn:aws:memorydb:us-east-1:111122223333:user/app-dev-cache-reader"
    }
  }

  override_resource {
    target = aws_memorydb_user.this["writer"]
    values = {
      arn = "arn:aws:memorydb:us-east-1:111122223333:user/app-dev-cache-writer"
    }
  }

  assert {
    condition     = alltrue([for user in values(aws_memorydb_user.this) : user.authentication_mode[0].type == "iam"])
    error_message = "Every module user must use IAM authentication."
  }

  assert {
    condition     = jsondecode(output.connect_policy_json).Statement[0].Action == ["memorydb:Connect"] && !strcontains(output.connect_policy_json, "*")
    error_message = "connect_policy_json must grant only memorydb:Connect with no wildcard."
  }

  assert {
    condition = jsondecode(output.connect_policy_json).Statement[0].Resource == [
      "arn:aws:memorydb:us-east-1:111122223333:cluster/app-dev-cache",
      "arn:aws:memorydb:us-east-1:111122223333:user/app-dev-cache-reader",
      "arn:aws:memorydb:us-east-1:111122223333:user/app-dev-cache-writer",
    ]
    error_message = "connect_policy_json must name the cluster and each module user ARN."
  }

  assert {
    condition     = aws_memorydb_acl.this[0].user_names == toset(["app-dev-cache-reader", "app-dev-cache-writer"]) && length(output.user_arns) == 2
    error_message = "Both users must join the module ACL."
  }
}

run "existing_acl" {
  command = plan

  variables {
    access = { acl_name = "shared-readers" }
  }

  override_data {
    target = data.aws_memorydb_acl.existing[0]
    values = {
      name       = "shared-readers"
      user_names = ["shared-reader"]
    }
  }

  assert {
    condition     = length(aws_memorydb_user.this) == 0 && length(aws_memorydb_acl.this) == 0
    error_message = "No ACL or user may be created with access.acl_name."
  }

  assert {
    condition     = aws_memorydb_cluster.this.acl_name == "shared-readers" && output.acl_name == "shared-readers"
    error_message = "The supplied ACL must be attached."
  }

  assert {
    condition     = output.user_arns == {} && output.connect_policy_json == null
    error_message = "User outputs must be empty with access.acl_name."
  }
}

# The user_name_* runs pin local.user_names for three inputs; the matching v8_existing_user_matches_*
# runs pin the inline copy in the access validation to the same names. Together they cover the hash
# for names over 40 characters, the > 40 boundary (exactly 40 is kept) and the trailing-hyphen strip
# at the 34-character cut. Other edits to the copy are not caught.
run "user_name_truncated" {
  command = plan

  variables {
    access = {
      users = { reporting-service-long-name = {} }
    }
  }

  assert {
    condition     = aws_memorydb_user.this["reporting-service-long-name"].user_name == "app-dev-cache-reporting-service-lo-42e8a"
    error_message = "A 41-character user name must hash-truncate to app-dev-cache-reporting-service-lo-42e8a."
  }
}

run "user_name_exactly_40" {
  command = plan

  variables {
    access = {
      users = { abcdefghijklmnopqrstuvwxyz = {} }
    }
  }

  assert {
    condition     = aws_memorydb_user.this["abcdefghijklmnopqrstuvwxyz"].user_name == "app-dev-cache-abcdefghijklmnopqrstuvwxyz"
    error_message = "A 40-character user name must be kept as is, not hash-truncated."
  }
}

run "user_name_cut_ends_in_hyphen" {
  command = plan

  variables {
    access = {
      users = { abcdefghijklmnopqrs-tuvwxyz = {} }
    }
  }

  assert {
    condition     = aws_memorydb_user.this["abcdefghijklmnopqrs-tuvwxyz"].user_name == "app-dev-cache-abcdefghijklmnopqrs-690e8"
    error_message = "A 34-character cut ending in a hyphen must drop the hyphen before the hash: app-dev-cache-abcdefghijklmnopqrs-690e8."
  }
}

run "existing_users" {
  command = plan

  variables {
    access = {
      users               = { app = {} }
      existing_user_names = ["legacy-password-user"]
    }
  }

  assert {
    condition     = aws_memorydb_acl.this[0].user_names == toset(["app-dev-cache-app", "legacy-password-user"])
    error_message = "The module ACL must hold the module user and the existing user names."
  }

  assert {
    condition     = length(aws_memorydb_user.this) == 1
    error_message = "Existing users are referenced, not created."
  }
}

run "existing_users_only" {
  command = plan

  variables {
    access = {
      existing_user_names = ["legacy-password-user"]
    }
  }

  assert {
    condition     = aws_memorydb_acl.this[0].user_names == toset(["legacy-password-user"]) && length(aws_memorydb_user.this) == 0
    error_message = "An ACL of existing users only must be created without module users."
  }

  assert {
    condition     = output.connect_policy_json == null && output.user_arns == {}
    error_message = "connect_policy_json must be null without module users."
  }
}

run "tiering" {
  command = plan

  variables {
    cluster = { node_type = "db.r6gd.xlarge" }
  }

  assert {
    condition     = aws_memorydb_cluster.this.data_tiering == true && aws_memorydb_cluster.this.node_type == "db.r6gd.xlarge"
    error_message = "r6gd nodes must turn on data tiering."
  }
}

run "multi_region_member" {
  command = plan

  variables {
    cluster      = { node_type = "db.r7g.xlarge", engine_version = "7.3" }
    multi_region = { cluster_name = "virxk-orders-global" }
  }

  assert {
    condition     = aws_memorydb_cluster.this.multi_region_cluster_name == "virxk-orders-global" && aws_memorydb_cluster.this.data_tiering == false
    error_message = "multi_region.cluster_name must be passed to the cluster."
  }
}

run "engine_7_2" {
  command = plan

  variables {
    cluster = { engine_version = "7.2" }
  }

  assert {
    condition     = aws_memorydb_cluster.this.engine_version == "7.2" && aws_memorydb_parameter_group.this.family == "memorydb_valkey7"
    error_message = "Valkey 7.2 must use family memorydb_valkey7."
  }
}

run "restore" {
  command = plan

  variables {
    backup = { restore_snapshot_name = "app-dev-seed", final_snapshot = false }
  }

  assert {
    condition     = aws_memorydb_cluster.this.snapshot_name == "app-dev-seed" && length(data.aws_memorydb_snapshot.restore) == 1
    error_message = "restore_snapshot_name must be read and passed as snapshot_name."
  }

  assert {
    condition     = aws_memorydb_cluster.this.final_snapshot_name == null
    error_message = "final_snapshot = false must leave final_snapshot_name unset."
  }
}

run "restore_tiered" {
  command = plan

  variables {
    cluster = { node_type = "db.r6gd.2xlarge" }
    backup  = { restore_snapshot_name = "app-dev-tiered-seed" }
  }

  override_data {
    target = data.aws_memorydb_snapshot.restore[0]
    values = {
      cluster_configuration = [
        {
          description              = "tiered seed"
          engine                   = "valkey"
          engine_version           = "7.3"
          maintenance_window       = "sun:05:00-sun:06:00"
          name                     = "app-dev-tiered"
          node_type                = "db.r6gd.xlarge"
          num_shards               = 1
          parameter_group_name     = "default.memorydb-valkey7"
          port                     = 6379
          snapshot_retention_limit = 7
          snapshot_window          = "03:00-04:00"
          subnet_group_name        = "app-dev-tiered"
          topic_arn                = ""
          vpc_id                   = "vpc-0123456789abcdef0"
        }
      ]
    }
  }

  assert {
    condition     = aws_memorydb_cluster.this.snapshot_name == "app-dev-tiered-seed" && aws_memorydb_cluster.this.data_tiering == true
    error_message = "A tiered snapshot must restore into a tiered cluster."
  }
}

run "backup_custom" {
  command = plan

  variables {
    backup = { retention_days = 14, window = "03:00-04:00", final_snapshot_name = "app-dev-cache-last" }
  }

  assert {
    condition     = aws_memorydb_cluster.this.snapshot_retention_limit == 14 && aws_memorydb_cluster.this.snapshot_window == "03:00-04:00" && aws_memorydb_cluster.this.final_snapshot_name == "app-dev-cache-last"
    error_message = "Retention, window and final snapshot name must follow backup."
  }
}

run "security_group" {
  command = plan

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_security_group_ids    = { api = "sg-0aaaaaaaaaaaaaaaa", worker = "sg-0bbbbbbbbbbbbbbbb" }
      ingress_cidr_ipv4             = { office = "10.20.0.0/16" }
      additional_security_group_ids = ["sg-0cccccccccccccccc"]
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.sg) == 2 && aws_vpc_security_group_ingress_rule.sg["worker"].referenced_security_group_id == "sg-0bbbbbbbbbbbbbbbb"
    error_message = "One standalone ingress rule per client security group."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.cidr) == 1 && aws_vpc_security_group_ingress_rule.cidr["office"].cidr_ipv4 == "10.20.0.0/16"
    error_message = "One standalone ingress rule per CIDR."
  }

  assert {
    condition = alltrue([
      for rule in concat(values(aws_vpc_security_group_ingress_rule.sg), values(aws_vpc_security_group_ingress_rule.cidr), [aws_vpc_security_group_ingress_rule.self, aws_vpc_security_group_egress_rule.self]) :
      rule.ip_protocol == "tcp" && rule.from_port == 6379 && rule.to_port == 6379
    ])
    error_message = "Every rule must be TCP 6379 only."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.self.referenced_security_group_id == aws_security_group.this.id && aws_vpc_security_group_egress_rule.self.referenced_security_group_id == aws_security_group.this.id
    error_message = "Self rules must reference the module security group."
  }

  assert {
    condition     = length(aws_security_group.this.ingress) == 0 && length(aws_security_group.this.egress) == 0
    error_message = "The security group must have no inline rules."
  }

  assert {
    condition     = aws_memorydb_cluster.this.security_group_ids == toset(["sg-0fedcba9876543210", "sg-0cccccccccccccccc"])
    error_message = "The cluster must use the module security group plus the additional groups."
  }
}

run "no_ingress_is_allowed" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.sg) == 0 && length(aws_vpc_security_group_ingress_rule.cidr) == 0
    error_message = "With both ingress maps empty only the self rules exist."
  }
}

run "notification_topic" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:memorydb-events"
  }

  assert {
    condition     = aws_memorydb_cluster.this.sns_topic_arn == "arn:aws:sns:us-east-1:111122223333:memorydb-events"
    error_message = "notification_topic_arn must be passed through."
  }
}

run "custom_parameters" {
  command = plan

  variables {
    parameters = { "maxmemory-policy" = "allkeys-lru", "activedefrag" = "yes" }
  }

  assert {
    condition     = length(aws_memorydb_parameter_group.this.parameter) == 2 && contains([for parameter in aws_memorydb_parameter_group.this.parameter : "${parameter.name}=${parameter.value}"], "maxmemory-policy=allkeys-lru")
    error_message = "Custom parameters must be set on the module parameter group."
  }
}

run "single_node_without_ha" {
  command = plan

  variables {
    ha       = { multi_az = false }
    topology = { replicas_per_shard = 0 }
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0"]
    }
  }

  assert {
    condition     = aws_memorydb_cluster.this.num_replicas_per_shard == 0
    error_message = "ha.multi_az = false allows zero replicas and one subnet."
  }
}

run "maintenance" {
  command = plan

  variables {
    maintenance = { window = "sat:23:30-sun:00:30", auto_minor_version_upgrade = false }
  }

  assert {
    condition     = aws_memorydb_cluster.this.maintenance_window == "sat:23:30-sun:00:30" && aws_memorydb_cluster.this.auto_minor_version_upgrade == false
    error_message = "Maintenance settings must be passed through."
  }
}

run "topology_sharded" {
  command = plan

  variables {
    cluster  = { node_type = "db.r7g.large" }
    topology = { shards = 3, replicas_per_shard = 2 }
  }

  assert {
    condition     = aws_memorydb_cluster.this.num_shards == 3 && aws_memorydb_cluster.this.num_replicas_per_shard == 2
    error_message = "Shards and replicas must follow topology."
  }

  assert {
    condition     = length(local.node_suffixes) == 9 && contains(local.node_suffixes, "0003-003")
    error_message = "Node suffixes must cover 3 shards of 3 nodes."
  }
}

run "kms_outputs" {
  command = plan

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn && output.kms_key_arn != null && aws_memorydb_cluster.this.kms_key_arn == output.kms_key_arn
    error_message = "kms_key_arn output must equal the input key, never null, and be the cluster key."
  }
}

run "alarms_on" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = length(local.alarms) == 20 && length(output.alarm_arns) == 20
    error_message = "Ten kinds with a default threshold times two nodes must give 20 alarms."
  }

  assert {
    condition = alltrue([
      for kind in ["evictions", "curr_connections"] : length([for key in keys(local.alarms) : key if startswith(key, "${kind}_")]) == 0
    ])
    error_message = "evictions and curr_connections need a threshold before they exist."
  }

  assert {
    condition     = local.alarms["cpu_utilization_0001_001"].dimensions == { ClusterName = "app-dev-cache", NodeId = "app-dev-cache-0001-001" } && local.alarms["cpu_utilization_0001_002"].dimensions.NodeId == "app-dev-cache-0001-002"
    error_message = "Alarm dimensions must name the cluster and each node."
  }

  assert {
    condition = alltrue([
      local.alarms["cpu_utilization_0001_001"].threshold == 90,
      local.alarms["freeable_memory_0001_001"].threshold == 104857600,
      local.alarms["freeable_memory_0001_001"].comparison_operator == "LessThanThreshold",
      local.alarms["primary_link_health_0001_001"].comparison_operator == "LessThanThreshold",
      local.alarms["primary_link_health_0001_001"].statistic == "Minimum",
      local.alarms["max_replication_throughput_0001_002"].threshold == 104857600,
      local.alarms["replication_lag_0001_002"].threshold == 30,
    ])
    error_message = "Default thresholds, statistics and operators are wrong."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/MemoryDB" && alarm.treat_missing_data == "notBreaching" && alarm.period == 60 && alarm.evaluation_periods == 5 && alarm.datapoints_to_alarm == 5])
    error_message = "Every alarm uses AWS/MemoryDB, notBreaching and 5 of 5 one-minute periods."
  }
}

run "alarms_thresholds_and_disabled" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["cpu_utilization", "replication_lag_0001_002"]
      thresholds    = { evictions = 100, curr_connections = 5000, engine_cpu_utilization = 75, engine_cpu_utilization_0001_002 = 60 }
    }
  }

  assert {
    condition     = local.alarms["evictions_0001_001"].threshold == 100 && local.alarms["curr_connections_0001_002"].threshold == 5000
    error_message = "A threshold must turn evictions and curr_connections on."
  }

  assert {
    condition     = length([for key in keys(local.alarms) : key if startswith(key, "cpu_utilization_")]) == 0 && !contains(keys(local.alarms), "replication_lag_0001_002") && contains(keys(local.alarms), "replication_lag_0001_001")
    error_message = "A disabled kind skips every node; a disabled key skips that node only."
  }

  assert {
    condition     = local.alarms["engine_cpu_utilization_0001_001"].threshold == 75 && local.alarms["engine_cpu_utilization_0001_002"].threshold == 60
    error_message = "A key threshold must win over its kind threshold."
  }

  assert {
    condition     = length(local.alarms) == 21
    error_message = "20 defaults minus 2 cpu minus 1 replication_lag plus 2 evictions plus 2 curr_connections must give 21."
  }
}

run "alarms_without_replicas" {
  command = plan

  variables {
    ha       = { multi_az = false }
    topology = { replicas_per_shard = 0 }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = length(local.alarms) == 9 && length([for key in keys(local.alarms) : key if startswith(key, "replication_lag_")]) == 0
    error_message = "Without replicas there is no replication_lag alarm: 9 kinds on one node."
  }
}

# AWS emits MultiRegionClusterReplicationLag per shard and Region pair, so no per-node alarm exists.
run "alarms_multi_region" {
  command = plan

  variables {
    cluster      = { node_type = "db.r7g.xlarge" }
    multi_region = { cluster_name = "virxk-orders-global" }
    alarms       = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = length(local.alarms) == 20 && length([for alarm in values(local.alarms) : alarm if alarm.metric_name == "MultiRegionClusterReplicationLag"]) == 0
    error_message = "A multi-Region member gets the same 20 per-node alarms and no MultiRegionClusterReplicationLag alarm."
  }
}

# A kind threshold on a kind that does not apply (no replicas) stays valid and creates nothing.
run "alarms_kind_threshold_unavailable_kind" {
  command = plan

  variables {
    ha       = { multi_az = false }
    topology = { replicas_per_shard = 0 }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", thresholds = { replication_lag = 5 }, disabled = ["replication_lag_0001_001"] }
  }

  assert {
    condition     = length(local.alarms) == 9 && length([for key in keys(local.alarms) : key if startswith(key, "replication_lag_")]) == 0
    error_message = "A replication_lag kind threshold and key in disabled stay valid without replicas and create no alarm."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_actions]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: identity and tags (V1 to V3)
# ---------------------------------------------------------------------------------------------------

run "v1_environment_not_allowed" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "v2_application_uppercase" {
  command = plan

  variables {
    application = "Orders"
  }

  expect_failures = [var.application]
}

run "v2_application_starts_with_digit" {
  command = plan

  variables {
    application = "1orders"
  }

  expect_failures = [var.application]
}

run "v2_name_double_hyphen" {
  command = plan

  variables {
    name = "session--store"
  }

  expect_failures = [var.name]
}

run "v2_name_trailing_hyphen" {
  command = plan

  variables {
    name = "session-"
  }

  expect_failures = [var.name]
}

run "v2_rendered_name_too_long" {
  command = plan

  variables {
    name = join("-", [for index in range(40) : "abcd"])
  }

  expect_failures = [var.name]
}

run "v3_too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "v3_reserved_tag_prefix" {
  command = plan

  variables {
    tags = { "aws:owner" = "x" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: KMS (V4, X12)
# ---------------------------------------------------------------------------------------------------

run "v4_kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/memorydb"
  }

  expect_failures = [var.kms_key_arn]
}

run "v4_kms_aws_managed_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/memorydb"
  }

  expect_failures = [var.kms_key_arn]
}

# The provider's kms_key_arn argument accepts only an ARN.
run "v4_kms_key_id_rejected" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "x12_kms_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "x12_kms_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "x12_kms_rsa" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "x12_kms_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "x12_kms_other_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "000000000000"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "x12_kms_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "x12_kms_other_partition" {
  command = plan

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-us-gov:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: node type, engine, topology, HA (V5 to V7, X2, X3, X4)
# ---------------------------------------------------------------------------------------------------

run "v5_node_type_unsupported_family" {
  command = plan

  variables {
    cluster = { node_type = "db.r5.large" }
  }

  expect_failures = [var.cluster]
}

run "v5_node_type_unsupported_size" {
  command = plan

  variables {
    cluster = { node_type = "db.t4g.large" }
  }

  expect_failures = [var.cluster]
}

run "v5_node_type_r6gd_large" {
  command = plan

  variables {
    cluster = { node_type = "db.r6gd.large" }
  }

  expect_failures = [var.cluster]
}

run "v5_node_type_malformed" {
  command = plan

  variables {
    cluster = { node_type = "cache.r7g.large" }
  }

  expect_failures = [var.cluster]
}

run "v6_engine_version_redis" {
  command = plan

  variables {
    cluster = { engine_version = "6.2" }
  }

  expect_failures = [var.cluster]
}

run "v6_engine_version_patch" {
  command = plan

  variables {
    cluster = { engine_version = "7.2.6" }
  }

  expect_failures = [var.cluster]
}

run "v7_too_many_replicas" {
  command = plan

  variables {
    topology = { replicas_per_shard = 6 }
  }

  expect_failures = [var.topology]
}

run "v7_zero_shards" {
  command = plan

  variables {
    topology = { shards = 0 }
  }

  expect_failures = [var.topology]
}

run "v7_fractional_shards" {
  command = plan

  variables {
    topology = { shards = 1.5 }
  }

  expect_failures = [var.topology]
}

run "x2_multi_az_without_replicas" {
  command = plan

  variables {
    topology = { replicas_per_shard = 0 }
  }

  expect_failures = [var.ha]
}

run "x3_multi_az_one_subnet" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "x3_multi_az_subnets_in_one_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "x4_subnet_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0fffffffffffffff0"
      availability_zone = "us-east-1b"
    }
  }

  expect_failures = [aws_memorydb_cluster.this]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: access (V8 to V10, X1, X5, X6)
# ---------------------------------------------------------------------------------------------------

run "x1_both_modes" {
  command = plan

  variables {
    access = {
      acl_name = "shared-readers"
      users    = { app = {} }
    }
  }

  expect_failures = [var.access]
}

run "x1_acl_and_existing_users" {
  command = plan

  variables {
    access = {
      acl_name            = "shared-readers"
      existing_user_names = ["legacy-user"]
    }
  }

  expect_failures = [var.access]
}

run "x1_neither_mode" {
  command = plan

  variables {
    access = {}
  }

  expect_failures = [var.access]
}

run "v8_user_key_default" {
  command = plan

  variables {
    access = {
      users = { default = {} }
    }
  }

  expect_failures = [var.access]
}

run "v8_user_key_uppercase" {
  command = plan

  variables {
    access = {
      users = { Reader = {} }
    }
  }

  expect_failures = [var.access]
}

run "v8_user_key_too_long" {
  command = plan

  variables {
    access = {
      users = { (join("", [for index in range(41) : "a"])) = {} }
    }
  }

  expect_failures = [var.access]
}

run "v8_existing_user_default" {
  command = plan

  variables {
    access = {
      existing_user_names = ["default"]
    }
  }

  expect_failures = [var.access]
}

run "v8_existing_user_name_over_40" {
  command = plan

  variables {
    access = {
      existing_user_names = [join("", [for index in range(41) : "a"])]
    }
  }

  expect_failures = [var.access]
}

run "v8_existing_user_name_pattern" {
  command = plan

  variables {
    access = {
      existing_user_names = ["Legacy_User"]
    }
  }

  expect_failures = [var.access]
}

# app-dev-cache-legacy is the name the module gives the access.users key legacy.
run "v8_existing_user_matches_module_user" {
  command = plan

  variables {
    access = {
      users               = { legacy = {} }
      existing_user_names = ["app-dev-cache-legacy"]
    }
  }

  expect_failures = [var.access]
}

# app-dev-cache-reporting-service-long-name is 41 characters; the module renders it hash-truncated.
run "v8_existing_user_matches_truncated_module_user" {
  command = plan

  variables {
    access = {
      users               = { reporting-service-long-name = {} }
      existing_user_names = ["app-dev-cache-reporting-service-lo-42e8a"]
    }
  }

  expect_failures = [var.access]
}

# app-dev-cache-abcdefghijklmnopqrstuvwxyz is exactly 40 characters; the module keeps it as is.
run "v8_existing_user_matches_40_character_module_user" {
  command = plan

  variables {
    access = {
      users               = { abcdefghijklmnopqrstuvwxyz = {} }
      existing_user_names = ["app-dev-cache-abcdefghijklmnopqrstuvwxyz"]
    }
  }

  expect_failures = [var.access]
}

# The 34-character cut of app-dev-cache-abcdefghijklmnopqrs-tuvwxyz ends in a hyphen, which the module
# drops before the hash.
run "v8_existing_user_matches_hyphen_cut_module_user" {
  command = plan

  variables {
    access = {
      users               = { abcdefghijklmnopqrs-tuvwxyz = {} }
      existing_user_names = ["app-dev-cache-abcdefghijklmnopqrs-690e8"]
    }
  }

  expect_failures = [var.access]
}

run "v8_too_many_users" {
  command = plan

  variables {
    access = {
      users               = { for index in range(60) : "user${index}" => {} }
      existing_user_names = [for index in range(41) : "legacy${index}"]
    }
  }

  expect_failures = [var.access]
}

run "v9_access_string_off" {
  command = plan

  variables {
    access = {
      users = { app = { access_string = "off ~* +@all" } }
    }
  }

  expect_failures = [var.access]
}

run "v9_access_string_without_on" {
  command = plan

  variables {
    access = {
      users = { app = { access_string = "~* -@all +@read" } }
    }
  }

  expect_failures = [var.access]
}

run "v9_access_string_reset" {
  command = plan

  variables {
    access = {
      users = { app = { access_string = "on reset ~* +@read" } }
    }
  }

  expect_failures = [var.access]
}

run "v9_access_string_empty" {
  command = plan

  variables {
    access = {
      users = { app = { access_string = "" } }
    }
  }

  expect_failures = [var.access]
}

run "v10_acl_open_access" {
  command = plan

  variables {
    access = { acl_name = "open-access" }
  }

  expect_failures = [var.access]
}

run "v10_acl_name_pattern" {
  command = plan

  variables {
    access = { acl_name = "Shared_ACL" }
  }

  expect_failures = [var.access]
}

run "v10_acl_name_too_long" {
  command = plan

  variables {
    access = { acl_name = join("", [for index in range(41) : "a"]) }
  }

  expect_failures = [var.access]
}

run "x5_existing_acl_holds_default_user" {
  command = plan

  variables {
    access = { acl_name = "legacy-open" }
  }

  override_data {
    target = data.aws_memorydb_acl.existing[0]
    values = {
      name       = "legacy-open"
      user_names = ["default"]
    }
  }

  expect_failures = [data.aws_memorydb_acl.existing]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: parameters, backup, maintenance (V11, V12, X9, X10)
# ---------------------------------------------------------------------------------------------------

run "parameters_empty_value" {
  command = plan

  variables {
    parameters = { "maxmemory-policy" = " " }
  }

  expect_failures = [var.parameters]
}

run "v11_retention_zero" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "v11_retention_too_long" {
  command = plan

  variables {
    backup = { retention_days = 36 }
  }

  expect_failures = [var.backup]
}

run "v11_window_malformed" {
  command = plan

  variables {
    backup = { window = "3:00-4:00" }
  }

  expect_failures = [var.backup]
}

run "v11_window_too_short" {
  command = plan

  variables {
    backup = { window = "03:00-03:30" }
  }

  expect_failures = [var.backup]
}

run "v11_final_equals_restore" {
  command = plan

  variables {
    backup = { final_snapshot_name = "app-dev-seed", restore_snapshot_name = "app-dev-seed" }
  }

  expect_failures = [var.backup]
}

run "v11_snapshot_name_invalid" {
  command = plan

  variables {
    backup = { final_snapshot_name = "Final_Snapshot" }
  }

  expect_failures = [var.backup]
}

run "v11_final_name_without_final_snapshot" {
  command = plan

  variables {
    backup = { final_snapshot = false, final_snapshot_name = "app-dev-cache-last" }
  }

  expect_failures = [var.backup]
}

run "x9_restore_tiering_mismatch" {
  command = plan

  variables {
    backup = { restore_snapshot_name = "app-dev-tiered-seed" }
  }

  override_data {
    target = data.aws_memorydb_snapshot.restore[0]
    values = {
      cluster_configuration = [
        {
          description              = "tiered seed"
          engine                   = "valkey"
          engine_version           = "7.3"
          maintenance_window       = "sun:05:00-sun:06:00"
          name                     = "app-dev-tiered"
          node_type                = "db.r6gd.xlarge"
          num_shards               = 1
          parameter_group_name     = "default.memorydb-valkey7"
          port                     = 6379
          snapshot_retention_limit = 7
          snapshot_window          = "03:00-04:00"
          subnet_group_name        = "app-dev-tiered"
          topic_arn                = ""
          vpc_id                   = "vpc-0123456789abcdef0"
        }
      ]
    }
  }

  expect_failures = [data.aws_memorydb_snapshot.restore]
}

run "x10_restore_snapshot_missing" {
  command = plan

  variables {
    backup = { restore_snapshot_name = "app-dev-missing" }
  }

  override_data {
    target = data.aws_memorydb_snapshot.restore[0]
    values = {
      cluster_configuration = []
    }
  }

  expect_failures = [data.aws_memorydb_snapshot.restore]
}

run "v12_maintenance_window_malformed" {
  command = plan

  variables {
    maintenance = { window = "Sun:05:00-Sun:06:00" }
  }

  expect_failures = [var.maintenance]
}

run "v12_maintenance_window_too_short" {
  command = plan

  variables {
    maintenance = { window = "sun:05:00-sun:05:30" }
  }

  expect_failures = [var.maintenance]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: notification topic (V13, X11)
# ---------------------------------------------------------------------------------------------------

run "v13_notification_not_sns" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sqs:us-east-1:111122223333:memorydb-events"
  }

  expect_failures = [var.notification_topic_arn]
}

run "v13_notification_fifo" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:memorydb-events.fifo"
  }

  expect_failures = [var.notification_topic_arn]
}

run "x11_notification_other_account" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:000000000000:memorydb-events"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "x11_notification_other_region" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:eu-west-1:111122223333:memorydb-events"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: network (V14)
# ---------------------------------------------------------------------------------------------------

run "v14_cidr_open_to_world" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { anywhere = "0.0.0.0/0" }
    }
  }

  expect_failures = [var.network]
}

run "v14_cidr_any_slash_zero" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { wide = "10.0.0.0/0" }
    }
  }

  expect_failures = [var.network]
}

run "v14_cidr_ipv6_rejected" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { v6 = "2001:db8::/32" }
    }
  }

  expect_failures = [var.network]
}

run "v14_bad_security_group_id" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0123456789abcdef0"
      subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_security_group_ids = { app = "app-clients" }
    }
  }

  expect_failures = [var.network]
}

run "v14_bad_additional_security_group_id" {
  command = plan

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      additional_security_group_ids = ["sg-xyz"]
    }
  }

  expect_failures = [var.network]
}

run "v14_bad_vpc_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-12"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "v14_empty_subnet_ids" {
  command = plan

  variables {
    ha = { multi_az = false }
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = []
    }
  }

  expect_failures = [var.network]
}

run "v14_bad_subnet_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "sn-1"]
    }
  }

  expect_failures = [var.network]
}

run "v14_ingress_sg_bad_key" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0123456789abcdef0"
      subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_security_group_ids = { "Api Clients" = "sg-0aaaaaaaaaaaaaaaa" }
    }
  }

  expect_failures = [var.network]
}

run "v14_ingress_cidr_bad_key" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { "-office" = "10.0.0.0/16" }
    }
  }

  expect_failures = [var.network]
}

run "v14_duplicate_subnets" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: alarms (V15)
# ---------------------------------------------------------------------------------------------------

run "v15_alarm_unknown_threshold_kind" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu = 80 } }
  }

  expect_failures = [var.alarms]
}

run "v15_alarm_unknown_disabled_kind" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["memory"] }
  }

  expect_failures = [var.alarms]
}

# The default topology has nodes 0001-001 and 0001-002 only.
run "v15_alarm_disabled_key_unknown_node" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["cpu_utilization_0001_003"] }
  }

  expect_failures = [var.alarms]
}

run "v15_alarm_threshold_key_unknown_node" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu_utilization_0002_001 = 80 } }
  }

  expect_failures = [var.alarms]
}

# Without replicas replication_lag creates no alarm, so a key threshold for it would do nothing.
run "v15_alarm_threshold_key_unavailable_kind" {
  command = plan

  variables {
    ha       = { multi_az = false }
    topology = { replicas_per_shard = 0 }
    alarms   = { create = true, thresholds = { replication_lag_0001_001 = 5 } }
  }

  expect_failures = [var.alarms]
}

# The multi-Region replication lag kind is not offered (per shard and Region pair, not per node).
run "v15_alarm_multi_region_kind_rejected" {
  command = plan

  variables {
    cluster      = { node_type = "db.r7g.xlarge" }
    multi_region = { cluster_name = "virxk-orders-global" }
    alarms       = { create = true, thresholds = { multi_region_replication_lag = 60000 } }
  }

  expect_failures = [var.alarms]
}

run "v15_alarm_bad_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "ops-alerts" }
  }

  expect_failures = [var.alarms]
}

run "v15_alarm_negative_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { evictions = -1 } }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: multi-Region (V16, X7)
# ---------------------------------------------------------------------------------------------------

run "v16_multi_region_name_invalid" {
  command = plan

  variables {
    cluster      = { node_type = "db.r7g.xlarge" }
    multi_region = { cluster_name = "Orders_Global" }
  }

  expect_failures = [var.multi_region]
}

run "x7_multi_region_t4g" {
  command = plan

  variables {
    multi_region = { cluster_name = "virxk-orders-global" }
  }

  expect_failures = [var.multi_region]
}

run "x7_multi_region_r7g_large" {
  command = plan

  variables {
    cluster      = { node_type = "db.r7g.large" }
    multi_region = { cluster_name = "virxk-orders-global" }
  }

  expect_failures = [var.multi_region]
}

run "x7_multi_region_engine_7_2" {
  command = plan

  variables {
    cluster      = { node_type = "db.r7g.xlarge", engine_version = "7.2" }
    multi_region = { cluster_name = "virxk-orders-global" }
  }

  expect_failures = [var.multi_region]
}

run "x7_multi_region_data_tiering" {
  command = plan

  variables {
    cluster      = { node_type = "db.r6gd.xlarge" }
    multi_region = { cluster_name = "virxk-orders-global" }
  }

  expect_failures = [var.multi_region]
}
