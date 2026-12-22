# Sandbox integration test. Creates a real EKS control plane, its role, log group, security group,
# access entries, a backup vault and plan, and alarms. They cost money while they exist. Run only in
# a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_vpc_id=<vpc-...>' \
#     -var 'sandbox_subnet_ids=["<subnet in AZ a>","<subnet in AZ b>"]' \
#     -var 'sandbox_admin_role_arn=<arn of the IAM role that gets cluster admin>' \
#     -var 'sandbox_kubernetes_version=<a version in EKS standard support, for example 1.33>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites: the key is created beforehand with security/kms in sandbox_region with K1 to K3 from
# the module README and the backup vault statement of the storage/backup README; the VPC has DNS
# support and DNS hostnames on; the subnets are in two AZs with at least 16 free IPs each; the AWS
# Deletion protection is off in every run so the test can
# destroy the cluster. Delete any recovery point you create by hand before teardown, or the vault
# cannot be destroyed.
#
# Facts the README leaves open. Terraform asserts what it can see; the rest are CLI checks to run
# while the cluster of a run exists (between runs, with -verbose, or by pausing the test):
#   O4   Secrets encryption: create a Secret with kubectl and read it back; it succeeds with only the
#        grant EKS creates (aws kms list-grants --key-id <key> shows the EKS grant).
#   O5   Control-plane log delivery: aws logs describe-log-streams --log-group-name
#        /aws/eks/ekssbx-dev-itest/cluster shows streams for every log type within 15 minutes.
#   O6   Alarm dimension: aws cloudwatch list-metrics --namespace AWS/EKS
#        --dimensions Name=ClusterName,Value=ekssbx-dev-itest lists the alarm metrics.
#   B1   AWS Backup of the cluster: aws backup start-backup-job --backup-vault-name ekssbx-dev-itest
#        --resource-arn <cluster arn> --iam-role-arn <arn of role ekssbx-dev-itest-backup>; the job
#        ends COMPLETED, the composite recovery point and its cluster-state child are encrypted with
#        the key, and aws eks list-access-entries --cluster-name ekssbx-dev-itest shows the entry
#        AWS Backup created. Restore the child to a new cluster, then delete the recovery points.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "ekssbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  kubernetes = {
    version = var.sandbox_kubernetes_version
  }
  network = {
    vpc_id     = var.sandbox_vpc_id
    subnet_ids = var.sandbox_subnet_ids
  }
  access = {
    entries = {
      platform_admin = {
        principal_arn = var.sandbox_admin_role_arn
        policies = {
          cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
        }
      }
    }
  }
  protection = {
    deletion_protection = false
  }
}

# Private endpoint, secrets encryption with the key, STANDARD support, all log types, backup on.
run "cluster_default" {
  assert {
    condition     = aws_eks_cluster.this.status == "ACTIVE" && output.name == "ekssbx-dev-itest"
    error_message = "The cluster is ACTIVE with the rendered name."
  }

  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn && aws_eks_cluster.this.access_config[0].authentication_mode == "API"
    error_message = "Secrets are encrypted with the key and the authentication mode is API."
  }

  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD" && !aws_eks_cluster.this.vpc_config[0].endpoint_public_access
    error_message = "Standard support only and no public endpoint."
  }

  assert {
    condition     = output.log_group_name == "/aws/eks/ekssbx-dev-itest/cluster" && length(aws_eks_cluster.this.enabled_cluster_log_types) == 5
    error_message = "All five log types go to the module's log group."
  }

  assert {
    condition     = output.backup_plan_arn != null && output.backup_vault_arn != null && module.backup[0].kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The backup plan and the vault encrypted with the key exist."
  }
}

# Alarms on every key (O6 is checked with list-metrics above).
run "alarms" {
  variables {
    alarms = { create = true }
  }

  assert {
    condition     = length(output.alarm_arns) == 5
    error_message = "Five alarms exist."
  }
}

# Backup off removes the vault and plan; the cluster stays.
run "backup_off" {
  variables {
    backup = { create = false }
  }

  assert {
    condition     = output.backup_plan_arn == null && output.backup_vault_arn == null && aws_eks_cluster.this.status == "ACTIVE"
    error_message = "backup.create = false destroys the vault and plan and keeps the cluster."
  }
}
