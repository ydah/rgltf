# frozen_string_literal: true

module Rgltf
  class Error < StandardError; end
  class FormatError < Error; end
  class UnsupportedError < Error; end
  class UnsupportedExtensionError < UnsupportedError; end
  class MissingResourceError < Error; end
  class ValidationError < Error; end
end
