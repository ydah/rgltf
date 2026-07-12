# frozen_string_literal: true

module Rgltf
  class Accessor < Properties::Base
    COMPONENT_TYPES = AccessorReader::COMPONENT_TYPES
    ELEMENT_COUNTS = AccessorReader::ELEMENT_COUNTS

    attr_reader :buffer_view, :byte_offset, :component_type, :normalized,
                :count, :type, :min, :max, :sparse

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :accessor)
      @buffer_view = optional_reference(document, :buffer_views, json['bufferView'], "accessors/#{index}/bufferView")
      @byte_offset = json.fetch('byteOffset', 0)
      @component_type = COMPONENT_TYPES.fetch(json.fetch('componentType'))[:sym]
      @normalized = json.fetch('normalized', false)
      @count = json.fetch('count')
      @type = json.fetch('type')
      ELEMENT_COUNTS.fetch(@type)
      @min = json['min']
      @max = json['max']
      @sparse = json['sparse'] && Sparse.new(json['sparse'], document:, accessor_index: index)
    rescue KeyError => e
      raise FormatError, "invalid accessor #{index}: #{e.message}"
    end

    def packed
      @packed ||= AccessorReader.packed(self)
    end

    def vertex_format
      component_count = ELEMENT_COUNTS.fetch(type)
      return nil unless component_count.between?(1, 4)

      prefix = if normalized
                 { i8: 'snorm8', u8: 'unorm8', i16: 'snorm16', u16: 'unorm16' }[component_type]
               else
                 { i8: 'sint8', u8: 'uint8', i16: 'sint16', u16: 'uint16', u32: 'uint32',
                   f32: 'float32' }[component_type]
               end
      return nil unless prefix

      return nil if %i[i8 u8 i16 u16].include?(component_type) && ![2, 4].include?(component_count)

      component_count == 1 ? prefix.to_sym : :"#{prefix}x#{component_count}"
    end

    def to_a
      AccessorReader.unpack(self, packed)
    end

    def each_element
      return enum_for(:each_element) unless block_given?

      to_a.each do |element|
        element.is_a?(Array) ? yield(*element) : yield(element)
      end
      self
    end

    def elements
      enum_for(:each_element)
    end

    def packed_as_u32
      unless type == 'SCALAR' && %i[u8 u16 u32].include?(component_type)
        raise UnsupportedError, 'packed_as_u32 requires a SCALAR unsigned integer accessor'
      end

      @packed_as_u32 ||= begin
        directive = AccessorReader::COMPONENTS_BY_SYMBOL.fetch(component_type).fetch(:pack)
        packed.unpack("#{directive}*").pack('L<*').freeze
      end
    end

    def release!
      @packed = nil
      @packed_as_u32 = nil
    end

    def nested_properties
      sparse ? [sparse] : []
    end

    private

    def optional_reference(document, collection, value, path)
      value.nil? ? nil : document.fetch_reference(collection, value, path)
    end
  end

  class Accessor
    class Sparse < Properties::Base
      attr_reader :count, :indices, :values

      def initialize(json, document:, accessor_index:)
        super(json, document:, owner_type: :accessor_sparse)
        @count = json.fetch('count')
        @indices = Indices.new(json.fetch('indices'), document:, accessor_index:)
        @values = Values.new(json.fetch('values'), document:, accessor_index:)
      rescue KeyError => e
        raise FormatError, "invalid sparse accessor #{accessor_index}: #{e.message}"
      end

      def nested_properties
        [indices, values]
      end

      class Indices < Properties::Base
        attr_reader :buffer_view, :byte_offset, :component_type

        def initialize(json, document:, accessor_index:)
          super(json, document:, owner_type: :accessor_sparse_indices)
          @buffer_view = document.fetch_reference(
            :buffer_views,
            json.fetch('bufferView'),
            "accessors/#{accessor_index}/sparse/indices/bufferView"
          )
          @byte_offset = json.fetch('byteOffset', 0)
          type = AccessorReader::COMPONENT_TYPES.fetch(json.fetch('componentType'))[:sym]
          raise FormatError, 'sparse indices must be unsigned integers' unless %i[u8 u16 u32].include?(type)

          @component_type = type
        end
      end

      class Values < Properties::Base
        attr_reader :buffer_view, :byte_offset

        def initialize(json, document:, accessor_index:)
          super(json, document:, owner_type: :accessor_sparse_values)
          @buffer_view = document.fetch_reference(
            :buffer_views,
            json.fetch('bufferView'),
            "accessors/#{accessor_index}/sparse/values/bufferView"
          )
          @byte_offset = json.fetch('byteOffset', 0)
        end
      end
    end
  end
end
