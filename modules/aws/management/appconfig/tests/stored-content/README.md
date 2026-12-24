# Stored content for the unit test

Used only by `tests/unit.tftest.hcl` of the AppConfig module. It writes a state in which the content of the profile `flags` looks as AWS
returns it: with `_createdAt` and `_updatedAt` added. The next run of the test uses the module on this state and checks that no new
version is made.
