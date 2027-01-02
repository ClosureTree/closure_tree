# frozen_string_literal: true

require 'test_helper'

class NullifyTest < ActiveSupport::TestCase
  [User, SecondaryTag, MemoryTag].each do |model|
    test "#{model} detaches subtrees without rebuilding the surviving paths" do
      root = model.create!
      middle = root.children.create!
      sibling = root.children.create!
      child = middle.children.create!
      other = middle.children.create!
      leaf = child.children.create!

      queries = sql_queries { middle.destroy! }

      assert child.reload.root?
      assert other.reload.root?
      assert_equal [leaf, child], leaf.reload.self_and_ancestors.to_a
      assert_equal [root, sibling], root.reload.self_and_descendants.to_a
      assert_equal 1, leaf.depth
      refute model.hierarchy_class.where(ancestor_id: middle.id).exists?
      refute model.hierarchy_class.where(descendant_id: middle.id).exists?
      refute queries.any? { |query| query.match?(/\bINSERT INTO\b/i) }
    end
  end

  [ScopedItem, SecondaryTag, MemoryTag].each do |model|
    test "#{model} numbers detached children together with the roots" do
      root = model.create!
      middle = root.children.create!
      child = middle.children.create!
      other = middle.children.create!

      middle.destroy!

      assert_equal [0, 1, 2], model.roots.map(&:sort_order)
      assert_equal [child, other], model.roots.to_a - [root]
    end

    test "#{model} leaves the roots alone when a node without children is destroyed" do
      leaf = model.create!.children.create!

      queries = sql_queries { leaf.destroy! }

      refute queries.any? { |query| query.match?(/parent_id\W+IS NULL/i) }
    end
  end
end
