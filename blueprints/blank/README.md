# Blank blueprint

An empty start, for a system that no other blueprint fits. It has only what every project needs: a key for each layer, a topic for alarms, a state for
each layer, and values for every environment. **You add the modules that you need, and nothing else is there.**

```mermaid
flowchart LR
  subgraph data[data layer]
    key["security/kms"] --> topic["integration/sns: alarms"]
  end
  subgraph app[app layer]
    key2["security/kms"]
  end
  yours["your modules"] -.-> data
  yours -.-> app
```

## Start

1. Make the project with [`new.py`](../new.py), and set the values that it lists.
2. Add your modules: `layer` in the README of each one says where it belongs, and "Connects to" what it needs. Data goes into `stacks/data`, code into `stacks/app`.
3. Name the services that use a key in its `service_principals`: "Key policy" in the README of each module says which.
4. **It needs a private network?** Copy `stacks/network`, `layers/network.hcl` and the block `network` of each `env.hcl` from [`web-app`](../web-app/README.md).
   **It keeps passwords?** The same with `stacks/secrets`.
5. Check it: `python3 tests/verify_blueprints.py --project <folder>`.
6. `cd envs/dev/data && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. Then `cd ../app && terragrunt apply`.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl), [prod](envs/prod/env.hcl). That is `protect`, alarms and
how long logs stay. Add the sizes of your modules there: "Values by environment" in their READMEs has good ones.

## What costs money while nobody uses it

Two keys for each environment.

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
