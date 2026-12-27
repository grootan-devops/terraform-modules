# Try a blueprint in a sandbox account

**A person does this, never an agent or a pipeline.** The gate proves the wiring with mock answers. Only AWS can show that it accepts the
settings, that the rights are enough, and that alarms arrive. Start with `serverless-api`: it is made in some minutes, and costs almost
nothing.

You need: a sandbox account without anything important, a hosted zone in it, `terraform`, `terragrunt` and the AWS CLI.

## 1. Make the project

```bash
export AWS_PROFILE=<sandbox-profile> AWS_REGION=eu-west-1
aws sts get-caller-identity        # stop if this is not the sandbox account

python3 blueprints/new.py serverless-api /tmp/sbx-api --application sbxapi --region eu-west-1 --envs dev \
  --accounts <sandbox account> --version <commit or release>
```

`--version` takes a release, or the full ID of a commit that is on GitHub. Set the listed values in `project.hcl` and `envs/dev/env.hcl`. For
this test also `alarms = true` and `alarm_email`, so that you see an alarm. Leave `protect = false`.

## 2. Apply layer by layer

```bash
cd /tmp/sbx-api/envs/dev/data && terragrunt apply --backend-bootstrap
cd ../app && terragrunt apply
```

Read each plan before you say yes. **An error here is a result:** copy it into [`TODO.md`](../../TODO.md) with the module and the message.

## 3. Check

| Check | Expected |
| --- | --- |
| `cd .. && terragrunt run --all -- plan -detailed-exitcode` | "No changes" in each layer. A change that comes back at each plan is a bug |
| `terragrunt state list` in each layer | The resources that the README names |
| The mail of SNS | It arrives, and the link works |
| The checks of the blueprint below | As written |

| Blueprint | Checks |
| --- | --- |
| `serverless-api` | `curl -i https://<domain>/health` answers 500: the starter fails on purpose. Any other path answers 401. Release a small function as in [`compute/lambda`](../../modules/aws/compute/lambda/README.md), then `/health` answers 200. The function writes an item to `TABLE_NAME`. With a token of a test user another path answers 200 |
| `worker` | Release a function, set `take_jobs = true`. A file in the bucket `incoming` starts it, and a result is in `results`. A job that fails five times is in the dead-letter queue, and the alarm arrives |
| `data-lake` | First the blueprint `account` with `data_lake = true`. A file in `landing/` and one run: rows are in `gold`, and `SELECT` works in Athena with the workgroup of the blueprint |
| `ai-agent` | First access to the model. A document, one sync, one question: the answer comes from the document. A question that breaks a rule is refused |
| `web-app` | Steps 1 to 5 of its README. `https://<domain>` answers 200, `http://` leads to HTTPS, the app logs in to the database with IAM and writes a file. A new `image` replaces the copies without an error for users |
| `mobile-app` | Steps 1 to 8 of its README, with small functions of your own for `migrate` and `api`. With a token of a test user the GraphQL address answers, without one it refuses. `migrate` makes a table, `api` writes a row and reads it again. The website opens, and `/admin/` shows the admin page |
| `databases` | **Only for some hours: most of them cost money by the hour.** First two words in `uses`, such as `postgres` and `memory`, then the others. From a function or server in the network each database takes a login, a write and a read, and from outside none can be reached |
| `document-inbox` | **The mail server has a fixed price for a month.** Steps 1 to 7 of its README, with a small checker and functions of your own: a test mail to a name in `mailboxes` ends as text in the result, and mail to another name is refused. Step 8 only with a domain that has no mailboxes of people |
| `online-shop` | **Only for some hours: it costs money by the hour.** First `account`, as in its README. Then with `envs dev` steps 1 to 7, with small functions of your own for `payment`, `invoice` and `prices`: an `OrderPaid` event on the bus sends a mail with the invoice and writes a file into `invoices/`, a price list with key and token changes a product, the assistant answers from a manual, `nightly` ends without an error, and `terragrunt output` of `reports` names the workgroup for analysts, where `SELECT email` fails. With `envs prod` try a VPN device in place of a warehouse |
| `many-accounts` | **Needs an account that has no organization yet, and new accounts cannot be closed at once.** Steps 1 to 8 of its README with `dev` only: a server in dev reaches the shared endpoints and finds no way to prod, a network with a wrong range is refused, and the trail writes files into the security account. Then prod for some hours: a cart written in Europe is there in America, and with `home_traffic = 0` the shop still answers |
| `central-firewall` | **Only for some hours: the firewall and the network cost money by the hour.** A server in a connected VPC opens an allowed domain, and another domain is blocked and in the logs |
| `account` | **Only in an empty account:** it changes settings of the whole account. Log in as root: a message arrives. Upload an image: the scan result arrives |

## 4. Try prod sizes

Make the project again with `--envs prod` and another application, such as `sbxprod`, and apply only `plan` in each layer whose layers
before exist. For `web-app` apply it for an hour: three zones, two database copies and `protect = true` are what dev never shows. To remove
it, set `protect = false`, apply, then destroy.

## 5. Remove everything

```bash
cd /tmp/sbx-api/envs/dev/app && terragrunt destroy
cd ../data && terragrunt destroy
aws resourcegroupstaggingapi get-resources --tag-filters Key=Application,Values=sbxapi --query 'ResourceTagMappingList[].ResourceARN'
```

The last command must show only KMS keys: they are deleted after 7 days. Delete the bucket of the state by hand.

## 6. Write it down

In [`TODO.md`](../../TODO.md): the blueprint, the commit, the Region, the date, and what differed from the table. Then the blueprint may say "ran in
AWS" in its README in place of "Nothing of this has run in AWS yet".

[Blueprints](../../blueprints/README.md)
