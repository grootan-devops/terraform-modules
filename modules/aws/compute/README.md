# Compute modules

Where code runs. All of it belongs to the layer `app`.

| Module | Service | What it does |
| --- | --- | --- |
| [`lambda`](lambda/README.md) | Lambda | One function with role, logs, alias, event sources, layers, canary and linear releases, and a role for your pipeline |
| [`lambda-web`](lambda-web/README.md) | Lambda Web Functions | Web app or API in Node.js with an HTTPS address, releases and split traffic |
| [`lambda-microvm`](lambda-microvm/README.md) | Lambda MicroVMs | Image, roles and policy for an app that starts one small computer per user or job |
| [`ecs`](ecs/README.md) | ECS | Containers that always run: a cluster and all its apps in one call, with auto scaling and rolling, blue/green, canary or linear releases, on Fargate, managed or own servers |
| [`eks`](eks/README.md) | EKS | A private Kubernetes cluster with node groups, add-ons that each have their own rights, access for people, and rights for apps. Fargate and Argo CD as options |
| [`ecr`](ecr/README.md) | ECR | Many private and public container repositories, with defaults that each one can override, and a cache for other registries |
| [`ec2`](ec2/README.md) | EC2 | Servers: one that keeps its address and disks, or a group that scales and replaces its servers by itself. Login without SSH keys |
| [`batch`](batch/README.md) | Batch | Container jobs that start, work and end, on Fargate, EC2 or EKS, by schedule or event |

**One registry for all environments:** call `ecr` once, not in each environment. The image that was tested in uat is then the same one that
runs in prod. Other accounts read it through the rights that `ecr` gives them.

## Which one

| You need | Take |
| --- | --- |
| A web app or API that always answers fast | `ecs` |
| Code for an event, a queue or a small API | `lambda` |
| A whole web app without idle cost, in Node.js or Python | `lambda-web` |
| A job that ends, with your own code | `lambda` up to 15 minutes |
| A job that ends, in a container of yours or longer than 15 minutes | `batch`. It costs nothing while idle, and without `spot` every job runs to its end |
| Many short messages all day, in a container | `ecs` with `scaling.queue` |
| Kubernetes itself, because your tools need it | `eks` |
| A program that must run on a server | `ec2` |
| A small closed computer for each user or AI job | `lambda-microvm` |

**Processor:** `ecs` and `lambda` start with `arm64`, which costs less, and `batch` with `x86_64`. The image must be built for the one that you set:
`docker build --platform linux/arm64`. Set it in both when two modules run the same image.

## How they fit together

```mermaid
flowchart LR
  pipeline[Your CI/CD] -->|image| ecr
  ecr -->|repository_urls| run[ecs, batch, lambda]
  vpc[network/vpc] -->|subnet_ids| run
  sg[network/security-group] -->|id| run
  lb[network/load-balancer] -->|target_group_arns| ecs2[ecs, ec2]
  secrets[security/secrets-manager] -->|arn| run
  data["*_policy_json of databases, queues, buckets"] -->|inline_policies| run
  run --> logs[Logs, alarms]
```

**Order:** `ecr` and the first image, then network and data, then the module here. The image must be there before the first apply.

**Rights:** each module makes its own role. Give it what the other modules offer: every output that ends with `_policy_json` fits
`inline_policies`.
