# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

gem 'dotenv'

if ENV['RAILS_VERSION'] == 'edge'
  github 'rails/rails', branch: 'main' do
    gem 'activerecord'
    gem 'railties'
  end
else
  gem 'railties', '~> 8.1.0'
end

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
  gem 'positioning', '~> 0.5.1', require: false
end

# Development gems
group :development do
  gem 'rubocop', require: false
end
