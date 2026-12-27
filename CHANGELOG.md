# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- End the batch when enqueueing one of its jobs raises, instead of leaving it pending for ever.
- Keep a job with an unhandled error pending, as documented, so a retry by the queue can complete it.

### Added

- Add BatchTracker: database-backed Active Job batches with progress, idempotent job counting, once-only success, failure and completion callbacks, and prune.
- Initial project structure from the factory utility template.
