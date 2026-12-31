# Sandbox helper: snapshot

A test helper, not a module for callers. The sandbox test of the servers (`tests/sandbox/integration.tftest.hcl`) calls it to get a snapshot of an empty
disk of 1 GiB, for `data_disks.snapshot_id` and `initialization_rate`.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.

The code skips the finding of the scanner `trivy` about a customer managed key: the disk is empty, and the key of AWS lets both keys of the test read it.
