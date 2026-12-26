# Management modules

Settings of apps, and an overview of resources and licenses.

| Module | Service | What it does |
| --- | --- | --- |
| [`appconfig`](appconfig/README.md) | AppConfig | Feature flags and settings that apps read while they run, rolled out step by step and taken back by alarms |
| [`resource-explorer`](resource-explorer/README.md) | Resource Explorer | **Finds** resources by name, type or tag, in all Regions or accounts |
| [`resource-group`](resource-group/README.md) | Resource Groups | A **named list** of resources, by tags, for Systems Manager and others. Not like in Azure |
| [`license-manager`](license-manager/README.md) | License Manager | Counts the licenses that you own, and shares licenses of AWS Marketplace |

None of them is needed to run an app. `appconfig` belongs to an app and its environments. `license-manager` and `resource-explorer` belong to
the account or organization, and `resource-group` is only a view.
