# frozen_string_literal: true

class CountedTag < ApplicationRecord
  has_closure_tree dependent: :adopt, counter_cache: true
end
