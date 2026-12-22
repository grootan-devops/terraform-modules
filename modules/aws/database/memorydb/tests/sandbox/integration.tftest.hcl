# Sandbox integration test. It creates real, billed resources (a KMS key, a VPC without NAT and a
# two-node MemoryDB cluster) and destroys them at the end. Run it only in a sandbox account:
#
#   TF_VAR_sandbox_role_arn='arn:aws:iam::<sandbox account>:role/<role that runs Terraform>' \
#     terraform test -test-directory=tests/sandbox
#
# The role ARN goes into the key policy as the only key user (README statement KP1), so a successful
# create shows that KP1 is enough and no MemoryDB service principal statement is needed (O3).
#
# A plain `terraform test` never runs this file.
#
# What a successful run confirms (spec open questions):
#   O3  the key policy statement KP1 (README) is enough for MemoryDB to create the cluster and its grant;
#   O6  AWS accepts engine_version 7.3 with parameter group family memorydb_valkey7 (asserted below);
#   O10 node names follow <cluster>-SSSS-NNN, which the alarm NodeId dimension assumes (asserted below).
# Checked by hand after the run, before release:
#   O10 in the CloudWatch console, the AWS/MemoryDB metrics of the cluster carry the dimensions
#       ClusterName and NodeId with the node name as value; if not, fix local.alarms before release;
#   O11 a TLS client in the VPC's default security group connects to `endpoint` on 6379 with an IAM
#       token for the reader user (needs memorydb:Connect from connect_policy_json), with the self rules;
#   the final snapshot <cluster name>-final exists after the teardown (delete it afterwards).

variable "sandbox_role_arn" {
  type = string
}

provider "aws" {
  region = "us-east-1"
}

# security/kms declares an aws.replica alias; no replica key is created here.
provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

variables {
  application = "sandbox"
  environment = "dev"
  name        = "memorydb"
}

run "kms" {
  module {
    source = "../../security/kms"
  }

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    name          = "memorydb-key"
    key_user_arns = { terraform = var.sandbox_role_arn }
  }
}

run "vpc" {
  module {
    source = "../../network/vpc"
  }

  variables {
    name        = "memorydb-vpc"
    kms_key_arn = run.kms.arn
    cidr_block  = "10.43.0.0/16"
    ha          = { multi_az = true, az_count = 2 }
    subnets = {
      private = { cidrs = ["10.43.0.0/24", "10.43.1.0/24"] }
    }
    nat = { mode = "none" }
  }
}

run "cluster" {
  variables {
    kms_key_arn = run.kms.arn
    network = {
      vpc_id                     = run.vpc.id
      subnet_ids                 = run.vpc.subnet_ids["private"]
      ingress_security_group_ids = { client = run.vpc.default_security_group_id }
    }
    access = {
      users = { reader = {} }
    }
  }

  assert {
    condition     = output.endpoint != null && output.port == 6379
    error_message = "The cluster must expose a configuration endpoint on 6379."
  }

  assert {
    condition     = aws_memorydb_cluster.this.tls_enabled == true && aws_memorydb_cluster.this.kms_key_arn == run.kms.arn
    error_message = "AWS must keep TLS on and encrypt the cluster with the caller's key (O3)."
  }

  assert {
    condition     = aws_memorydb_cluster.this.engine == "valkey" && aws_memorydb_cluster.this.engine_version == "7.3" && aws_memorydb_parameter_group.this.family == "memorydb_valkey7"
    error_message = "AWS must accept Valkey 7.3 with family memorydb_valkey7 (O6)."
  }

  assert {
    condition = alltrue([
      for node in ["0001-001", "0001-002"] :
      contains(flatten([for shard in aws_memorydb_cluster.this.shards : [for member in shard.nodes : member.name]]), "${output.name}-${node}")
    ])
    error_message = "Node names must follow <cluster>-SSSS-NNN, which the alarm NodeId dimension assumes (O10)."
  }

  assert {
    condition     = length(distinct(flatten([for shard in aws_memorydb_cluster.this.shards : [for member in shard.nodes : member.availability_zone]]))) == 2
    error_message = "The primary and the replica must sit in two Availability Zones (Multi-AZ)."
  }

  assert {
    condition     = aws_memorydb_user.this["reader"].authentication_mode[0].type == "iam" && aws_memorydb_cluster.this.acl_name == output.acl_name
    error_message = "The IAM user and the module ACL must be accepted and attached."
  }
}
