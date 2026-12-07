# Legacy

Files in `legacy/` are pre-refactor baselines kept for provenance and patch
comparison. They are **not installed** by `install.sh` and should not be run
as-is.

They may contain hardcoded `/home/karel` paths, passwordless-sudo assumptions,
and machine-specific state from the original system. Use them only as reference
when reviewing or adapting patches.
