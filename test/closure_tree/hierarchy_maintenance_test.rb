# frozen_string_literal: true

require 'test_helper'

describe ClosureTree::HierarchyMaintenance do
  describe 'cycle validation without hierarchy fixtures' do
    it 'rejects self and descendants even before the hierarchy is populated' do
      MemoryTag.insert_all!([
        { id: 1, name: 'root', parent_id: nil },
        { id: 2, name: 'mid', parent_id: 1 },
        { id: 3, name: 'leaf', parent_id: 2 }
      ])

      root = MemoryTag.find(1)
      [1, 3].each do |parent_id|
        refute root.update(parent_id:)
        assert root.errors[:parent_id].present?
      end
      assert_nil root.reload.parent_id
    end
  end

  describe '.rebuild!' do
    it 'batches ordered roots and children without discarding a scoped order' do
      ActiveRecord.stub(:error_on_ignored_order, true) do
        root = MemoryTag.create!(name: 'root')
        last = root.children.create!(name: 'last')
        first = root.prepend_child(MemoryTag.new(name: 'first'))
        MemoryTag.rebuild!
        assert_equal [root, first, last], root.reload.self_and_descendants.to_a
      end
    end

    it 'does not cache an empty child collection when numbering a new parent' do
      parent = Label.create!(name: 'parent')
      refute parent.children.loaded?
      child = Label.create!(name: 'child', mother_id: parent.id)
      assert_equal [child], parent.children.to_a
      parent.destroy!
      refute Label.exists?(child.id)
    end

    it 'rebuild tree' do
      20.times do |counter|
        Metal.create(value: "Nitro-#{counter}", parent: Metal.all.sample)
      end
      hierarchy_count = MetalHierarchy.count
      assert_operator hierarchy_count, :>, (20 * 2) - 1 # shallowest-possible case, where all children use the first root
      MetalHierarchy.delete_all
      Metal.rebuild!
      assert_equal MetalHierarchy.count, hierarchy_count
    end
  end

  describe '#_ct_after_save' do
    it 'does not raise when updating a node with non-numeric order column' do
      tag = Tag.create!(name: 'Alpha')
      tag.update!(name: 'Beta')
      assert_equal 'Beta', tag.reload.name
    end
  end

  describe '.cleanup!' do
    before do
      @parent = Metal.create(value: 'parent metal')
      @child = Metal.create(value: 'child metal', parent: @parent)
      MetalHierarchy.delete_all
      Metal.rebuild!
    end

    describe 'when an element is deleted' do
      it 'should delete the child hierarchies' do
        @child.delete

        Metal.cleanup!

        assert_empty MetalHierarchy.where(descendant_id: @child.id)
        assert_empty MetalHierarchy.where(ancestor_id: @child.id)
      end

      it 'should not delete the parent hierarchies' do
        @child.delete
        Metal.cleanup!
        assert_equal 1, MetalHierarchy.where(ancestor_id: @parent.id).size
      end

      it 'should not delete other hierarchies' do
        other_parent = Metal.create(value: 'other parent metal')
        other_child = Metal.create(value: 'other child metal', parent: other_parent)
        Metal.rebuild!

        @child.delete
        Metal.cleanup!

        assert_equal 2, MetalHierarchy.where(ancestor_id: other_parent.id).size
        assert_equal 2, MetalHierarchy.where(descendant_id: other_child.id).size
      end
    end
  end
end
