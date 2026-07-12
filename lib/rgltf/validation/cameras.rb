# frozen_string_literal: true

module Rgltf
  module Validation
    class Cameras < Rule
      def validate
        array('cameras').each_with_index { |raw, index| validate_camera(object(raw, "cameras/#{index}"), index) }
      end

      private

      def validate_camera(camera, index)
        path = "cameras/#{index}"
        case camera['type']
        when 'perspective'
          if camera.key?('orthographic')
            error(:camera_projection_conflict, path,
                  'must not define orthographic for a perspective camera')
          end
          validate_perspective(object(camera['perspective'], "#{path}/perspective"), path)
        when 'orthographic'
          if camera.key?('perspective')
            error(:camera_projection_conflict, path,
                  'must not define perspective for an orthographic camera')
          end
          validate_orthographic(object(camera['orthographic'], "#{path}/orthographic"), path)
        else error(:invalid_camera_type, "#{path}/type", 'must be perspective or orthographic')
        end
      end

      def validate_perspective(camera, path)
        positive(camera['yfov'], "#{path}/perspective/yfov")
        if finite?(camera['yfov']) && camera['yfov'] >= Math::PI
          warning(:unusual_camera_yfov, "#{path}/perspective/yfov", 'is at least PI radians')
        end
        positive(camera['znear'], "#{path}/perspective/znear")
        positive(camera['aspectRatio'], "#{path}/perspective/aspectRatio") if camera.key?('aspectRatio')
        return unless camera.key?('zfar')

        positive(camera['zfar'], "#{path}/perspective/zfar")
        return unless finite?(camera['zfar']) && finite?(camera['znear']) && camera['zfar'] <= camera['znear']

        error(:invalid_camera_range, "#{path}/perspective/zfar", 'must be greater than znear')
      end

      def validate_orthographic(camera, path)
        %w[xmag ymag].each { |key| nonzero_magnitude(camera[key], "#{path}/orthographic/#{key}") }
        %w[znear zfar].each do |key|
          unless finite?(camera[key])
            error(:invalid_camera_value, "#{path}/orthographic/#{key}",
                  'must be a finite number')
          end
        end
        return unless finite?(camera['zfar']) && finite?(camera['znear']) && camera['zfar'] <= camera['znear']

        error(:invalid_camera_range, "#{path}/orthographic/zfar", 'must be greater than znear')
      end

      def positive(value, path, upper: nil)
        valid = finite?(value) && value.positive? && (!upper || value < upper)
        return if valid

        error(:invalid_camera_value, path,
              upper ? "must be greater than zero and less than #{upper}" : 'must be greater than zero')
      end

      def nonzero_magnitude(value, path)
        unless finite?(value) && !value.zero?
          error(:invalid_camera_value, path, 'must be a non-zero finite number')
          return
        end
        warning(:negative_camera_magnitude, path, 'negative magnification mirrors the camera axis') if value.negative?
      end
    end
  end
end
