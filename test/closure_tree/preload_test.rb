# frozen_string_literal: true

require 'test_helper'

describe 'preloading tree associations' do
  def build_chain(klass)
    root = klass.create!(name: 'root')
    mid = klass.create!(name: 'mid', parent: root)
    leaf = klass.create!(name: 'leaf', parent: mid)
    [root, mid, leaf]
  end

  # Models with and without an order option, on PostgreSQL, MySQL and SQLite.
  [Tag, AdoptableTag, SecondaryTag, SecondaryAdoptableTag, MemoryTag, MemoryAdoptableTag].each do |klass|
    describe klass.name do
      %i[preload includes].each do |loader|
        it "can #{loader} self_and_ancestors, ordered by generations" do
          root, mid, leaf = build_chain(klass)

          records = klass.public_send(loader, :self_and_ancestors).where(id: [root.id, leaf.id]).index_by(&:id)

          assert records[leaf.id].association(:self_and_ancestors).loaded?
          assert_equal [leaf, mid, root], records[leaf.id].self_and_ancestors.to_a
          assert_equal [root], records[root.id].self_and_ancestors.to_a
          assert_equal %w[root mid leaf], records[leaf.id].ancestry_path
        end
      end
    end
  end

  [AdoptableTag, SecondaryAdoptableTag, MemoryAdoptableTag].each do |klass|
    describe klass.name do
      %i[preload includes].each do |loader|
        it "can #{loader} self_and_descendants, ordered by generations" do
          root, mid, leaf = build_chain(klass)

          records = klass.public_send(loader, :self_and_descendants).where(id: [root.id, leaf.id]).index_by(&:id)

          assert records[root.id].association(:self_and_descendants).loaded?
          assert_equal [root, mid, leaf], records[root.id].self_and_descendants.to_a
          assert_equal [leaf], records[leaf.id].self_and_descendants.to_a
        end
      end
    end
  end
end
