# frozen_string_literal: true

module GreeterDocs
  # Ports of the hexagon: each module documents the one method an adapter
  # implements. Source errors are GreeterDocs::SourceError.
  module Ports
    module SloSource
      # @return [Domain::SloView] the SLO definitions with the latest report's
      #   figures, no report, or not fetched
      # @raise [SourceError] when the definitions, the report or the fetch record is invalid
      def slos = raise(NotImplementedError, "#{self.class}#slos")
    end
  end
end
