# frozen_string_literal: true

require 'active_support/concern'

module ClosureTree
  module HierarchyMaintenance
    extend ActiveSupport::Concern

    included do
      validate :_ct_validate
      before_save :_ct_before_save
      # The model's own after_create and after_update callbacks may save or reload
      # the record, which replaces saved_changes. after_create and after_update
      # would prepend and run in definition order, so append to run before them.
      set_callback :create, :after, :_ct_remember_saved_changes
      set_callback :update, :after, :_ct_remember_saved_changes
      after_save :_ct_after_save
      # Prepended after the line above, so that it also wraps _ct_after_save.
      around_save :_ct_around_save, prepend: true
      before_destroy :_ct_before_destroy
    end

    def _ct_skip_cycle_detection!
      @_ct_skip_cycle_detection = true
    end

    def _ct_skip_sort_order_maintenance!
      ActiveSupport::Deprecation.new.warn(
        '_ct_skip_sort_order_maintenance! is deprecated and will be removed in the next major version. ' \
        'Sort order maintenance is now handled automatically.'
      )
    end

    def _ct_validate
      if !(defined? @_ct_skip_cycle_detection) &&
         !new_record? && # don't validate for cycles if we're a new record
         changes[_ct.parent_column_name] && # don't validate for cycles if we didn't change our parent
         parent.present? && # don't validate if we're root
         _ct_parent_creates_cycle?
        errors.add(_ct.parent_column_sym,
                   I18n.t('closure_tree.loop_error', default: 'You cannot add an ancestor as a descendant'))
      end
    end

    private def _ct_parent_creates_cycle?
      return true if parent == self

      # Normally the reflexive row proves that the parent's hierarchy exists.
      # Fixtures and bulk imports may have inserted only the adjacency list.
      ids = hierarchy_class.where(descendant_id: parent._ct_id, ancestor_id: [_ct_id, parent._ct_id])
                           .pluck(:ancestor_id)
      return ids.include?(_ct_id) if ids.any?

      seen = Set[self]
      node = parent
      while node
        return true unless seen.add?(node)

        node = node.parent
      end
      false
    end

    # Forgets what an earlier save left behind when it failed before _ct_after_save.
    def _ct_around_save
      # A save from within the callbacks of another one. A dup made there has its own id.
      return yield if @_ct_saving == object_id

      begin
        @_ct_saving = object_id
        @was_new_record = @_ct_saved_changes = nil
        yield
      ensure
        @_ct_saving = nil
      end
    end

    def _ct_before_save
      # Still set if this is a save from within the callbacks of the first one.
      @was_new_record ||= new_record?
      true # don't cancel the save
    end

    def _ct_remember_saved_changes
      @_ct_saved_changes = (@_ct_saved_changes || {}).merge(saved_changes) do |_, (was, _), (_, now)|
        [was, now]
      end
    end

    # Changes the hierarchy doesn't reflect yet, including those of an outer save.
    def _ct_saved_changes
      @_ct_saved_changes || {}
    end

    def _ct_after_save
      return true if @_ct_detaching

      if _ct_saved_changes[_ct.parent_column_name.to_s] || @was_new_record
        rebuild!
      elsif _ct.order_is_numeric?
        if _ct.scope_changed?(self)
          # Scope changed without parent change - reorder old scope's siblings
          _ct_reorder_prior_siblings_if_parent_changed
          _ct_reorder_siblings
        elsif (positions = _ct_saved_changes[_ct.order_column_sym.to_s])
          # A partial reorder (position >= min) would exclude a NULL position.
          min = positions.min unless positions.include?(nil)
          _ct_reorder_siblings(min&.negative? ? nil : min)
        end
      end
      if _ct_saved_changes[_ct.parent_column_name.to_s] && !@was_new_record
        # Resetting the ancestral collections addresses
        # https://github.com/mceachen/closure_tree/issues/68
        ancestor_hierarchies.reload
        self_and_ancestors.reload
      end
      @was_new_record = false # we aren't new anymore.
      @_ct_saved_changes = nil
      true # don't cancel anything.
    end

    def _ct_before_destroy
      _ct.with_advisory_lock(self) do
        dependent = _ct.options[:dependent]
        _ct_adopt_children_to_grandparent if dependent == :adopt
        # Rails' :delete_all skips child callbacks, so it only handles direct
        # children. Capture deeper descendants before deleting their paths.
        if dependent == :delete_all
          deeper = hierarchy_class.where(ancestor_id: _ct_id).where('generations > 1')
                                  .order(generations: :desc).pluck(:generations, :descendant_id)
        end
        delete_hierarchy_references(preserve_subtrees: dependent == :nullify)
        _ct_delete_deeper_descendants(deeper) if deeper
        if dependent == :nullify && _ct.positioned_by_parent?
          # Rails' bulk nullification skips the callbacks that assign root positions.
          children.scope.each { |child| child._ct_detach_for_destroy! }
        elsif dependent == :nullify && _ct.order_is_numeric?
          # The children become roots with the positions they had below this node.
          detached = children.update_all(_ct.parent_column_name => nil)
          _ct.reorder_with_parent_id(nil, nil, _ct.scope_values_from_instance(self)) if detached.positive?
        end
      end
      true # don't prevent destruction
    end

    private def _ct_delete_deeper_descendants(rows)
      # Delete leaves first for self-referential foreign keys. Bound the
      # number of parameters per statement even for very wide trees.
      rows.chunk(&:first).each do |_, level|
        level.each_slice(1000) do |batch|
          _ct.model_class.where(_ct.model_class.primary_key => batch.map(&:last)).delete_all
        end
      end
    end

    protected def _ct_detach_for_destroy!
      # The parent's set-based delete already removed all incoming paths.
      # Run positioning's update callbacks without recursively rebuilding this subtree.
      @_ct_detaching = true
      update_attribute!(:parent, nil)
    ensure
      @_ct_detaching = false
    end

    private def _ct_adopt_children_to_grandparent
      if _ct.positioned_by_parent?
        # Let positioning append children to the destination list in sibling order.
        return children.scope.each { |child| child.update_attribute!(:parent, parent) }
      end

      grandparent_id = read_attribute(_ct.parent_column_name)
      children_ids = self.class.where(_ct.parent_column_name => id).pluck(:id)

      return if children_ids.empty?

      # Update all children's parent_id in a single query
      self.class.where(id: children_ids).update_all(_ct.parent_column_name => grandparent_id)

      # Rebuild hierarchy for each child
      self.class.where(id: children_ids).reorder(nil).find_each(&:rebuild!)
    end

    def rebuild!(called_by_rebuild = false)
      _ct.with_advisory_lock(self) do
        delete_hierarchy_references unless (defined? @was_new_record) && @was_new_record
        hierarchy_class.create!(ancestor: self, descendant: self, generations: 0)
        unless root?
          _ct.connection.execute <<-SQL.squish
            INSERT INTO #{_ct.quoted_hierarchy_table_name}
              (ancestor_id, descendant_id, generations)
            SELECT x.ancestor_id, #{_ct.quote(_ct_id)}, x.generations + 1
            FROM #{_ct.quoted_hierarchy_table_name} x
            WHERE x.descendant_id = #{_ct.quote(_ct_parent_id)}
          SQL
        end

        if _ct.order_is_numeric?
          _ct_reorder_prior_siblings_if_parent_changed
          # Prevent double-reordering of siblings:
          _ct_reorder_siblings unless called_by_rebuild
        end

        # Batches use primary key order. Apply sibling ordering once, after
        # rebuilding the children, without loading the whole collection.
        had_children = false
        children.reorder(nil).find_each do |child|
          had_children = true
          child.rebuild!(true)
        end
        _ct_reorder_children if _ct.order_is_numeric? && had_children
      end
    end

    def delete_hierarchy_references(preserve_subtrees: false)
      _ct.with_advisory_lock(self) do
        # The crazy double-wrapped sub-subselect works around MySQL's limitation of subselects on the same table that is being mutated.
        # It shouldn't affect performance of postgresql.
        # See http://dev.mysql.com/doc/refman/5.0/en/subquery-errors.html
        # Also: PostgreSQL doesn't support INNER JOIN on DELETE, so we can't use that.

        hierarchy_table = hierarchy_class.arel_table
        delete_query = _ct.build_hierarchy_delete_query(hierarchy_table, id)
        if preserve_subtrees
          # Nullifying the children only breaks paths through this node. Paths
          # within each surviving subtree keep their original generation counts.
          ancestors = hierarchy_class.where(descendant_id: id).pluck(:ancestor_id)
          delete_query.where(hierarchy_table[:ancestor_id].in(ancestors))
        end
        _ct.connection.execute(_ct.to_sql_with_connection(delete_query))
      end
    end

    class_methods do
      # Rebuilds the hierarchy table based on the parent_id column in the database.
      # Note that the hierarchy table will be truncated.
      def rebuild!
        _ct.with_advisory_lock do
          cleanup!
          roots.reorder(nil).find_each(&:rebuild!)
        end
        nil
      end

      def cleanup!
        hierarchy_table = hierarchy_class.arel_table

        %i[descendant_id ancestor_id].each do |foreign_key|
          alias_name = "#{foreign_key.to_s.split('_').first}s"
          # Rails 8.2 made Arel::Table.new keyword-only; the model's own arel_table
          # is equivalent and works across all supported Rails versions.
          alias_table = arel_table.alias(alias_name)
          arel_join = hierarchy_table.join(alias_table, Arel::Nodes::OuterJoin)
                                     .on(alias_table[primary_key].eq(hierarchy_table[foreign_key]))
                                     .join_sources

          lonely_childs = hierarchy_class.joins(arel_join).where(alias_table[primary_key].eq(nil))
          ids = lonely_childs.pluck(foreign_key)

          hierarchy_class.where(hierarchy_table[foreign_key].in(ids)).delete_all
        end
      end
    end
  end
end
