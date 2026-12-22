## 8a. Reference sources and current services

Read the source; do not write a module from memory. In this order:

1. **Provider argument reference** at the latest release tag:
   `website/docs/r/<resource>.html.markdown` and `website/docs/d/<data>.html.markdown` in
   `hashicorp/terraform-provider-aws` on GitHub. The registry web page is empty when fetched by a script.
2. **Provider schema**: `terraform providers schema -json`. It wins if the two differ.
3. **AWS documentation** (`docs.aws.amazon.com`) for behaviour, limits, quotas and security.

### Nothing retired or deprecated

This is a hard stop. Do not add a module, resource, argument or feature that AWS or the provider is
retiring, even if it still works today. There is no exception for "existing customers can still use it".

Check all of these before you start a module, and again before each release:

| Check | Where | Stop if |
| --- | --- | --- |
| Closed to new customers | [Services in Maintenance](https://docs.aws.amazon.com/general/latest/gr/maintenance_services.html) | The service or feature is listed |
| End date announced | [Services in Sunset](https://docs.aws.amazon.com/general/latest/gr/sunset_services.html) | It is listed |
| Already shut down | [Services in Full Shutdown](https://docs.aws.amazon.com/general/latest/gr/full_shutdown_services.html) | It is listed |
| Availability or end-of-support notice | The service's own documentation and product page | There is one |
| Deprecated resource, data source, argument or block | `"deprecated": true` in the provider schema, and the argument reference | It is marked |
| Planned removal | The provider changelog and latest upgrade guide | It is named |
| Old engine, runtime or platform version | The service's version support page | Standard support has ended or has an end date within 12 months |

- The AWS lists also name single features of services that are otherwise current. Check the features you
  use, not only the service name.
- Use the replacement AWS names. If there is none, do not build the module and tell the person who asked.
- If something a module already uses becomes retired, stop adding to it, plan its removal and say so in
  `CHANGELOG.md`.
- Use the newest generation of a resource when AWS offers more than one.

### 8a.0 Procedure for any service

1. **Check it is current**, with the table above. Stop here if it is not.
2. **Scope it.** Name the one resource family and its main resource, and write down what is left out.
3. **Read the sources** for every resource in the family. Note each argument's type, range, default and
   whether a change replaces the resource. Compare the API actions of the service with the provider schema, and
   note each setting that the provider lacks (file 11, "What this module cannot set"). Look up what AWS does when such
   a setting is left out: the default can cost money or be less secure.
4. **Map the dependencies.** For each related resource, decide whether the module creates it or takes it
   as an input (file 08 section 8.1).
5. **Read the AWS guidance** on security, resilience, quotas and failure modes.
6. **Go through the baseline table** (file 03) and note what the service supports.
7. **Define the integrations** as validated inputs, and the policies they need (file 08 section 8.2).
8. **Check Region rules.** Some services or features work only in certain Regions. Make that a
   `precondition`, not a `region` variable.
9. **Write the code, tests, examples and README**, then run the verification gate (file 07) and the
   checklist (file 10).

In the module README, record the provider version tested, the date of the check in step 1, and the AWS
page behind each decision that is not obvious. Facts about one service belong in that module's README,
not in this standard.
