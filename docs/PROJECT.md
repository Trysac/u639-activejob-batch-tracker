# Project record

## Objective

Groups Active Job jobs in batches with progress, success, failure and completion callbacks, on any queue adapter. The batch is kept in the database, each job is counted once, and each callback is enqueued once.

## Scope

- In scope: the public API `BatchTracker.start`, `BatchTracker::Batch`, `BatchTracker::Tracked` and `BatchTracker.prune`, documented in [README.md](../README.md) and covered by specs.
- Out of scope: nested batches, a web page, cancelling running jobs, and any dependency or I/O beyond Active Job and Active Record.

## Timeline

| Date | Event                                                 |
| ---- | ----------------------------------------------------- |
| 2026 | Repository created from the factory utility template. |

## Effort metrics

Measured values only; a value that has not been measured stays "pending measurement".

| Metric                  | Value               |
| ----------------------- | ------------------- |
| Tokens (input / output) | 490705 / 77502      |
| Hours (human)           | pending measurement |
| Cost (USD)              | 0.6029              |
