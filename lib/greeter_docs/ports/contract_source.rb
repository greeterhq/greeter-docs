# frozen_string_literal: true

module GreeterDocs
  # Ports of the hexagon: each module documents the one method an adapter
  # implements. Source errors are GreeterDocs::SourceError.
  module Ports
    module ContractSource
      # @return [Domain::ContractMatrix] recorded, unavailable or not fetched
      # @raise [SourceError] when the fetched matrix or the fetch record is invalid
      def contracts = raise(NotImplementedError, "#{self.class}#contracts")
    end
  end
end
