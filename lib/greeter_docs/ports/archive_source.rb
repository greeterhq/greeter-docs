# frozen_string_literal: true

module GreeterDocs
  # Ports of the hexagon: each module documents the one method an adapter
  # implements. Source errors are GreeterDocs::SourceError.
  module Ports
    # The archived OpenSpec changes of each repo.
    module ArchiveSource
      # @return [Domain::ArchiveListing]
      def archives = raise(NotImplementedError, "#{self.class}#archives")
    end
  end
end
