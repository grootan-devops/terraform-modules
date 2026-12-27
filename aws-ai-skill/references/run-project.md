# Start a project, explain a plan, find an error

A person or the pipeline runs these commands. You prepare them, read what comes back, and explain it.

## Before the first start

```bash
python3 scripts/first_start.py --project <project> --report report.json
```

It writes commands that only read: placeholders that are left, the right account, zone, images, mail, and the limits that this project needs at its busiest.
`report.json` comes from the [check](./change-project.md#check).

- The user runs them, or you do with the toolkit after they said yes to this account.
- **A limit that is too low** is the most common surprise: a new account may allow 6 vCPUs on Fargate. The user raises it in Service Quotas, and that can take days, so
  say it first. Lower `max_copies` or `max_vcpus` until then.
- Ask the toolkit if every service is in the Region: `aws___get_regional_availability`.
- **Steps that Terraform cannot do** belong into the list for the first start: search the READMEs of the modules for "after the first apply" and "What this module cannot set". Example: a new Aurora DSQL database has no point-in-time recovery until
  somebody runs one command, in every environment.
- Then follow the steps in `README.md` of the project, one at a time, lower environments first. Wait for the result of each.

## Explain a plan

The user makes it: `terragrunt plan -out=plan.tfplan && terragrunt show -json plan.tfplan > plan.json`. **It may contain secrets:** do not open the file yourself, do not
send it anywhere, and tell the user to delete it after.

```bash
python3 scripts/plan.py plan.json
```

| It says | Tell the user |
| --- | --- |
| `DATA IS LOST` | **Stop.** Name what is deleted and why, in one sentence each: "This deletes the table with your orders, because its key changed". Read "Lifecycle" in the README of the module for a way without loss. Go on only after a clear yes to exactly this |
| `LESS SAFE` | What becomes open or unprotected. Ask if they meant it |
| `CAN STOP FOR A MOMENT` | What stops, and about when to do it |
| Nothing | "Nothing is lost and nothing stops", and what is new |

Then say in your own words what the parts "changed settings" and "new" list. For a new module "At a glance" in its README says if it costs money while nobody uses it. If the plan has more than
the user changed, somebody changed something by hand, or the plan is of another project: ask before anything else.

## Find an error

1. **What does the README say?**

   ```bash
   python3 scripts/catalog.py --library <library> problem "<the error>" --project <project>
   ```

2. **What does the account say?** The skill `aws-investigation` of the toolkit reads logs and events, [read only](./aws-toolkit.md#read-only). Give it the environment, the time, and the name of the
   resource from `report.json`.
3. **Name the cause** and what you saw that proves it. Without proof say "probably", and how to find out.
4. **Where is the fix?**

   | Cause | Do |
   | --- | --- |
   | A value of the project | Change it, and [check](./change-project.md#check) |
   | A missing right | [Check the rights](./change-project.md#check-the-rights-against-the-code) |
   | A limit, a domain that is not verified, a missing image or secret | The user, with the exact command |
   | The code of the app | Say where. This Skill does not change it |
   | A module | [DevOps](../SKILL.md#report-to-devops). No workaround |

Never change something in AWS by hand to get further: the next apply takes it away, and nobody knows why it worked.
