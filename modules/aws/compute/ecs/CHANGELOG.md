# Changelog: `compute/ecs`

Releases are tagged `aws/compute/ecs/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Breaking rewrite of the partial module. Standard layout (no `main.tf`), `for_each` throughout,
  and the flat `kms_key_arn` input with the standard inline key check plus single-Region and
  Region checks.
- New model: cluster with FARGATE and FARGATE_SPOT capacity providers, and a `services` map. Each
  service owns its task definition, service, task and execution roles, security group and log
  group.
- Fargate only, awsvpc only, LINUX only. No launch type, EC2 or Windows.
- Secrets are ARNs only. Plain values in `environment` are rejected at plan time.
- Default-deny security group: inline rules, no default egress.
- Circuit breaker with rollback on every service. Old task-definition revisions are retained
  (`skip_destroy`).
- Alarms per service (CPU and memory), off by default.
- Deferred from the spec: scaling, blue/green and other deployment strategies, Service Connect,
  Cloud Map, VPC Lattice, managed EBS, ASG and Managed Instances capacity, cluster alarms,
  managed role policies, and sandbox tests. See README.
- Recreation: changing `name`, `application` or `environment` replaces the cluster and every service.
  Changing a service key replaces that service, its task family and roles. Changing a service's
  `desired_count` does not replace it.
