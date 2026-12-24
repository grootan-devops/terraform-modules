# Repository layout

Modules are grouped by provider and domain under `modules/`:

```text
terraform-modules/
├── .gitignore                          # Artifact exclusions
├── README.md                           # Documentation index
├── docs/
│   ├── AWS.md                          # AWS architecture, CIS baselines & module catalog
│   ├── module-standard/                # AWS module standard: rules, contracts, names, tags, checklist, module README
│   ├── ONEUPTIME.md                    # OneUptime architecture, monitoring baselines & catalog
│   ├── consumption.md                  # Calling modules and the rules for composing environments
│   ├── other-providers.md              # Naming bounds and capability tables beyond AWS
│   ├── provider-schema.md              # Deriving inputs and outputs from the schema
│   ├── repository-layout.md            # This layout
│   ├── terragrunt.md                   # The Terragrunt live-repository layout
│   ├── testing.md                      # make verify, the gate, test levels and test shapes
│   └── assets/                         # Architecture diagram template
└── modules/
    ├── aws/                            # AWS infrastructure modules
    │   ├── account-settings/           # api-gateway, cloudwatch, ec2, iam, s3, ses, sns, ssm
    │   ├── ai/                         # bedrock, bedrock-agentcore
    │   ├── analytics/                  # athena, firehose, glue, kinesis, lake-formation, opensearch, redshift
    │   ├── compute/                    # auto-scaling, batch, ec2, ecr, ecs, eks, lambda
    │   ├── database/                   # dax, documentdb, dsql, dynamodb, elasticache, keyspaces, memorydb, neptune, rds
    │   ├── hosting/                    # amplify
    │   ├── integration/                # api-gateway, appsync, eventbridge, ses, sns, sqs, step-functions
    │   ├── management/                 # appconfig, license-manager, resource-explorer, resource-group
    │   ├── network/                    # vpc, load balancers, cloudfront, route53, transit-gateway, vpn, waf and more
    │   ├── observability/              # cloudwatch, resilience-hub
    │   ├── organization/               # the AWS organization. A module itself, not a group
    │   ├── security/                   # iam, kms, secrets-manager, ssm, cloudtrail, config, guardduty and more
    │   └── storage/                    # backup, efs, s3 (standard, table, vector)
    └── oneuptime/                      # OneUptime monitors, on-call, status pages, workflows
        ├── <area>/                     # internal areas: alerts, incidents, monitors, oncall, status-pages, workflows
        └── workflows-templates/        # the teams-notification template
```

[Documentation index](../README.md#documentation)
