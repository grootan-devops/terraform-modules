# Changelog: `storage/amplify`

Releases are tagged `aws/storage/amplify/v<semver>`.

## Unreleased

New module. Hosts a static website or single-page app with Amplify Hosting. Your CI/CD builds and uploads the files.

Changes since the first version of this module, which was never released:

- `branches` is now a map with settings for each branch, with `main` by default. Amplify never builds.
- `custom_rules` is now `redirects`, with status `302` by default. `domain_associations` is now `domains`, and its `sub_domains` is now
  `subdomains`, a map of prefix to branch.
- New: `custom_headers`, `cache_by_cookies` and `alarms`.
- There is no input for Git, builds, server-side rendering, tokens, passwords or webhooks.
- The outputs `name`, `default_domain`, `branch_arns` and `domain_association_arns` are removed. New: `branch_urls`, `dns_records`,
  `deploy_statements` and `alarm_arns`.
