# frozen_string_literal: true

require 'active_support/concern'

module ClosureTree
  module Model
    extend ActiveSupport::Concern

    # Delegate to the Support instance on the class:
    def _ct
      self.class._ct
    end

    # Returns true if this node has no parents.
    def root?
      # Accessing the parent will fetch that row from the database,
      # so if we are persisted, just check that the parent_id column is nil.
      persisted? ? _ct_parent_id.nil? : parent.nil?
    end

    # Returns true if this node has a parent, and is not a root.
    def child?
      !root?
    end

    # Returns true if this node has no children.
    def leaf?
      children.empty?
    end

    # Returns the farthest ancestor, or self if +root?+
    def root
      return self_and_ancestors.where(_ct.parent_column_name.to_sym => nil).first unless new_record?

      # New records have no closure rows. Walk only the in-memory part of
      # the path, then use the usual single query for the persisted subtree.
      seen = Set.new.compare_by_identity
      node = self
      while node.new_record?
        return nil unless seen.add?(node)

        ancestor = node.parent
        return node unless ancestor

        node = ancestor
      end
      node.root
    end

    def leaves
      self_and_descendants.leaves
    end

    def depth
      ancestor_hierarchies.size - 1
    end

    alias level depth

    # enumerable of ancestors, immediate parent is first, root is last.
    def ancestors
      without_self(self_and_ancestors)
    end

    def ancestor_ids
      _ct.ids_from(ancestors)
    end

    def self_and_ancestors_ids
      _ct.ids_from(self_and_ancestors)
    end

    # Returns an array, root first, of self_and_ancestors' values of the +to_s_column+, which defaults
    # to the +name_column+.
    # (so child.ancestry_path == +%w{grandparent parent child}+
    def ancestry_path(to_s_column = _ct.name_column)
      nodes = self_and_ancestors.to_a
      # A joined eager load uses the outer query's order, not the association's.
      # Follow the loaded parent keys without fetching each parent separately.
      unless nodes.each_cons(2).all? { |node, ancestor| node._ct_parent_id == ancestor._ct_id }
        by_id = nodes.index_by(&:_ct_id)
        chain = []
        next_id = _ct_id
        while (node = by_id.delete(next_id))
          chain << node
          next_id = node._ct_parent_id
        end
        nodes = chain if by_id.empty? # A scoped association may omit intermediate nodes.
      end
      nodes.reverse_each.map { |node| node.send(to_s_column.to_sym) }
    end

    def child_ids
      _ct.ids_from(children)
    end

    def descendants
      without_self(self_and_descendants)
    end

    def self_and_descendant_ids
      _ct.ids_from(self_and_descendants)
    end

    def descendant_ids
      _ct.ids_from(descendants)
    end

    def self_and_siblings
      scope = _ct.base_class.where(_ct.parent_column_sym => _ct_parent_id)
      scope = _ct.apply_scope_conditions(scope, self)
      _ct.scope_with_order(scope)
    end

    def siblings
      without_self(self_and_siblings)
    end

    def sibling_ids
      _ct.ids_from(siblings)
    end

    # node's parent is this record
    def parent_of?(node)
      self == node.parent
    end

    # node's root is this record
    def root_of?(node)
      self == node.root
    end

    # node's ancestors include this record
    def ancestor_of?(node)
      node.ancestors.include? self
    end

    # node is record's ancestor
    def descendant_of?(node)
      ancestors.include? node
    end

    # node is record's parent
    def child_of?(node)
      parent == node
    end

    # node and record have a same root
    def family_of?(node)
      root == node.root
    end

    # Alias for appending to the children collection.
    # You can also add directly to the children collection, if you'd prefer.
    def add_child(child_node)
      children << child_node
      child_node
    end

    def _ct_parent_id
      read_attribute(_ct.parent_column_sym)
    end

    def _ct_quoted_parent_id
      _ct.quoted_value(_ct_parent_id)
    end

    def _ct_id
      read_attribute(_ct.model_class.primary_key)
    end

    def _ct_quoted_id
      _ct.quoted_value(_ct_id)
    end
  end
end
