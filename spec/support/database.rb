# frozen_string_literal: true

# A SQLite file in a temporary folder with a busy timeout, so threads can share it.
module SpecDatabase
  # Connects to a new database file and runs the package migration.
  def self.setup
    @directory = Dir.mktmpdir("batch-tracker-spec")
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.join(@directory, "spec.sqlite3"),
                                            timeout: 5000, pool: 20)
    ActiveRecord::Migration.verbose = false
    Trysac::ActivejobBatchTracker::BatchTracker::Migration.migrate(:up)
  end

  # Closes the connections and removes the temporary folder.
  def self.teardown
    ActiveRecord::Base.connection_pool.disconnect!
    FileUtils.remove_entry(@directory)
  end
end
