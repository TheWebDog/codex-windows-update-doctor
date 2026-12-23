# Changelog

## 0.1.0 · 2026-12-23

First public release for Store-signed OpenAI.Codex packages on Windows.

- Read local deployment history and correlate shutdown requests with app and service events.
- Print a Markdown summary suitable for manual review before sharing.
- Validate staged manifest identity before attempting interactive registration.
- Offer a target-only retry after a fresh app-in-use error and explicit consent.
- Verify the registered version after success.

The repair flow has offline test coverage. The original manual workaround succeeded on one Windows 10 x64 machine. No universal fix is claimed.
