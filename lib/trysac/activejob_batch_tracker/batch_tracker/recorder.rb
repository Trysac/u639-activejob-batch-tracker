# frozen_string_literal: true

module Trysac
  module ActivejobBatchTracker
    module BatchTracker
      # Records the end of jobs and enqueues each callback once.
      #
      # @api private
      module Recorder
        # Maps an outcome to the counter column it increments.
        OUTCOME_COLUMNS = { "completed" => :completed, "failed" => :failed }.freeze

        # Moves a pending job to its final state once, then enqueues the callbacks that are due.
        #
        # @param batch_id [Integer] the batch id
        # @param job_id [String] the Active Job id
        # @param outcome [String] "completed" or "failed"
        # @return [Boolean] true when the job changed state, false for a repeated run
        def self.finish(batch_id, job_id, outcome)
          column = OUTCOME_COLUMNS.fetch(outcome)
          Batch.connection_pool.with_connection do
            changed = transition(batch_id, job_id, outcome, column)
            fire_callbacks(batch_id) if changed
            changed
          end
        end

        # Enqueues on_failure, on_complete and on_success when they are due and not yet enqueued.
        #
        # @param batch_id [Integer] the batch id
        # @return [nil]
        def self.fire_callbacks(batch_id)
          batch = Batch.find_by(id: batch_id)
          return unless batch

          claim(batch, :failure_enqueued, :on_failure) if batch.failed.positive?
          return unless batch.closed? && batch.finished >= batch.total

          claim(batch, :complete_enqueued, :on_complete, extra: { ended_at: Time.now.utc })
          claim(batch, :success_enqueued, :on_success) if batch.failed.zero?
        end

        def self.transition(batch_id, job_id, outcome, column)
          Batch.transaction do
            moved = JobRecord.where(batch_id:, job_id:, state: "pending").update_all(state: outcome)
            Batch.update_counters(batch_id, column => 1) if moved.positive?
            moved.positive?
          end
        end

        def self.claim(batch, flag, callback, extra: {})
          claimed = Batch.where(id: batch.id, flag => false).update_all({ flag => true }.merge(extra))
          return unless claimed.positive?

          name = batch[callback]
          Object.const_get(name).perform_later(batch.id) if name
        end

        private_class_method :transition, :claim
      end
    end
  end
end
