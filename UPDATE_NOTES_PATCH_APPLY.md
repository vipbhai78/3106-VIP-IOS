# Patch Apply / App Detection Reliability Update

This update contains focused changes to the existing project:

1. Patch writes now request a write-capable sandbox grant on query-based backends. Previously, patch application could proceed after receiving a read-only grant or a failed grant handle.
2. Grant acquisition now fails early with a structured `GrantFailure` when a required write grant cannot be obtained. Kernel-backed devices continue without grant handles, matching the existing backend design.
3. Nested patch target directory creation and file replacement both request write-capable grants for the target's parent directory.
4. LaunchServices “store not found” negative-cache windows were reduced from one hour / 24 hours to 30 seconds so a transient discovery miss does not hide apps for an extended period.
5. Patch apply, automatic rollback, restore inspection, and restore failures now write the underlying error to the app log while preserving the existing localized UI error contract.

## Validation performed in this environment

- `Tests/run_sandbox_static_tests.sh` — PASS
- `Tests/check_strings_alignment.sh` — PASS (1,579 keys aligned across zh-Hans, en, vi, ko)
- Swift parser check for the four modified Swift files — PASS

An Xcode/iOS build and real-device sandbox write test could not be run in this environment. Please build in Xcode and test on the affected iOS versions before distributing to customers.
