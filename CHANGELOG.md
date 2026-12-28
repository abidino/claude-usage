# Changelog

All notable changes, newest first. Versions follow [Semantic Versioning](https://semver.org).

## [1.1.0] - 2026-12-28

### Added
- In-app updates: the app checks for a new version once a day and installs it in place. Settings and history stay.
- Prices update daily from LiteLLM's public price list; history is repriced when prices change.
- A "This month" pane that no filter changes, with your own monthly limit, threshold and forecast.
- Settings window with General, Budget, Apps and About tabs; English and Turkish.
- Homebrew: `brew install --cask abidino/tap/claude-usage`.
- Universal build for Apple Silicon and Intel Macs.

### Changed
- Cleaner dashboard: native filter controls, no inline notes, consistent spacing.
- The LiteLLM gateway correction is now an opt-in setting (Settings → Budget → Advanced).

## [1.0.0] - 2026-12-28

- First release: tokens and dollars per app, day and project from local Claude Code transcripts, a monthly budget
  with threshold notifications and a menu bar item.
