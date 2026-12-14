# TODO

## Strip down the AWS module work (check before adding more)

- [ ] Review the scope of the Wave 0 engineering: the module standard docs, the discovery and implementation agent rules, and the specs. Remove anything not needed for a working module.
- [ ] Decide which validation rounds are really needed per module. Keep fmt, validate, unit tests, examples and one independent review; drop repeated rounds.
- [ ] Cut the spec files to what the implementation needs. Remove open-question lists that are already answered.
- [ ] Decide on the `superpowers` line in `.gitignore` (it keeps `docs/superpowers/` out of git).
- [ ] Decide whether the `kms_key_arn` static check in `tests/verify_modules.py` stays.
- [ ] Decide whether to keep the composite-alarm, log-group and alarm modules as built, or trim their options.
- [ ] Wave 0 closeout (AWS.md, repository-layout.md, CHANGELOG.md, MIGRATION.md) after the strip-down.
