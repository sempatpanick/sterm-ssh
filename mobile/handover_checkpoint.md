# STerm SSH mobile handover

Updated 2026-12-03 after implementation against [the architecture plan](../docs/mobile-architecture-plan.md).

The current source coverage and remaining release gates are in [mobile-feature-completion.md](../docs/mobile-feature-completion.md). The initial [audit report](../docs/mobile-audit-2026-12-02.md) records the handover defects and fixes.

The follow-up includes standalone SFTP/tunnel authentication, locked-vault SSH links, timed background locking, reconnect/network handling, terminal gestures and quick actions, group management, certificate import, SFTP rename/local comparison/editor guards, tunnel auto-start, account deletion/sign-out confirmation, icons/splash and signed-release workflows. This supersedes the previous list of unfinished implementation tasks.

The follow-up audit also fixed explicit keepalive inheritance, inherited usernames, desktop terminal themes and viewport log markers. Empty/error states now scroll in short layouts. Flutter analysis and all 115 unit/widget tests pass; the Android emulator passes the real Rust vault and host CRUD integration test. Debug APKs build for ARMv7, ARM64 and x64. Rust workspace tests and Clippy passed after the last native changes. The completion report records the detailed checks and coverage limits. iOS compilation, signed distribution, physical-device testing and store uploads remain unverified. Do not describe the app as release-certified.

## Continue work

- Follow [mobile-implementation-checkpoint.md](../docs/mobile-implementation-checkpoint.md) for toolchain and verification commands.
- Retain antislop During mode and the existing Obsidian Terminal / SSH Admin Studio design.
- Preserve unrelated pre-existing desktop edits in `crates/sterm-gpui/src/{app.rs,main.rs,settings_view.rs,studio.rs,terminal.rs}`.
- Keep commits under the contributor's configured identity, with no co-author or assistant attribution.
- Current work is local and uncommitted. No pushes, CI dispatches, store uploads or deployments were performed.
