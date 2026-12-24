# frozen_string_literal: true

require 'test_helper'

class DeleteAllTest < ActiveSupport::TestCase
  class BulkTag < ApplicationRecord
    self.table_name = Tag.table_name
    has_closure_tree dependent: :delete_all
    before_destroy { DestroyedTag.create!(name: name) }
  end

  class BulkSecondaryTag < SecondaryRecord
    self.table_name = SecondaryTag.table_name
    has_closure_tree dependent: :delete_all
  end

  class BulkMemoryTag < LiteRecord
    self.table_name = MemoryTag.table_name
    has_closure_tree dependent: :delete_all
  end

  [BulkTag, BulkSecondaryTag, BulkMemoryTag].each do |model|
    test "#{model} deletes the entire subtree without destroying descendants or touching siblings" do
      root = model.create!(name: 'root')
      middle = root.children.create!(name: 'middle')
      sibling = root.children.create!(name: 'sibling')
      child = middle.children.create!(name: 'child')
      child.children.create!(name: 'leaf')
      sibling_child = sibling.children.create!(name: 'sibling_child')

      middle.destroy!
      assert_equal [root, sibling, sibling_child], model.order(:id).to_a
      assert_equal [sibling_child, sibling, root], sibling_child.reload.self_and_ancestors.to_a
      assert_equal 6, model.hierarchy_class.count
      assert_equal ['middle'], DestroyedTag.pluck(:name) if model == BulkTag
    end
  end
end
