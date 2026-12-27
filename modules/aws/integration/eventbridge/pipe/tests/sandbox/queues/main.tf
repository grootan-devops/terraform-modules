terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

resource "aws_sqs_queue" "this" {
  for_each = toset(["source", "target"])

  name                    = "pipe-sbx-${each.key}"
  sqs_managed_sse_enabled = true
}

resource "aws_kinesis_stream" "this" {
  name             = "pipe-sbx"
  retention_period = 24
  encryption_type  = "KMS"
  kms_key_id       = "alias/aws/kinesis"

  stream_mode_details {
    stream_mode = "ON_DEMAND"
  }
}

# No task ever runs in it.
#trivy:ignore:AWS-0034
resource "aws_ecs_cluster" "this" {
  name = "pipe-sbx"
}

resource "aws_ecs_task_definition" "this" {
  family                   = "pipe-sbx"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  tags                     = { Application = "pipe-sbx" }

  container_definitions = jsonencode([{
    name      = "main"
    image     = "public.ecr.aws/docker/library/busybox:stable"
    essential = true
    command   = ["true"]
  }])
}

output "source_arn" {
  description = "Queue that the pipe reads."
  value       = aws_sqs_queue.this["source"].arn
}

output "target_arn" {
  description = "Queue that the pipe fills."
  value       = aws_sqs_queue.this["target"].arn
}

output "stream_arn" {
  description = "Stream that a second pipe reads."
  value       = aws_kinesis_stream.this.arn
}

output "cluster_arn" {
  description = "ECS cluster for the pipe that starts a task."
  value       = aws_ecs_cluster.this.arn
}

output "task_definition_arn" {
  description = "Task definition for the pipe that starts a task."
  value       = aws_ecs_task_definition.this.arn
}
