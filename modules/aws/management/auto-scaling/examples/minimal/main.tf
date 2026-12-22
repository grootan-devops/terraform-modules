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
  region = "eu-west-1"
}

# Registers an ECS service as a scalable target with no policies. In a real stack pass the
# service's ID by reference (for example "service/${aws_ecs_cluster.this.name}/${aws_ecs_service.this.name}")
# so the target is created after the service.
module "auto_scaling" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/auto-scaling?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "worker"

  target = {
    service_namespace  = "ecs"
    resource_id        = "service/orders-dev/worker"
    scalable_dimension = "ecs:service:DesiredCount"
    min_capacity       = 1
    max_capacity       = 4
  }
}

output "target_id" {
  value = module.auto_scaling.target_id
}
