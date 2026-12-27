# frozen_string_literal: true

module Trysac
  module ActivejobBatchTracker
    # Groups Active Job jobs in batches with progress and success, failure and completion callbacks.
    module BatchTracker
      # Maximum number of jobs in one batch.
      MAX_JOBS = 10_000
      # Maximum length of a batch description.
      MAX_DESCRIPTION_LENGTH = 200
      # Number of batches deleted per query by {prune}.
      PRUNE_SLICE = 500

      # Creates a batch, runs the block to add jobs and enqueues them when the block ends.
      #
      # Nothing is stored or enqueued when the block raises. When enqueueing a job raises, that job counts as failed,
      # the other jobs are still enqueued, and the first error is raised at the end.
      # Callbacks are Active Job classes that receive the batch id.
      #
      # @param description [String, nil] a label of at most 200 characters
      # @param on_success [Class, nil] enqueued once when every job completed
      # @param on_failure [Class, nil] enqueued at the first failed job
      # @param on_complete [Class, nil] enqueued once when every job ended
      # @yieldparam batch [Batch] the batch to add jobs to
      # @return [Batch] the closed batch
      # @raise [InvalidInput] for a missing block or an invalid argument
      # @raise [StandardError] the first error raised while enqueueing a job, such as ActiveJob::SerializationError
      # @raise [Error] when the block aborts the transaction with ActiveRecord::Rollback
      def self.start(description: nil, on_success: nil, on_failure: nil, on_complete: nil, &block)
        raise InvalidInput, "a block is required" unless block

        batch = Batch.new(description: check_description(description), on_success: callback_name(on_success),
                          on_failure: callback_name(on_failure), on_complete: callback_name(on_complete))
        jobs = build(batch, &block)
        enqueue_all(batch, jobs)
        Recorder.fire_callbacks(batch.id)
        batch.reload
      end

      # Deletes the batches that ended more than `older_than` ago, with their job rows.
      #
      # @param older_than [ActiveSupport::Duration, Numeric] the minimum age, in seconds for a number
      # @param now [Time] the current time
      # @return [Integer] the number of deleted batches
      # @raise [InvalidInput] when older_than is not a duration
      def self.prune(older_than:, now: Time.now.utc)
        check_older_than(older_than)
        scope = Batch.where(ended_at: ...(now - older_than))
        deleted = 0
        deleted += delete_slice(scope.limit(PRUNE_SLICE).pluck(:id)) while scope.exists?
        deleted
      end

      def self.check_older_than(value)
        return if value.is_a?(Numeric) || value.is_a?(ActiveSupport::Duration)

        raise InvalidInput, "older_than must be a duration or a number of seconds"
      end

      def self.build(batch)
        jobs = Batch.transaction do
          batch.save!
          batch.open_buffer
          yield batch
          batch.close_buffer
        end
        raise Error, "the batch block was rolled back" if jobs.nil?

        jobs
      ensure
        batch.discard_buffer
      end

      def self.enqueue_all(batch, jobs)
        errors = jobs.filter_map { |job| enqueue_error(batch, job) }
        return if errors.empty?

        Recorder.fire_callbacks(batch.id)
        raise errors.first
      end

      # A job that never reached the queue cannot end by itself, so it is recorded as failed at once.
      def self.enqueue_error(batch, job)
        job.enqueue
        Recorder.finish(batch.id, job.job_id, "failed") unless job.successfully_enqueued?
        nil
      rescue StandardError => e
        Recorder.finish(batch.id, job.job_id, "failed")
        e
      end

      def self.delete_slice(ids)
        Batch.transaction do
          JobRecord.where(batch_id: ids).delete_all
          Batch.where(id: ids).delete_all
        end
      end

      def self.check_description(value)
        return value if value.nil?

        unless value.is_a?(String) && value.length <= MAX_DESCRIPTION_LENGTH
          raise InvalidInput, "description must be a String of at most #{MAX_DESCRIPTION_LENGTH} characters"
        end

        value
      end

      def self.callback_name(klass)
        return nil if klass.nil?

        raise InvalidInput, "a callback must be a named Active Job class" unless klass.is_a?(Class) &&
                                                                                 klass < ActiveJob::Base && klass.name

        klass.name
      end

      private_class_method :build, :enqueue_all, :enqueue_error, :delete_slice, :check_older_than,
                           :check_description, :callback_name
    end
  end
end
