# frozen_string_literal: true

require 'bundler/gem_tasks'

task default: :test

desc 'Run the suite with padded_cell'
task :test do
  sh 'bundle', 'exec', 'padded_cell', '-j', '1', *Array(ENV['TEST'])
end

namespace :test do
  desc 'Run all test variants'
  task :all do
    rake = 'bin/rake'

    [['', ''], ['db_prefix_', ''], ['', '_db_suffix'], %w[abc_ _123]].each do |prefix, suffix|
      env = "DB_PREFIX=#{prefix} DB_SUFFIX=#{suffix}"
      raise unless system("#{rake} test #{env}")
    end
  end
end

require_relative 'test/dummy/config/application'

Rails.application.load_tasks
