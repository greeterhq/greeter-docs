# frozen_string_literal: true

require 'yaml'

module GreeterDocs
  module Adapters
    # Input limits shared by the file and network sources (design S4).
    module Limits
      MAX_BYTES = 5 * 1024 * 1024

      module_function

      # Reads a file of at most MAX_BYTES, or raises SourceError naming label.
      def read(path, label)
        raise SourceError, "#{label}: not found" unless File.file?(path)
        raise SourceError, "#{label}: larger than 5 MiB" if File.size(path) > MAX_BYTES

        File.binread(path)
      end

      # Raises SourceError naming label unless path, with every symlink
      # resolved, is root or lies inside it (add-infra-modules-page design S1).
      # The resolved target is never put in the message.
      def inside!(path, root, label)
        real = File.realpath(path)
        base = File.realpath(root)
        return path if real == base || real.start_with?("#{base}/")

        raise SourceError, "#{label}: links outside the clone"
      rescue Errno::ENOENT, Errno::ELOOP
        raise SourceError, "#{label}: not found"
      end

      # Plain YAML data only: no aliases, tags or object loading.
      def yaml(text, label)
        YAML.safe_load(text, permitted_classes: [], permitted_symbols: [], aliases: false)
      rescue Psych::Exception => e
        raise SourceError, "#{label}: not plain YAML data (#{e.class.name.split('::').last})"
      end
    end
  end
end
