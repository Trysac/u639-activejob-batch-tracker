# frozen_string_literal: true

# Namespace of the gems of this author.
module Trysac
  # Groups Active Job jobs in batches.
  module ActivejobBatchTracker
    # Batch tracking API.
    module BatchTracker
      # A batch of Active Job jobs, stored in the database.
      #
      # The batch keeps counters and callback class names only, never job arguments.
      class Batch < ActiveRecord::Base
        self.table_name = "batch_tracker_batches"

        # @return [Integer] jobs that ended, completed or failed
        def finished
          completed + failed
        end

        # @return [Float] ended jobs divided by total jobs, rounded to 2 decimals; 1.0 for an empty batch
        def progress
          return 1.0 if total.zero?

          (finished.to_f / total).round(2)
        end

        # @return [String] the counters as "finished/total"
        def label
          "#{finished}/#{total}"
        end

        # @return [Boolean] true when the batch is closed and every job ended
        def ended?
          !ended_at.nil?
        end

        # @return [Boolean] true when the batch ended and no job failed
        def successful?
          ended? && failed.zero?
        end

        # Adds a job to the batch while the block of {BatchTracker.start} runs. The job is enqueued when the block ends.
        #
        # @param job_class [Class] an Active Job class that includes {Tracked}
        # Further positional and keyword arguments go to the job.
        # @return [ActiveJob::Base] the job instance
        # @raise [ClosedBatch] when the batch is closed
        # @raise [InvalidInput] when the class is not tracked or the batch is over the job limit
        def enqueue(job_class, *, **)
          raise ClosedBatch unless @pending_jobs && !closed?

          check_job_class(job_class)
          raise InvalidInput, "a batch holds at most #{MAX_JOBS} jobs" if @pending_jobs.size >= MAX_JOBS

          job = job_class.new(*, **)
          job.batch_tracker_batch_id = id
          JobRecord.create!(batch_id: id, job_id: job.job_id)
          @pending_jobs << job
          job
        end

        # @api private
        # @return [Array] the empty job buffer
        def open_buffer
          @pending_jobs = []
        end

        # @api private
        # @return [Array<ActiveJob::Base>] the buffered jobs; the batch is closed with its total
        def close_buffer
          jobs = @pending_jobs
          update!(total: jobs.size, closed: true)
          @pending_jobs = nil
          jobs
        end

        # @api private
        # @return [nil]
        def discard_buffer
          @pending_jobs = nil
        end

        private

        def check_job_class(job_class)
          return if job_class.is_a?(Class) && job_class.include?(Tracked)

          raise InvalidInput, "job class must include BatchTracker::Tracked"
        end
      end
    end
  end
end
