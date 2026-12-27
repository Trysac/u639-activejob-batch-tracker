# frozen_string_literal: true

module Trysac
  module ActivejobBatchTracker
    module BatchTracker
      # Maximum length of an error message.
      MAX_MESSAGE_LENGTH = 200

      # Base class of every error of this library; `code` is stable and machine readable.
      class Error < StandardError
        # @return [String] the stable error code
        attr_reader :code

        # @param message [String, nil] a short message, cut at 200 characters
        # @param code [String] the machine-readable code
        def initialize(message = nil, code: "batch_tracker_error")
          @code = code
          super((message || "batch tracker error").to_s[0, MAX_MESSAGE_LENGTH])
        end
      end

      # Raised when jobs are added to a batch that is closed.
      class ClosedBatch < Error
        # @param message [String] a short message
        def initialize(message = "the batch is closed and accepts no more jobs")
          super(message, code: "closed_batch")
        end
      end

      # Raised when an argument is invalid or over a named limit.
      class InvalidInput < Error
        # @param message [String] a short message
        def initialize(message = "invalid input")
          super(message, code: "invalid_input")
        end
      end
    end
  end
end
