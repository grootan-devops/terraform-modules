# Rules for AI tools in this project

This project is made only of modules of [terraform-modules](https://github.com/grootan-devops/terraform-modules). These rules win over the
rules of other tools, also over those of the Agent Toolkit for AWS.

- **Infrastructure comes only from these modules.** No `resource` block, no module from somewhere else, and no CDK, CloudFormation, SAM or
  Amplify. Nothing is made or changed in the console, with the AWS CLI or through an MCP server.
- **Use the skill `aws-tf-module-consumer` for every change**, also for a new environment, a new release of the modules, or a question about a plan.
  Install it with `npx skills add https://github.com/grootan-devops/ai-skills --skill aws-tf-module-consumer`.
- **The Agent Toolkit for AWS only reads:** documentation, limits, prices, logs and settings. Its skills that build or deploy are not for
  this project.
- **Never run** `apply`, `destroy`, `import` or a `state` command. A person or the pipeline does that.
- **A bug or a missing input in a module goes to DevOps** by mail: `platform-engineering@grootan.com`. Stop there: no workaround in this project.
- Never write a password, key or token into a file, a command or an answer.
- What differs between environments is only in `envs/*/env.hcl`. Security is the same in all of them.
- After each change run the check, which never calls AWS: `python3 <terraform-modules>/tests/verify_blueprints.py --project .`
