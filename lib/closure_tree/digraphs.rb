# frozen_string_literal: true

module ClosureTree
  module Digraphs
    extend ActiveSupport::Concern

    def to_dot_digraph
      self.class.to_dot_digraph(self_and_descendants)
    end

    # override this method in your model class if you want a different digraph label.
    def to_digraph_label
      _ct.has_name? ? read_attribute(_ct.name_column) : to_s
    end

    class_methods do
      # Renders the given scope as a DOT digraph, suitable for rendering by Graphviz
      def to_dot_digraph(tree_scope)
        id_to_instance = tree_scope.each_with_object({}) do |ea, h|
          h[ea.id] = ea
        end
        output = StringIO.new
        output << "digraph G {\n"
        tree_scope.each do |ea|
          output << "  \"#{ea._ct_parent_id}\" -> \"#{ea._ct_id}\"\n" if id_to_instance.key? ea._ct_parent_id
          # Escape what would break the quoted label, and keep the DOT escapes that are already in it, like \n.
          label = ea.to_digraph_label.to_s.gsub(/\\.|["\\]/m) { |s| s.size == 1 ? "\\#{s}" : s }
          output << "  \"#{ea._ct_id}\" [label=\"#{label}\"]\n"
        end
        output << "}\n"
        output.string
      end
    end
  end
end
