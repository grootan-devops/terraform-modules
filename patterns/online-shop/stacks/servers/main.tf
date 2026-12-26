data "aws_region" "current" {}

locals {
  region    = data.aws_region.current.region
  base_name = "${var.application}-${var.environment}"

  # The label program belongs to the warehouse. Without one nothing is made here but the key.
  create = var.connect_warehouse && var.warehouse != null

  # Only our own server has this tag. The servers of Kubernetes must not be patched and restarted like this.
  care = { Care = "${local.base_name}-servers" }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "servers"
  deletion_window_in_days = var.protect ? 30 : 7
}

module "labels" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"
  count  = local.create ? 1 : 0

  application        = var.application
  environment        = var.environment
  name               = "labels"
  tags               = local.care
  instance_type      = var.label_server_type
  security_group_ids = [var.security_group_ids["servers"]]
  kms_key_arn        = module.key.arn
  single             = { subnet_id = var.subnet_ids["app"][0], termination_protection = var.protect }
  backup             = var.backup

  user_data = templatefile("${path.module}/start.sh", {
    file_system  = var.labels.id
    access_point = var.labels.access_point_id
    bucket       = var.files_bucket.name
    region       = local.region
    port         = var.label_port
  })

  inline_policies = {
    program = jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Effect = "Allow", Action = ["s3:GetObject"], Resource = ["${var.files_bucket.arn}/code/servers/*"] },
        { Effect = "Allow", Action = ["kms:Decrypt"], Resource = [var.data_key_arn], Condition = { StringEquals = { "kms:ViaService" = "s3.${local.region}.amazonaws.com" } } },
      ]
    })
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { state = { sns_topic_arn = var.alarm_topic_arn, events = ["terminated"] } }
}

module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }
  count     = local.create ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = "labels"
  type          = "private"
  domain_name   = var.internal_zone.name
  existing_zone = { id = var.internal_zone.id }

  records = {
    labels = { description = "The label program, for the pods", name = "labels", type = "A", values = [module.labels[0].private_ip] }
  }
}

module "patching" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/patching?ref=<version>"
  count  = local.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "servers"

  patching = {
    targets          = { tags = { for name, value in local.care : name => [value] } }
    install_schedule = var.patch_schedule
  }
  patch_baselines = {
    linux = {
      operating_system = "AMAZON_LINUX_2023"
      description      = "Security patches after a week."
      rules            = [{ filters = { CLASSIFICATION = ["Security"], SEVERITY = ["Critical", "Important"] }, approve_after_days = 7 }]
    }
  }

  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "care" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"
  count  = local.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "servers"
  kms_key_arn = module.key.arn

  documents = {
    restart-labels = {
      content = yamlencode({
        schemaVersion = "2.2"
        description   = "Start the label program again. It then takes its newest version from the bucket."
        mainSteps     = [{ action = "aws:runShellScript", name = "restart", inputs = { runCommand = ["systemctl restart labels"] } }]
      })
    }
  }

  associations = {
    agent = {
      document = "AWS-UpdateSSMAgent"
      targets  = { tags = { for name, value in local.care : name => [value] } }
      schedule = "rate(14 days)"
    }
    restart-labels = {
      document = "restart-labels"
      targets  = { tags = { for name, value in local.care : name => [value] } }
      schedule = var.label_restart_schedule
      run_now  = false
    }
  }

  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}
