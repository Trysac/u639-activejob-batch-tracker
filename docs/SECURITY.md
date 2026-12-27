# Security notes

## Threat model

The gem `u639-activejob-batch-tracker` is a library that writes to a database through Active Record and enqueues jobs through Active Job. The main risks are:

- **Supply chain**: a compromised gem or CI action. Mitigation: the gem depends on Active Job, Active Record and, in development only, sqlite3; the committed `Gemfile.lock` pins every gem for frozen installs; bundler-audit and OSV-Scanner check `Gemfile.lock` in the gates; Dependabot runs weekly; actions are pinned by commit SHA; workflow permissions are minimal; RubyGems MFA is required for publishing (`rubygems_mfa_required`).
- **Leaked secrets**: tokens committed by mistake. Mitigation: `gitleaks` runs in the local gates and in CI; `.env` files and RubyGems credentials are never committed.
- **Insecure code**: code evaluation, command injection, object injection through `Marshal.load` or unsafe YAML, method dispatch chosen by input, disabled TLS verification. Mitigation: RuboCop Security and Lint cops and the factory Semgrep rules in `.semgrep/factory-rules.yml`.
- **Sensitive data in the database**: job arguments could contain secrets. Mitigation: the batch tables store no job arguments, only batch counters, callback class names, flags, Active Job ids and job states.

Not defended:

- Callers' own job arguments are passed to Active Job and to the queue adapter unchanged; their confidentiality depends on the adapter.
- Delivery of callbacks is at most once: a crash between the claim and the enqueue loses that callback.
- A job that raises without `retry_on` or `discard_on` stays pending indefinitely from the batch's point of view.

## Publishing

Releases are git tags. Publishing on RubyGems needs an account with MFA, whose credentials are never stored in the repository.

To report a vulnerability, see [SECURITY.md](../SECURITY.md).
