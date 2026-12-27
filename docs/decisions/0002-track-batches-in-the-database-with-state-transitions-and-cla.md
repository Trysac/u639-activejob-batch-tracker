# Track batches in the database with state transitions and claimed callbacks

Status: accepted (generated, pending human review)

## Context

Counters kept in memory or incremented blindly break when two jobs end at once or when a queue delivers a job twice. Callbacks must be enqueued exactly once on any Active Job adapter, and the batch must not keep job arguments.

## Decision

Store the batch and one row per job in two Active Record tables. A job moves from pending to completed or failed with a conditional UPDATE, and the counter is incremented in the same transaction only when the row changed. Each callback is claimed with an UPDATE guarded by a boolean flag, and only the winner enqueues it. Jobs include Tracked, which carries the batch id in the serialized job and reports success or failure through around_perform, after_discard and the discard and retry_stopped notifications. Jobs are buffered while the start block runs and enqueued after commit, so a raising block enqueues nothing.

## Consequences

Counting is idempotent and safe under concurrency on databases with row-level atomic updates. A crash between claiming a callback and enqueueing it loses that callback. Jobs that raise without retry_on or discard_on stay pending. Only SQLite was tested.
