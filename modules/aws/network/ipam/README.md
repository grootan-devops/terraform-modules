# AWS IPAM Module

One address plan for all accounts and Regions, with Amazon VPC IP Address Manager (IPAM). You write the ranges by hand, as a tree of pools.
IPAM records which network uses which range, and refuses a range that somebody already has.

With only the required inputs you get an IPAM on the **free** plan, in one Region. It costs nothing and shows every public IPv4 address that
you pay for. **An address plan for private IPv4 needs `tier = "advanced"`, which is paid.** See [Plans](#plans).

### Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph management[Management account]
    admin[aws_vpc_ipam_organization_admin_account.this]
  end
  subgraph network[Network account]
    ipam[aws_vpc_ipam.this] -->|ipam_scope_id| top["aws_vpc_ipam_pool.top[label]"]
    top -->|source_ipam_pool_id| second["aws_vpc_ipam_pool.second[label]"]
    second -->|source_ipam_pool_id| third["aws_vpc_ipam_pool.third[label]"]
    top --> reserved["aws_vpc_ipam_pool_cidr_allocation.this[label]"]
    ram[security/ram]
    ipam -->|metrics| alarms[alarms]
  end
  subgraph workload[Workload account]
    vpc[network/vpc]
  end
  subgraph outside[Account outside the organization]
    discovery[aws_vpc_ipam_resource_discovery.this]
  end
  admin -->|delegated_admin_account_id| ipam
  third -->|pool_arns| ram
  ram -->|ipam.pool_id| vpc
  discovery -->|resource_discovery_ids| ipam
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpc_ipam.this[0]` | By default | `enabled`, `tier`, `description`, `operating_regions`, `metered_account`, `allow_private_ipv6_gua` |
| `aws_vpc_ipam_scope.this["<label>"]` | One per entry | `scopes` |
| `aws_vpc_ipam_pool.top`, `.second` and `.third["<label>"]` | One per entry, by its level in the tree | `pools` |
| `aws_vpc_ipam_pool_cidr.top`, `.second` and `.third["<label>/<range>"]` | One per range | `pools[*].cidrs`, `.amazon_netmask_length` |
| `aws_vpc_ipam_pool_cidr_allocation.this["<label>"]` | One per entry | `reservations` |
| `aws_vpc_ipam_organization_admin_account.this[0]` | When asked | `delegated_admin_account_id` |
| `aws_vpc_ipam_resource_discovery.this[0]` | When asked | `resource_discovery` |
| `aws_vpc_ipam_resource_discovery_association.this["<label>"]` | One per entry | `resource_discovery_ids` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm)) | When asked | `alarms` |

IPAM works for a whole account and organization. AWS allows one IPAM for each Region, and one is enough: it manages all `operating_regions`.

#### Plans

`tier` chooses the plan. The module always sends it, because the provider takes the paid one when it is left out.

| Feature | Input | `free` | `advanced` |
| --- | --- | --- | --- |
| Public IP insights: every public IPv4 address, in all accounts and `operating_regions` | None | Yes | Yes |
| Pools with IPv6 addresses from Amazon, or your own public ranges | `pools` with `scope = "public"` | Yes | Yes |
| Private IPv6 pools | `pools` with `address_family = "ipv6"` | Yes | Yes |
| **Private IPv4 pools and reservations** | `pools`, `reservations` | Fails at plan | Yes |
| Pools in another Region than the home Region | `pools[*].locale` | Fails at plan | Yes |
| More private scopes | `scopes` | Fails at plan | Yes |
| **Sharing pools with other accounts** | `security/ram` | No | Yes |
| Accounts outside the organization | `resource_discovery_ids` | Fails at plan | Yes |
| Each account pays for its own addresses | `metered_account` | Fails at plan | Yes |
| Overlap, rule and subnet alarms | `alarms` | Not created | Yes |
| History of each IP address | None | No | Yes |

**`free` is worth it only for Public IP insights.** For an address plan of private networks, take `advanced`.

**What `advanced` costs.** Each active IP address, for each hour. The price is on the
[pricing page](https://aws.amazon.com/vpc/pricing/), tab IPAM.

- An active address is on a network interface that is attached to something. A prefix on an interface counts as one.
- **IPAM counts all active addresses in every account that it watches, not only those from a pool.** This includes networks that are not in the plan.
- Container platforms that give each pod an address count quickly.
- IPAM does not manage accounts in excluded OUs, such as sandboxes: see [What this module cannot set](#what-this-module-cannot-set). AWS does not say
  that this lowers the price, so look at the bill. Marking a network as ignored does not save money.
- To know the price before you change, run `free` first and look at the metric `TotalActiveIpCount` in `AWS/IPAM`.

**Up:** set `tier = "advanced"`. It is an in-place change.

**Back, in two applies:** first remove private IPv4 pools, pools of other Regions, `scopes`, `reservations`, `resource_discovery_ids`,
`metered_account` and the scope alarms, and stop sharing. Then set `tier = "free"`. In one apply, Terraform does not promise the order, and AWS refuses the
change while a pool is left. You lose the plan and the address history. The networks keep running with their ranges.

#### Choosing inputs

| You need | Use |
| --- | --- |
| To see all public addresses, free | Only the required inputs, and `operating_regions` |
| An address plan in one account | `tier = "advanced"`, `pools` |
| The same for an organization | First [name the network account](#organization). Then share the pools with `security/ram` |
| A range that no network in AWS may take, such as a data centre | `reservations` |
| Networks that already exist in the plan | `allocation_rules = { auto_import = true }` |
| Only networks with a certain tag in a pool | `allocation_rules = { required_tags = { Environment = "prod" } }` |
| The same addresses twice, in networks that are never connected | `scopes` |
| Accounts of another organization | `resource_discovery` there, `resource_discovery_ids` here |

Every field of a pool:

| Field of `pools` | Meaning |
| --- | --- |
| `parent` | Label of the pool above. Leave it out for a top pool. At most three levels, such as company, Region, environment |
| `cidrs` | The ranges, by hand. Below a parent they must be inside its ranges |
| `locale` | The Region whose networks may use the pool. Pools below take it over. **A VPC uses a pool with the `locale` of its Region**, so set one on every pool with networks |
| `description` | Text for the console |
| `scope` | Top pool only: `private` (default), `public`, or a label of `scopes` |
| `address_family` | Top pool only: `ipv4` (default) or `ipv6` |
| `amazon_netmask_length` | Top pool only, `scope = "public"`: Amazon gives a range of this size. `ipv6`: 40 to 52. `ipv4`: 28 to 30, and each address costs money |
| `publicly_advertisable` | Top pool only: your own public IPv6 range may be announced on the internet |
| `allocation_rules.min_netmask_length` | Largest network that may use the pool. 16 means not larger than /16 |
| `allocation_rules.max_netmask_length` | Smallest network. 24 means not smaller than /24 |
| `allocation_rules.default_netmask_length` | Size when a network asks without a range. `network/vpc` always writes its range |
| `allocation_rules.required_tags` | A network without these tags is refused |
| `allocation_rules.auto_import` | IPAM takes existing networks inside the range into the pool |

**Rules of a pool are not taken over by the pools below it.** Put them where the networks are.

The whole tree is checked at plan: a range outside its parent, two ranges that overlap, a reservation on top of a pool, a wrong Region. All
problems come in one message.

#### Use a pool in a network

```hcl
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  cidr_block = "10.16.0.0/20"
  ipam       = { pool_id = "ipam-pool-0123456789abcdef0" }
}
```

You write the range, and AWS takes exactly this one out of the pool. If somebody has it already, or it breaks a rule of the pool, AWS refuses the VPC.
AWS shows this combination of `--cidr-block` and `--ipv4-ipam-pool-id` in its
[tutorial](https://docs.aws.amazon.com/vpc/latest/ipam/tutorials-create-vpc-ipam.html), and the provider accepts both arguments together.

**A VPC without `ipam` is not stopped.** IPAM sees it a little later and shows the overlap. To force everybody to use a pool, add this policy to
the `organization` module:

```hcl
policies = {
  vpc-from-ipam = {
    ous = ["workloads"]
    statements = {
      DenyVpcWithoutPool = {
        actions    = ["ec2:CreateVpc", "ec2:AssociateVpcCidrBlock"]
        resources  = ["arn:aws:ec2:*:*:vpc/*"]
        conditions = [{ test = "Null", variable = "ec2:Ipv4IpamPoolId", values = ["true"] }]
      }
    }
  }
}
```

#### Organization

| Step | Account | Do |
| --- | --- | --- |
| 1 | Management | Add `"ipam.amazonaws.com"` to `trusted_services` of the `organization` module. That module owns the whole list and would switch it off again |
| 2 | Management | This module with `enabled = false` and `delegated_admin_account_id` |
| 3 | Management | `security/ram` with `enable_organization_sharing = true` |
| 4 | Network | This module with `tier = "advanced"` and the pools |
| 5 | Network | `security/ram` with `pool_arns`, in the home Region of the IPAM, also for pools of other Regions |
| 6 | Workload | `network/vpc` with `ipam = { pool_id }` |

- **Do not use `delegated_administrators` of the `organization` module for IPAM.** It does not create the role that IPAM needs in the accounts, and IPAM would
  see nothing. Step 2 creates it.
- The network account cannot be the management account.
- Best keep each account in its own stack. The example has them in one file, so it needs `depends_on` for the order. When a module that `depends_on` names
  changes, Terraform reads the data of the waiting module later and can show more changes than there are.

**Accounts outside the organization.** The other side calls this module with `enabled = false` and `resource_discovery = {}`, in the home Region of your
IPAM, and shares `resource_discovery_arn` with `security/ram` and `allow_outside_organization = true`. You accept it with `accept_shares`, and add the ID to
`resource_discovery_ids`. If the account is the IPAM administrator of its organization, you see all of its accounts. You pay for these addresses.
The complete example has every step.

#### Public addresses

| You want | How |
| --- | --- |
| IPv6 for networks, from Amazon | A pool with `scope = "public"`, `address_family = "ipv6"`, `locale` and `amazon_netmask_length = 52`. By default AWS allows one range for each pool, of /52 |
| Elastic IPs in a row, from Amazon | The same with `ipv4` and `amazon_netmask_length = 28`. **You pay for every address of the range**, also for unused ones |
| Your own public range (BYOIP) | Two steps, see below |

For your own range AWS needs a signed proof and takes up to a week, longer than Terraform waits. So create the top pool here without `cidrs`, and add the
range once by hand:

```bash
aws ec2 provision-ipam-pool-cidr --ipam-pool-id <pool> --cidr <range> --cidr-authorization-context Message="<message>",Signature="<signature>"
```

When it is `provisioned`, add pools below it with `parent`, `locale` and `cidrs`.
[AWS explains the proof](https://docs.aws.amazon.com/vpc/latest/ipam/tutorials-byoip-ipam.html).

#### Alarms

Off by default. They run on the metrics in `AWS/IPAM`, in the home Region.

| Key | Fires when | Default threshold |
| --- | --- | --- |
| `<scope>_overlaps` | Networks in the scope use the same addresses | 1 |
| `<scope>_noncompliant` | A network breaks the rules of its pool | 1 |
| `<scope>_subnet_usage` | The fullest subnet of the scope uses this share of its addresses | 0.8, so 80% |
| `<pool>_space_low` | Only this much of the pool is free, in percent | 20. None for a pool with pools below it |
| `unused_public_ips` | One Region has this many Elastic IPs that nothing uses | None, set it |

- `<scope>` is `private` or a label of `scopes`. The scope alarms need `tier = "advanced"`.
- **Default VPCs all use 172.31.0.0/16.** They overlap in every account and Region, and `private_overlaps` fires at once. Delete them first, or mark them as
  ignored in the IPAM console.
- A pool that is fully divided into pools below it has no free space, and that is normal. So such a pool has this alarm only
  with a threshold of yours.
- AWS describes the free space as a percentage and the subnet usage as used addresses divided by all addresses, so the
  defaults are 20 and 0.8. If AWS used the other scale, the alarm would fire at once, and you would write 0.2 or 80.
- AWS publishes subnet usage only for the 50 fullest, the 50 emptiest and 50 more subnets. The fullest are always there.
- IPAM has no EventBridge events of its own, as far as the AWS docs say, so there is no `alerts` input.
- The topic and its KMS key must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example).

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One IPAM manages all accounts of an organization. The management account names the network account with `delegated_admin_account_id`; run the IPAM call there: `providers = { aws = aws.<alias> }`. In a single account, call it directly |
| Use it from another account | Share `pool_arns` with `security/ram`. The other account sets `ipam = { pool_id }` in `network/vpc`. Needs `tier = "advanced"` and an organization |
| Create it in another Region | Not needed: one IPAM serves all `operating_regions`, and `pools[*].locale` sets the Region of a pool. The Region of the provider is the home Region and cannot be changed later |
| Copy it to other Regions | Not needed: AWS copies a pool to its `locale`. There it keeps working when the home Region is down |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_vpc_ipam` | `description`, `tier`, `metered_account` | The same names |
| | `enable_private_gua` | `allow_private_ipv6_gua` |
| | `operating_regions` | `operating_regions` |
| | `cascade` | Not an input: Terraform removes the ranges before the IPAM, so it never helps. See [Destroy](#destroy) |
| `aws_vpc_ipam_scope` | `ipam_id`, `description` | `scopes` |
| `aws_vpc_ipam_pool` | `source_ipam_pool_id` | `pools[*].parent` |
| | `ipam_scope_id`, `address_family`, `locale`, `description`, `publicly_advertisable` | `pools[*]` |
| | `allocation_*`, `auto_import` | `pools[*].allocation_rules` |
| | `public_ip_source` | `amazon` with `amazon_netmask_length` |
| | `aws_service` | `ec2` for a public pool with a `locale` |
| | `cascade` | Not an input, as above |
| | `source_resource` | Not an input: it divides a VPC into subnets, and `network/vpc` takes subnet ranges by hand |
| `aws_vpc_ipam_pool_cidr` | `cidr`, `netmask_length` | `pools[*].cidrs`, `.amazon_netmask_length` |
| | `cidr_authorization_context` | Not an input: see [Public addresses](#public-addresses) |
| `aws_vpc_ipam_pool_cidr_allocation` | `ipam_pool_id`, `cidr`, `description` | `reservations` |
| | `region` | Taken from the `locale` of the pool: AWS wants the call there |
| | `netmask_length`, `disallowed_cidrs` | Not an input: a reservation is a range that you know |
| `aws_vpc_ipam_organization_admin_account` | `delegated_admin_account_id` | `delegated_admin_account_id` |
| `aws_vpc_ipam_resource_discovery` | `description`, `operating_regions` | The same names |
| | `organizational_unit_exclusion` | `resource_discovery.excluded_organizational_units` |
| `aws_vpc_ipam_resource_discovery_association` | `ipam_id`, `ipam_resource_discovery_id` | `resource_discovery_ids` |
| All | `tags` | `tags`, plus the governance tags |
| All others | `region` | Not an input: the provider sets the home Region |

`aws_vpc_ipam_preview_next_cidr` is not used: its answer changes after each network, and a network that takes it would be replaced.

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Organizational unit exclusions of the IPAM's own discovery | `aws ec2 modify-ipam-resource-discovery --ipam-resource-discovery-id <id> --add-organizational-unit-exclusions OrganizationsEntityPath=<path>` | Exclude sandboxes that need no plan |
| Ignore a network, or move it to another scope | IPAM console, Resources | For default VPCs that must stay |
| IPAM policies: services take public addresses only from your pools | Console or `aws ec2 create-ipam-policy` | |
| Prefix list resolver: a prefix list that follows a pool | Console | Write the ranges by hand |
| Proof of a public range with a DNS record | `aws ec2 provision-ipam-pool-cidr --verification-method dns-token` | |
| Infoblox as the owner of a scope, own AS numbers, delegated RPKI | Console | |

#### What Terraform does not show

- Which networks use a pool: IPAM console, Resources.
- Pools, ranges and allocations that somebody added by hand. They block a destroy.

### Security & Compliance Guardrails

- **No overlap by accident.** The plan stops ranges that overlap, and AWS refuses a range that is in use.
- **Private by default.** Pools are in the private scope, and nothing is shared. Sharing is a call of `security/ram`, with named accounts.
- **The paid plan is always written in your code.** An input that needs it fails on the free one.
- IPAM watches networks with the AWS role `AWSServiceRoleForIPAM`. AWS creates it in every account. The module creates no role and no policy.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. It refuses to delete a range or pool that a network uses. The module never sets `cascade`. |
| Backup | Not supported by AWS. The plan is in your code; the address history is lost with the IPAM. |
| KMS encryption | Not applicable: IPAM takes no key, so there is no `encryption` input. |
| Encryption in transit | All calls to AWS use HTTPS. |
| Logs | IPAM writes no log. CloudTrail records the calls, and `advanced` keeps an address history. |
| Alarms | Offered, off by default. See [Alarms](#alarms). |
| IAM | No role of the module. AWS creates the service-linked role. |
| Public access | None. Public pools only with `scope = "public"`. |
| High availability | IPAM is Regional. A pool with a `locale` keeps working there when the home Region is down. |
| Secrets | None. |
| Cost | Free by default. `advanced` costs money for each active address. See [Plans](#plans). |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of the resources was deprecated in the provider schema, and
IPAM was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

The free plan: Public IP insights for this account and Region.

```hcl
module "ipam" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam"
}
```

An address plan in a single account:

```hcl
module "ipam" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam"
  tier        = "advanced"

  pools = {
    private = { cidrs = ["10.0.0.0/8"] }
    prod    = { parent = "private", locale = "us-east-1", cidrs = ["10.0.0.0/12"] }
    dev     = { parent = "private", locale = "us-east-1", cidrs = ["10.16.0.0/12"] }
  }

  reservations = {
    office = { pool = "private", cidr = "10.200.0.0/16" }
  }
}
```

### Complete Production Example

Every input, for an organization. All IDs are placeholders.

1. The management account names the network account and allows sharing.
2. A partner organization lets us see its networks.
3. The network account runs IPAM with all pools, and gets alarms.
4. It shares one pool with a workload account.
5. The workload account creates a VPC with a range out of that pool.

Not possible in one call: `delegated_admin_account_id` or `resource_discovery` together with an IPAM.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "management"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::123456789012:role/terraform"
  }
}

provider "aws" {
  alias  = "workload"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::999988887777:role/terraform"
  }
}

locals {
  network_account   = "111122223333"
  workload_account  = "444455556666"
  operating_regions = ["us-east-1", "eu-west-1"]
}

module "ipam_admin" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"
  providers = { aws = aws.management }

  application = "platform"
  environment = "prod"
  name        = "ipam"

  enabled                    = false
  delegated_admin_account_id = local.network_account
}

module "ram_organization" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.management }

  application = "platform"
  environment = "prod"
  name        = "shares"

  enable_organization_sharing = true
}

module "ipam_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "ipam"

  enabled           = false
  description       = "Seen by the IPAM of the platform team"
  operating_regions = local.operating_regions

  resource_discovery = {
    excluded_organizational_units = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*"]
  }
}

module "ram_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "ipam"

  shares = {
    discovery = {
      resource_arns              = [module.ipam_partner.resource_discovery_arn]
      share_with                 = [local.network_account]
      allow_outside_organization = true
    }
  }
}

module "ram_accept" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam-accept"

  accept_shares = { partner = module.ram_partner.share_arns["discovery"] }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam-alerts"

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.network_account]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "ipam" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam"
  tags        = { Team = "network" }

  enabled                = true
  tier                   = "advanced"
  description            = "Address plan of the organization"
  operating_regions      = local.operating_regions
  metered_account        = "ipam-owner"
  allow_private_ipv6_gua = false

  scopes = {
    lab = { description = "Test networks that are never connected" }
  }

  pools = {
    private = {
      cidrs       = ["10.0.0.0/8"]
      description = "All private addresses"
    }

    us-east-1 = {
      parent = "private"
      locale = "us-east-1"
      cidrs  = ["10.0.0.0/12"]
    }

    eu-west-1 = {
      parent = "private"
      locale = "eu-west-1"
      cidrs  = ["10.16.0.0/12"]
    }

    prod-eu-west-1 = {
      parent = "eu-west-1"
      cidrs  = ["10.16.0.0/14"]

      allocation_rules = {
        min_netmask_length     = 16
        default_netmask_length = 20
        max_netmask_length     = 24
        required_tags          = { Environment = "prod" }
        auto_import            = false
      }
    }

    dev-eu-west-1 = {
      parent           = "eu-west-1"
      cidrs            = ["10.20.0.0/14"]
      allocation_rules = { auto_import = true }
    }

    lab = {
      scope = "lab"
      cidrs = ["10.0.0.0/8"]
    }

    private-ipv6 = {
      address_family = "ipv6"
      locale         = "eu-west-1"
      cidrs          = ["fd80:1234::/48"]
    }

    aws-ipv6 = {
      scope                 = "public"
      address_family        = "ipv6"
      locale                = "eu-west-1"
      amazon_netmask_length = 52
    }

    own-ipv6 = {
      scope                 = "public"
      address_family        = "ipv6"
      publicly_advertisable = true
    }
  }

  reservations = {
    data-centre = {
      pool        = "private"
      cidr        = "10.200.0.0/16"
      description = "Data centre in Frankfurt"
    }

    offices = {
      pool = "private"
      cidr = "10.201.0.0/20"
    }
  }

  resource_discovery_ids = { partner = module.ipam_partner.resource_discovery_id }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["lab_overlaps", "lab_noncompliant"]

    thresholds = {
      private_overlaps         = 1
      prod-eu-west-1_space_low = 20
      unused_public_ips        = 5
    }
  }

  depends_on = [module.ipam_admin, module.ram_accept]
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam"

  shares = {
    pools = {
      resource_arns = [module.ipam.pool_arns["prod-eu-west-1"]]
      share_with    = [local.workload_account]
    }
  }

  depends_on = [module.ram_organization]
}

module "vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "main"
  encryption  = "aws_key"

  cidr_block = "10.16.0.0/20"
  ipam       = { pool_id = module.ipam.pool_ids["prod-eu-west-1"] }

  subnets = {
    app = {
      type        = "isolated"
      cidr_blocks = { eu-west-1a = "10.16.0.0/22", eu-west-1b = "10.16.4.0/22" }
    }
  }

  depends_on = [module.ram]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `enabled` | Creates the IPAM. `false` in the management account and in an outside account. | `bool` | `true` | No |
| `delegated_admin_account_id` | Account that runs IPAM for the organization. Only in the management account, with `enabled = false`. | `string` | `null` | No |
| `tier` | `free` or `advanced` (paid). See [Plans](#plans). | `string` | `"free"` | No |
| `description` | Text for the console. | `string` | `null` | No |
| `operating_regions` | Regions that IPAM watches. Must contain the Region of the provider. Empty takes only that one. | `set(string)` | `[]` | No |
| `metered_account` | Who pays: `ipam-owner` or `resource-owner`. The second needs `advanced` and an organization. | `string` | `"ipam-owner"` | No |
| `allow_private_ipv6_gua` | Allows public IPv6 ranges that you own in private pools. | `bool` | `false` | No |
| `scopes` | Label to `{ description = null }`. More private scopes. | `map(object({...}))` | `{}` | No |
| `pools` | Label to `{ parent = null, cidrs = [], locale = null, description = null, scope = null, address_family = null, amazon_netmask_length = null, publicly_advertisable = false, allocation_rules = {} }`. See [Choosing inputs](#choosing-inputs). | `map(object({...}))` | `{}` | No |
| `reservations` | Label to `{ pool, cidr, description = null }`. Ranges that no network may take. | `map(object({...}))` | `{}` | No |
| `resource_discovery_ids` | Label to the ID of a resource discovery of an outside account. | `map(string)` | `{}` | No |
| `resource_discovery` | `{ excluded_organizational_units = [] }`. Lets the IPAM of others see this account. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the IPAM. Null with `enabled = false`. | No |
| `arn` | ARN of the IPAM. Null with `enabled = false`. | No |
| `scope_ids` | `private`, `public` and the labels of `scopes`, to the ID. For the AWS CLI, to move a network. | No |
| `pool_ids` | Label to ID. For `ipam.pool_id` of `network/vpc`. | No |
| `pool_arns` | Label to ARN. For `shares[*].resource_arns` of `security/ram`. | No |
| `resource_discovery_id` | For `resource_discovery_ids` in the IPAM account. | No |
| `resource_discovery_arn` | For `shares[*].resource_arns` of `security/ram`. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| New range, pool or reservation | In place. The others do not notice |
| Removing a range that is in use | Fails after about 30 minutes. AWS never takes a range from a running network |
| Label, `parent`, `locale`, `scope` or `address_family` of a pool | **Replaces the pool** and all pools below it. Fails while a network uses them. Create a new pool next to it instead |
| `allocation_rules` | In place. Networks that break the new rule keep running and show as noncompliant |
| Anything in a reservation | Releases it and makes a new one. For a moment the range is free |
| `metered_account` | In place. Back is possible for 24 hours, and then only after 7 days |
| `application`, `environment`, `name` | Changes the tags in place. Alarms are replaced |
| Changing the Region of the provider | A new IPAM. The old one must go first |

#### Destroy

Terraform removes networks, reservations, ranges, pools and the IPAM in this order. The traps:

- **AWS releases the range of a deleted VPC only after up to 30 minutes.** The provider waits 32 minutes, then fails. Apply again. On the free plan a
  released range can be used again only after up to 48 hours.
- **A network in another account that still exists blocks the destroy.** So does a pool or allocation that somebody made by hand.
- The role `AWSServiceRoleForIPAM` must exist, or AWS never releases a range.
- To force it: `aws ec2 delete-ipam --ipam-id <id> --cascade`, in the home Region. This deletes all private pools, ranges and allocations, but no
  network: these keep running. It does not work while there is a public pool. Afterwards run `terraform destroy` for the rest.
- Remove the IPAM first, and only then `delegated_admin_account_id`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `The address plan has errors` at plan | Ranges overlap or are outside the parent | Read the list in the message |
| VPC refused, the range is not available | Another network or a reservation has it | Look under Allocations of the pool |
| VPC refused in another account | The pool is not shared, or a required tag is missing | Check `security/ram` and `required_tags` |
| `is not monitored by IPAM` | IPAM does not know a new account yet | The provider tries again for some time. Then apply again |
| Creating the IPAM fails with access denied | The role that runs Terraform may not create the service-linked role | Allow `iam:CreateServiceLinkedRole` |
| IPAM shows no networks of other accounts | The account was named in the wrong way | See [Organization](#organization) |

#### Quotas

One IPAM and one resource discovery for each Region. One IPAM administrator for each organization. 50 pools for each scope, 50 ranges for each pool, 5 scopes,
5 resource discoveries for each IPAM, 10 excluded OUs. AWS can raise all but the first three. [All quotas](https://docs.aws.amazon.com/vpc/latest/ipam/quotas-ipam.html).

### Sandbox test

```bash
cd modules/aws/network/ipam
export AWS_PROFILE=<sandbox-profile>
export AWS_REGION=us-east-1
aws sts get-caller-identity
terraform init -test-directory=tests/sandbox
terraform test -test-directory=tests/sandbox
```

- The Region must have no IPAM yet, and a zone that ends in `a`.
- **It switches the IPAM to `advanced`.** You pay for every active address of the account while it runs.
- It takes up to an hour, because AWS releases the range of the VPC late.
- It does not test an organization, sharing or an outside account: they need more than one account.
- The KMS key stays for 7 days. The role `AWSServiceRoleForIPAM` stays.

### AWS references

- [How IPAM works](https://docs.aws.amazon.com/vpc/latest/ipam/how-it-works-ipam.html)
- [Integrate IPAM with an organization](https://docs.aws.amazon.com/vpc/latest/ipam/enable-integ-ipam.html)
- [Accounts outside the organization](https://docs.aws.amazon.com/vpc/latest/ipam/enable-integ-ipam-outside-org.html)
- [Allocation rules](https://docs.aws.amazon.com/vpc/latest/ipam/create-top-ipam.html)
- [Share a pool](https://docs.aws.amazon.com/vpc/latest/ipam/share-pool-ipam.html)
- [Change the plan](https://docs.aws.amazon.com/vpc/latest/ipam/mod-ipam-tier.html)
- [Release an allocation](https://docs.aws.amazon.com/vpc/latest/ipam/release-alloc-ipam.html)
- [Delete an IPAM](https://docs.aws.amazon.com/vpc/latest/ipam/delete-ipam.html)
- [Metrics](https://docs.aws.amazon.com/vpc/latest/ipam/cloudwatch-ipam-ip-address-usage.html)
- [Force the use of a pool](https://docs.aws.amazon.com/vpc/latest/ipam/scp-ipam.html)
