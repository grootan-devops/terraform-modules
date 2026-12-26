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
├── blueprints/                         # Whole projects for common systems, for developers and AI tools. No programs, no tests
│   ├── new.py                          # Makes a project from one of them
│   ├── project/                        # What every project gets: root.hcl, rules for AI tools
│   └── <name>/                         # Such as web-app
│       ├── README.md                   # What it is for, the steps, what your programs get and must do
│       ├── project.hcl                 # What is the same in every environment
│       ├── envs/<environment>/env.hcl  # What differs: account, Region, sizes
│       ├── stacks/<layer>/             # Terraform: the modules of one layer, with a state of its own
│       └── layers/<layer>.hcl          # What a layer gets from the settings and from other layers
├── tests/                              # The gate, the catalog of contracts, and mock answers of AWS
│   └── blueprints/                     # Answers that only one blueprint needs, and the guide for a sandbox account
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
