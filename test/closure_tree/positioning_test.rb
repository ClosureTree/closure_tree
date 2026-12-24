# frozen_string_literal: true

require 'test_helper'
require 'positioning'

class PositioningTest < ActiveSupport::TestCase
  class PositionedLabel < ApplicationRecord
    self.table_name = Label.table_name
    has_closure_tree parent_column_name: 'mother_id', order: :column_whereby_ordering_is_inferred
    positioned on: :parent, column: :column_whereby_ordering_is_inferred
  end

  class PositionedSecondaryTag < SecondaryRecord
    self.table_name = SecondaryTag.table_name
    has_closure_tree order: :sort_order
    positioned on: :parent, column: :sort_order
  end

  class PositionedMemoryTag < LiteRecord
    self.table_name = MemoryTag.table_name
    has_closure_tree order: :sort_order
    positioned on: :parent, column: :sort_order
  end

  [PositionedLabel, PositionedSecondaryTag, PositionedMemoryTag].each do |model|
    test "#{model} appends detached children to the roots in position order without rebuilding subtrees" do
      root = model.create!(name: 'root')
      middle = root.children.create!(name: 'middle')
      sibling = root.children.create!(name: 'sibling')
      child = middle.children.create!(name: 'child')
      first = middle.children.create!(name: 'first', model._ct.order_column_sym => :first)
      leaf = child.children.create!(name: 'leaf')

      queries = sql_queries { middle.destroy! }

      assert_equal [root, first, child], model.roots.to_a
      assert_equal [1, 2, 3], model.roots.map(&:order_value)
      assert_equal 1, sibling.reload.order_value
      assert_equal [leaf, child], leaf.reload.self_and_ancestors.to_a
      refute queries.any? { |query| query.match?(/\bINSERT INTO\b/i) }
    end
  end

  test 'removing a root closes its gap and appends its children after the surviving roots' do
    root = PositionedMemoryTag.create!
    other = PositionedMemoryTag.create!
    child = root.children.create!

    root.destroy!

    assert_equal [other, child], PositionedMemoryTag.roots.to_a
    assert_equal [1, 2], PositionedMemoryTag.roots.pluck(:sort_order)
  end

  class PositionedItem < ApplicationRecord
    self.table_name = ScopedItem.table_name
    has_closure_tree order: :sort_order, dependent: :adopt
    positioned on: [:user_id, :parent], column: :sort_order
  end

  test 'adoption appends to each destination list and keeps the hierarchy intact' do
    root = PositionedItem.create!(user_id: 1)
    middle = root.children.create!(user_id: 1)
    sibling = root.children.create!(user_id: 1)
    child = middle.children.create!(user_id: 1)
    other = middle.children.create!(user_id: 2)
    leaf = child.children.create!(user_id: 1)

    middle.destroy!

    assert_equal [sibling, child], root.reload.children.where(user_id: 1).to_a
    assert_equal [1, 2], [sibling, child].map { |node| node.reload.sort_order }
    assert_equal root, other.reload.parent
    assert_equal 1, other.sort_order
    assert_equal [leaf, child, root], leaf.reload.self_and_ancestors.to_a
  end

  class UserOrderedItem < ApplicationRecord
    self.table_name = ScopedItem.table_name
    has_closure_tree order: :sort_order
    positioned on: :user_id, column: :sort_order
    before_update { raise 'unrelated lists should still be nullified in bulk' }
  end

  test 'positioning outside the parent scope does not enable child save callbacks' do
    root = UserOrderedItem.create!(user_id: 1)
    child = root.children.create!(user_id: 1)

    root.destroy!

    assert child.reload.root?
    assert_equal 1, child.sort_order
  end

  test 'rebuild! preserves imported positions and moving between parents updates both lists' do
    root = PositionedMemoryTag.create!(name: 'root')
    last = root.children.create!(name: 'z')
    first = root.children.create!(name: 'a')
    PositionedMemoryTag.hierarchy_class.delete_all
    PositionedMemoryTag.heal_sort_order_column!(name: :asc)
    PositionedMemoryTag.rebuild!

    assert_equal [first, last], root.reload.children.to_a
    assert_equal [1, 2], root.children.pluck(:sort_order)
    first.reload.update!(parent: last)
    assert_equal 1, last.reload.sort_order
    assert_equal 1, first.reload.sort_order
    assert_equal [last, root], first.ancestors.to_a
  end
end
