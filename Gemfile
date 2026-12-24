# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

gem 'dotenv'

gem 'railties', '~> 8.1.0'

platforms :mri, :truffleruby do
  # Database adapters
  gem 'mysql2'
  gem 'pg'
  gem 'sqlite3'
end

# Testing gems
group :test do
  gem 'minitest-mock'
  gem 'padded_cell', '~> 0.5.1', require: false
end

# Development gems
group :development do
  gem 'rubocop', require: false
end
