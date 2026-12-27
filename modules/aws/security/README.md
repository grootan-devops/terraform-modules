# Security modules

Keys, secrets, identities, and the services that watch an account. They fall into two kinds that must not be mixed:

| Kind | Modules | Where they live |
| --- | --- | --- |
| **For a project** | `kms`, `secrets-manager`, `ssm/parameter-store`, `iam/role`, `acm`, `cognito`, `verified-permissions` | In the layers of each environment, next to what they protect |
| **For an account or organization** | `guardduty`, `config`, `cloudtrail`, `security-hub`, `inspector`, `macie`, `detective`, `security-lake`, `iam/identity-center`, `iam/identity-provider`, `iam/user`, `iam/group`, `ram`, `ssm/patching`, `ssm/node-management` | Layer `account`: once for each account and Region, by the platform team |

**The services of an account know no dev or prod.** They watch everything in the account. To treat an environment in another way, give it
its own account. In a shared account only parts can be left out, such as resource types in `config`.

## Which module

| You need | Module |
| --- | --- |
| Encryption for anything | [`kms`](kms/README.md): one key for each app, environment and layer with data |
| A password, API key or login | [`secrets-manager`](secrets-manager/README.md), with a value that Terraform never sees |
| Plain settings, or cheap secrets | [`ssm/parameter-store`](ssm/parameter-store/README.md) |
| Rights for a function, container or service | [`iam/role`](iam/role/README.md). Most compute modules make their own |
| HTTPS, also for servers outside AWS that renew by ACME | [`acm`](acm/README.md) |
| Login for the users of your app, and what they may do | [`cognito`](cognito/README.md), [`verified-permissions`](verified-permissions/README.md) |
| Access to accounts for people, or for pipelines without keys | [`iam/identity-center`](iam/identity-center/README.md), [`iam/identity-provider`](iam/identity-provider/README.md) |
| A login or group inside one account, only where identity center cannot be used | [`iam/user`](iam/user/README.md), [`iam/group`](iam/group/README.md) |
| To know who did what | [`cloudtrail`](cloudtrail/README.md) |
| To find attacks, weak spots and personal data | [`guardduty`](guardduty/README.md), [`inspector`](inspector/README.md), [`macie`](macie/README.md), [`detective`](detective/README.md) |
| To check rules, and see all findings in one place | [`config`](config/README.md), [`security-hub`](security-hub/README.md), [`security-lake`](security-lake/README.md) |
| To share a resource with another account | [`ram`](ram/README.md) |
| Servers without SSH and with patches | [`ssm/node-management`](ssm/node-management/README.md), [`ssm/patching`](ssm/patching/README.md) |

## How they fit together

```mermaid
flowchart LR
  kms -->|arn| sm[secrets-manager]
  kms -->|arn| data[database/*, storage/*, integration/*]
  sm -->|arn| db[database/rds/aurora]
  sm -->|arn| ecs[compute/ecs]
  policies["*_policy_json of other modules"] --> role[iam/role]
  idp[iam/identity-provider] -->|arn| role
  acm -->|arn| lb[network/load-balancer, network/cloudfront]
  subgraph account[Once for each account]
    guardduty --> hub[security-hub]
    inspector --> hub
    config --> hub
    macie --> hub
  end
```

**Order in a project:** `kms`, then secrets, then a person stores the values, then what reads them.

## Rules for every environment

- The same in all of them: encryption with your own key, TLS, least rights, no secret in code, plan or state.
- **Never one key, secret or role for two environments.** A leak in dev must not open prod.
- What differs: how long a deleted key or secret can come back, and alarms.
