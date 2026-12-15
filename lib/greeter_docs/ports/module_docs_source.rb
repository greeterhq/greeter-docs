# frozen_string_literal: true

module GreeterDocs
  # Ports of the hexagon: each module documents the one method an adapter
  # implements. Source errors are GreeterDocs::SourceError.
  module Ports
    module ModuleDocsSource
      # @return [Array<Domain::ModuleDoc>] one per module directory, in name
      #   order, each with the README text between BEGIN_TF_DOCS and END_TF_DOCS
      # @raise [SourceError] when a README or a marker is missing, or a module
      #   path leaves the clone
      def modules = raise(NotImplementedError, "#{self.class}#modules")
    end
  end
end
