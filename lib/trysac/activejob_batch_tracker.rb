# frozen_string_literal: true

require_relative "activejob_batch_tracker/version"
require_relative "activejob_batch_tracker/blank_input_error"
require_relative "activejob_batch_tracker/text"

# The namespace of the Trysac factory's Ruby libraries.
module Trysac
  # Groups Active Job jobs in batches with progress, success, failure and completion callbacks, on any queue adapter
  module ActivejobBatchTracker
  end
end
