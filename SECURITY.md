# Security policy

ATROX handles training, body and nutrition data, so security reports are welcome and taken seriously.

## Reporting a vulnerability

**Please do not open a public issue, discussion or pull request for a security problem.**

1. Use GitHub's private form: [Report a vulnerability](https://github.com/barishizm/ATROX/security/advisories/new).
2. If you cannot use GitHub, write to hello@atrox.online with "Security" in the subject.

Useful details: the affected part and version or commit, the steps to reproduce, what an attacker could gain, and a proof of concept if
you have one. Leave out real personal data; made-up data is enough.

This is a small project without a bug bounty or a guaranteed response time. Reports are answered as soon as possible. Please give us a
reasonable time to release a fix before you publish details. If you want, you are credited in the advisory.

## Supported versions

The app is in beta. Only the latest build and the current `main` branch receive security fixes.

## Scope

| In scope | Examples |
|---|---|
| iOS app and widgets (`ios/`) | Exposed tokens or health data, unsafe deep links, accepting a model bundle with a bad signature |
| Backend (`supabase/`) | Reading or changing another user's rows, bypassing consent, quota or subscription checks |
| AI Coach | Prompt injection that leaks data or changes something without the user's confirmation |
| Website (`web/`) | Script injection, a bypass of the security headers |
| Build pipeline (`.github/`, `tools/`) | Leaked credentials, running untrusted code with privileges |

Problems in Supabase, DeepSeek, Apple, Google or another provider belong to that provider, unless ATROX uses the service unsafely.

## Rules for testing

- Use your own account and, where possible, a local stack (`supabase start`; see [`supabase/README.md`](supabase/README.md)).
- Do not read, change or delete other people's data. If you come across some, stop and report it.
- No denial of service, spam, social engineering or automated scans against the live service.

## Found a leaked key?

Report it privately as described above, even if it looks inactive. Keys belong only in Edge Function secrets and never in this repository.

The threat model and earlier review results are in [`docs/GUVENLIK.md`](docs/GUVENLIK.md) (Turkish).
