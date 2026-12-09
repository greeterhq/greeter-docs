# frozen_string_literal: true

module GreeterDocs
  # Ports of the hexagon: each module documents the one method an adapter
  # implements. Source errors are GreeterDocs::SourceError.
  module Ports
    # The Wave 1 exit criteria and their evidence.
    module EvidenceSource
      # @return [Array<Domain::EvidenceRow>] in file order
      def evidence = raise(NotImplementedError, "#{self.class}#evidence")
    end
  end
end
