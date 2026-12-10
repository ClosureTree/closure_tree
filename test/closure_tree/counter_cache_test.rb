# frozen_string_literal: true

require 'test_helper'

describe 'counter_cache' do
  before do
    CountedTag.delete_all
    CountedTag.hierarchy_class.delete_all
  end

  def counts
    CountedTag.order(:name).pluck(:name, :counted_tags_count).to_h
  end

  it 'passes the option to the parent association' do
    assert_equal 'counted_tags_count', CountedTag.reflect_on_association(:parent).counter_cache_column
    assert_nil Tag.reflect_on_association(:parent).counter_cache_column
  end

  it 'counts children when they are created' do
    root = CountedTag.create!(name: 'root')
    root.children.create!(name: 'a')
    CountedTag.create!(name: 'b', parent: root)
    root.add_child(CountedTag.new(name: 'c'))

    assert_equal 3, root.reload.counted_tags_count
    assert_equal root.children.count, root.counted_tags_count
  end

  it 'moves the count when a node changes parent' do
    p1 = CountedTag.create!(name: 'p1')
    p2 = CountedTag.create!(name: 'p2')
    child = CountedTag.create!(name: 'child', parent: p1)
    assert_equal({ 'child' => 0, 'p1' => 1, 'p2' => 0 }, counts)

    child.update!(parent: p2)
    assert_equal({ 'child' => 0, 'p1' => 0, 'p2' => 1 }, counts)

    child.update!(parent: nil)
    assert_equal({ 'child' => 0, 'p1' => 0, 'p2' => 0 }, counts)
  end

  it 'lowers the count when a child is destroyed' do
    root = CountedTag.create!(name: 'root')
    child = root.children.create!(name: 'a')
    child.destroy!

    assert_equal 0, root.reload.counted_tags_count
  end

  it 'moves the count to the grandparent when dependent: :adopt destroys a node' do
    p1 = CountedTag.create!(name: 'p1')
    p2 = CountedTag.create!(name: 'p2', parent: p1)
    CountedTag.create!(name: 'c1', parent: p2)
    CountedTag.create!(name: 'c2', parent: p2)
    assert_equal({ 'c1' => 0, 'c2' => 0, 'p1' => 1, 'p2' => 2 }, counts)

    p2.destroy!

    assert_equal({ 'c1' => 0, 'c2' => 0, 'p1' => 2 }, counts)
    assert_equal p1.children.count, p1.reload.counted_tags_count
  end

  it 'keeps the count right when dependent: :adopt destroys a root' do
    root = CountedTag.create!(name: 'root')
    CountedTag.create!(name: 'c1', parent: root)

    root.destroy!

    assert_equal({ 'c1' => 0 }, counts)
  end

  it 'keeps the count right with concurrent creates' do
    skip('SQLite does not support concurrent writes') if sqlite?

    root = CountedTag.create!(name: 'root')
    Parallel.each(1..20, in_threads: 5) do |i|
      ActiveRecord::Base.connection_pool.with_connection do
        CountedTag.create!(name: "child #{i}", parent_id: root.id)
      end
    end

    assert_equal 20, root.children.count
    assert_equal 20, root.reload.counted_tags_count
  end
end
