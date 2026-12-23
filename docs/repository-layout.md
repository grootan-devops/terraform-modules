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
    │   ├── compute/                    # batch, ecs, eks, lambda
    │   ├── database/                   # dynamodb, elasticache/valkey, elasticache/serverless, rds/postgres, rds/proxy
    │   ├── integration/                # api-gateway, eventbridge, sqs, step-functions
    │   ├── network/                    # alb, cloudfront, transit-gateway, vpc, vpn, waf
    │   ├── observability/              # cloudwatch/alarm, cloudwatch/log-group, cloudwatch/dashboard
    │   ├── security/                   # cognito, detective, iam (account, group, identity-center, identity-provider, role, user), inspector, kms, organization, ram, secrets-manager, security-hub, verified-permissions
    │   └── storage/                    # amplify, efs, s3
    └── oneuptime/                      # OneUptime monitors, on-call, status pages, workflows
        ├── <area>/                     # internal areas: alerts, incidents, monitors, oncall, status-pages, workflows
        └── workflows-templates/        # the teams-notification template
```

[Documentation index](../README.md#documentation)
