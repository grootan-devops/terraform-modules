terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Placeholder ARNs. The key comes from security/kms, the roles are created by the stack, and the
# model artifact and image come from the ML platform's buckets and ECR repositories.
module "sagemaker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ml/sagemaker-ai?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  network = {
    vpc_id             = "vpc-0a1b2c3d4e5f60708"
    subnet_ids         = ["subnet-0a1b2c3d", "subnet-1a2b3c4d"]
    security_group_ids = ["sg-0a1b2c3d"]
  }

  domain = {
    create             = true
    auth_mode          = "IAM"
    execution_role_arn = "arn:aws:iam::111122223333:role/sagemaker-domain"
  }

  endpoint = {
    create                   = true
    execution_role_arn       = "arn:aws:iam::111122223333:role/sagemaker-endpoint"
    instance_type            = "ml.m5.xlarge"
    instance_count           = 2
    enable_network_isolation = true
    model = {
      image_uri      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/recs-inference:1.4.0"
      model_data_url = "s3://shop-prod-models/recs/model.tar.gz"
      environment = {
        LOG_LEVEL = "info"
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
  }

  tags = {
    Team = "data-platform"
  }
}

output "endpoint_name" {
  value = module.sagemaker.endpoint_name
}
