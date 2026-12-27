# frozen_string_literal: true

require 'test_helper'

class NestedSaveTest < ActiveSupport::TestCase
  module SavingCallbacks
    extend ActiveSupport::Concern

    included do
      has_closure_tree order: :sort_order, numeric_order: true
      after_create { update!(name: "#{name} created") }
      after_update { update!(name: "#{name} moved") if saved_change_to_parent_id? }
    end
  end

  module ReloadingCallback
    extend ActiveSupport::Concern

    included do
      has_closure_tree order: :sort_order, numeric_order: true
      after_update { reload }
    end
  end

  class SavingTag < ApplicationRecord
    self.table_name = ScopedItem.table_name
    include SavingCallbacks
  end

  class SavingSecondaryTag < SecondaryRecord
    self.table_name = SecondaryTag.table_name
    include SavingCallbacks
  end

  class SavingMemoryTag < LiteRecord
    self.table_name = MemoryTag.table_name
    include SavingCallbacks
  end

  class ReloadingTag < ApplicationRecord
    self.table_name = ScopedItem.table_name
    include ReloadingCallback
  end

  class ReloadingSecondaryTag < SecondaryRecord
    self.table_name = SecondaryTag.table_name
    include ReloadingCallback
  end

  class ReloadingMemoryTag < LiteRecord
    self.table_name = MemoryTag.table_name
    include ReloadingCallback
  end

  class FailingTag < ApplicationRecord
    self.table_name = ScopedItem.table_name
    attr_accessor :failing

    has_closure_tree order: :sort_order, numeric_order: true
    after_create { raise 'failed' if failing }
    after_update { raise 'failed' if failing }
  end

  [SavingTag, SavingSecondaryTag, SavingMemoryTag].each do |model|
    test "#{model} adds a node that is saved again in after_create" do
      root = model.create!(name: 'root')
      child = root.children.create!(name: 'child')
      leaf = child.children.create!(name: 'leaf')

      assert_equal 'leaf created', leaf.reload.name
      assert_equal [leaf, child, root], leaf.self_and_ancestors.to_a
      assert_equal [root, child, leaf], root.reload.self_and_descendants.to_a
      assert_equal 6, model.hierarchy_class.count
    end
  end

  [SavingTag, SavingSecondaryTag, SavingMemoryTag,
   ReloadingTag, ReloadingSecondaryTag, ReloadingMemoryTag].each do |model|
    test "#{model} moves a node that is saved again or reloaded in after_update" do
      from = model.create!(name: 'from')
      to = model.create!(name: 'to')
      node = from.children.create!(name: 'node')
      sibling = from.children.create!(name: 'sibling')
      leaf = node.children.create!(name: 'leaf')

      node.update!(parent: to)

      assert_equal [leaf, node, to], leaf.reload.self_and_ancestors.to_a
      assert_equal [sibling], from.reload.descendants.to_a
      assert_equal [node, leaf], to.reload.descendants.to_a
      assert_equal 0, sibling.reload.sort_order
    end
  end

  test 'a move that failed in a callback is not repeated by the next save' do
    from, to, other = %w[from to other].map { |name| FailingTag.create!(name: name) }
    node = from.children.create!(name: 'node')

    node.failing = true
    assert_raises(RuntimeError) { node.update!(parent: to) }
    node.failing = false
    node.reload
    FailingTag.find(node.id).update!(parent: other)
    node.update!(name: 'renamed')

    assert_equal [other], FailingTag.find(node.id).ancestors.to_a
  end

  test 'a node whose after_create failed in an open transaction can be moved after a rebuild' do
    from, to = %w[from to].map { |name| FailingTag.create!(name: name) }
    node = from.children.build(name: 'node', failing: true)

    FailingTag.transaction { assert_raises(RuntimeError) { node.save! } }
    FailingTag.rebuild!
    node.failing = false
    node.update!(parent: to)

    assert_equal [to], FailingTag.find(node.id).ancestors.to_a
  end
end
