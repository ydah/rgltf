# frozen_string_literal: true

module Rgltf
  class Camera < Properties::Base
    attr_reader :type, :perspective, :orthographic

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :camera)
      @type = json.fetch('type').to_sym
      case @type
      when :perspective
        @perspective = Perspective.new(json.fetch('perspective'), document:)
      when :orthographic
        @orthographic = Orthographic.new(json.fetch('orthographic'), document:)
      else
        raise FormatError, "camera #{index} has invalid type #{@type.inspect}"
      end
    rescue KeyError => e
      raise FormatError, "invalid camera #{index}: #{e.message}"
    end

    def nested_properties
      [perspective || orthographic]
    end

    class Perspective < Properties::Base
      attr_reader :aspect_ratio, :yfov, :zfar, :znear

      def initialize(json, document:)
        super(json, document:, owner_type: :camera_perspective)
        @aspect_ratio = json['aspectRatio']
        @yfov = json.fetch('yfov')
        @zfar = json['zfar']
        @znear = json.fetch('znear')
      end
    end

    class Orthographic < Properties::Base
      attr_reader :xmag, :ymag, :zfar, :znear

      def initialize(json, document:)
        super(json, document:, owner_type: :camera_orthographic)
        @xmag = json.fetch('xmag')
        @ymag = json.fetch('ymag')
        @zfar = json.fetch('zfar')
        @znear = json.fetch('znear')
      end
    end
  end
end
