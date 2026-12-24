# frozen_string_literal: true

require 'test_helper'

class PreloadTest < ActiveSupport::TestCase
  def build_chain(klass)
    root = klass.create!(name: 'root')
    mid = klass.create!(name: 'mid', parent: root)
    leaf = klass.create!(name: 'leaf', parent: mid)
    [root, mid, leaf]
  end

  [Tag, AdoptableTag, SecondaryTag, SecondaryAdoptableTag, MemoryTag, MemoryAdoptableTag].each do |klass|
    %i[preload includes].each do |loader|
      test "#{klass} can #{loader} self_and_ancestors, ordered by generations" do
        root, mid, leaf = build_chain(klass)

        records = klass.public_send(loader, :self_and_ancestors).where(id: [root.id, leaf.id]).index_by(&:id)

        assert records[leaf.id].association(:self_and_ancestors).loaded?
        assert_equal [leaf, mid, root], records[leaf.id].self_and_ancestors.to_a
        assert_equal [root], records[root.id].self_and_ancestors.to_a
        assert_equal %w[root mid leaf], records[leaf.id].ancestry_path
      end
    end
  end

  [Tag, UuidTag, SecondaryTag, MemoryTag].each do |klass|
    test "#{klass} builds ancestry paths even if a joined eager load returns ancestors root first" do
      root, mid, leaf = build_chain(klass)
      records = klass.eager_load(:self_and_ancestors)
                     .order(klass.hierarchy_class.arel_table[:generations].desc)
                     .index_by(&:id)

      assert_database_queries_count(0) do
        assert_equal %w[root mid leaf], records[leaf.id].ancestry_path
        assert_equal %w[root mid], records[mid.id].ancestry_path
        assert_equal [root.id, mid.id, leaf.id], records[leaf.id].ancestry_path(klass.primary_key)
      end
    end

    %i[preload includes].each do |loader|
      test "#{klass} can #{loader} descendants by generation then sibling order for overlapping trees" do
        root, mid, leaf = build_chain(klass)
        sibling = klass.new(name: 'alpha')
        klass._ct.order_is_numeric? ? root.prepend_child(sibling) : sibling.update!(parent: root)

        assert_equal [root, sibling, mid, leaf], root.reload.self_and_descendants.to_a
        assert_database_queries_count(3) do
          records = klass.public_send(loader, :self_and_descendants).where(klass.primary_key => [root.id, mid.id]).index_by(&:id)

          assert records[root.id].association(:self_and_descendants).loaded?
          assert_equal [root, sibling, mid, leaf], records[root.id].self_and_descendants.to_a
          assert_equal [mid, leaf], records[mid.id].self_and_descendants.to_a
        end
      end
    end
  end

  [AdoptableTag, SecondaryAdoptableTag, MemoryAdoptableTag].each do |klass|
    %i[preload includes].each do |loader|
      test "#{klass} can #{loader} self_and_descendants, ordered by generations" do
        root, mid, leaf = build_chain(klass)

        records = klass.public_send(loader, :self_and_descendants).where(id: [root.id, leaf.id]).index_by(&:id)

        assert records[root.id].association(:self_and_descendants).loaded?
        assert_equal [root, mid, leaf], records[root.id].self_and_descendants.to_a
        assert_equal [leaf], records[leaf.id].self_and_descendants.to_a
      end
    end
  end
end
