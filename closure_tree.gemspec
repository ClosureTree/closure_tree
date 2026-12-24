# frozen_string_literal: true

require_relative 'lib/closure_tree/version'

Gem::Specification.new do |gem|
  gem.name        = 'closure_tree'
  gem.version     = ClosureTree::VERSION
  gem.authors     = ['Matthew McEachen', 'Abdelkader Boudih']
  gem.email       = %w[matthew+github@mceachen.org terminale@gmail.com]
  gem.homepage    = 'https://github.com/ClosureTree/closure_tree/'

  gem.summary     = 'Easily and efficiently make your ActiveRecord model support hierarchies'
  gem.license     = 'MIT'

  gem.metadata = {
    'bug_tracker_uri' => 'https://github.com/ClosureTree/closure_tree/issues',
    'changelog_uri' => 'https://github.com/ClosureTree/closure_tree/blob/master/CHANGELOG.md',
    'documentation_uri' => "https://www.rubydoc.info/gems/closure_tree/#{gem.version}",
    'homepage_uri' => 'https://closuretree.github.io/closure_tree/',
    'source_code_uri' => 'https://github.com/ClosureTree/closure_tree',
    'rubygems_mfa_required' => 'true'
  }

  gem.files = Dir.glob('{lib}/**/*') + Dir.glob('bin/*') + %w[README.md CHANGELOG.md MIT-LICENSE closure_tree.gemspec]

  gem.required_ruby_version = '>= 4.0'

  gem.add_dependency 'activerecord', '>= 8.1'
  gem.add_dependency 'with_advisory_lock', '>= 8.0.0'
  gem.add_dependency 'zeitwerk', '~> 2.7'

  gem.add_development_dependency 'parallel'
end
