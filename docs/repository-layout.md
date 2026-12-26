# Repository layout

Modules are grouped by provider and domain under `modules/`:

```text
terraform-modules/
├── .gitignore                          # Artifact exclusions
├── README.md                           # Documentation index
├── docs/
│   ├── module-standard/                # AWS module standard: rules, contracts, names, tags, checklist, module README
│   ├── ONEUPTIME.md                    # OneUptime architecture, monitoring baselines & catalog
│   ├── consumption.md                  # Calling modules and the rules for composing environments
│   ├── other-providers.md              # Naming bounds and capability tables beyond AWS
│   ├── provider-schema.md              # Deriving inputs and outputs from the schema
│   ├── aws-module-guide.md             # Which modules belong together, what to create once, services without a module
│   ├── repository-layout.md            # This layout
│   ├── terragrunt.md                   # The Terragrunt live-repository layout
│   └── testing.md                      # make verify, the gate, test levels and test shapes
├── aws-ai-skill/                       # Skill for AI tools: makes a project from "I am building this", and looks after it
├── blueprints/                         # Whole projects for common systems, and new.py, which makes a project from one
├── tests/                              # The gate, the catalog of contracts, and mock answers of AWS
└── modules/
    ├── aws/                            # AWS infrastructure modules. README.md lists all, catalog.json has their contracts
    │   ├── <group>/                    # Such as network, security, database. README.md says what each module does
    │   │   └── <module>/               # Some with one more level, such as database/rds/aurora
    │   └── organization/               # The AWS organization. A module itself, not a group
    └── oneuptime/                      # OneUptime monitors, on-call, status pages, workflows
        ├── <area>/                     # internal areas: alerts, incidents, monitors, oncall, status-pages, workflows
        └── workflows-templates/        # the teams-notification template
```

[Documentation index](../README.md#documentation)
