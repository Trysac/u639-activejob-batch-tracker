# frozen_string_literal: true

module Trysac
  module ActivejobBatchTracker
    # Groups Active Job jobs in batches.
    module BatchTracker
      # Include in an Active Job class so its jobs report to the batch they were enqueued in.
      #
      # A job that ends without error counts as completed. A job discarded by `discard_on`, or whose `retry_on`
      # attempts are used up, counts as failed. A retry that works counts once, as completed.
      module Tracked
        extend ActiveSupport::Concern

        # Active Job events that mean a job failed for good.
        FAILURE_EVENTS = %w[discard.active_job retry_stopped.active_job].freeze

        included do
          attr_accessor :batch_tracker_batch_id

          around_perform do |job, block|
            block.call
            Tracked.settle(job, "completed")
          end

          after_discard { |_error| Tracked.settle(self, "failed") }
        end

        # Settles a tracked job; does nothing for other objects or jobs outside a batch.
        #
        # @param job [Object] the job
        # @param outcome [String] "completed" or "failed"
        # @return [Boolean, nil] true when the job changed state
        def self.settle(job, outcome)
          return unless job.respond_to?(:batch_tracker_batch_id) && job.batch_tracker_batch_id

          Recorder.finish(job.batch_tracker_batch_id, job.job_id, outcome)
        end

        # @return [Hash] the serialized job, with the batch id when the job belongs to a batch
        def serialize
          data = super
          data["batch_tracker_batch_id"] = batch_tracker_batch_id if batch_tracker_batch_id
          data
        end

        # @param job_data [Hash] the serialized job
        # @return [void]
        def deserialize(job_data)
          super
          self.batch_tracker_batch_id = job_data["batch_tracker_batch_id"]
        end
      end

      Tracked::FAILURE_EVENTS.each do |name|
        ActiveSupport::Notifications.subscribe(name) { |event| Tracked.settle(event.payload[:job], "failed") }
      end
    end
  end
end
