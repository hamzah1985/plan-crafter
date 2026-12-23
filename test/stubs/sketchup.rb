# frozen_string_literal: true
# Recording SketchUp API fakes for terminal tests.
# Test-only file; modern Ruby syntax is fine here.

module Geom
  class Point3d
    attr_reader :x, :y, :z

    def initialize(x, y, z)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end

    def transform(transformation)
      transformation.apply(self)
    end

    def -(other)
      Vector3d.new(x - other.x, y - other.y, z - other.z)
    end

    def distance(other)
      Math.sqrt((x - other.x)**2 + (y - other.y)**2 + (z - other.z)**2)
    end
  end

  class Vector3d
    attr_reader :x, :y, :z

    def initialize(x, y, z)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end

    def normalize
      length = Math.sqrt(x * x + y * y + z * z)
      Vector3d.new(x / length, y / length, z / length)
    end
  end

  class BoundingBox
    attr_reader :items

    def initialize
      @items = []
    end

    def add(*items)
      @items.concat(items)
      self
    end
  end

  class Transformation
    attr_reader :matrix

    def initialize(origin = nil, matrix: nil)
      @matrix = matrix || if origin.respond_to?(:x)
                            [[1.0, 0.0, origin.x],
                             [0.0, 1.0, origin.y],
                             [0.0, 0.0, 1.0]]
                          else
                            identity_matrix
                          end
    end

    def self.rotation(origin, _axis, angle)
      cos = Math.cos(angle)
      sin = Math.sin(angle)
      ox = origin.respond_to?(:x) ? origin.x : 0.0
      oy = origin.respond_to?(:y) ? origin.y : 0.0
      new(matrix: [[cos, -sin, ox - cos * ox + sin * oy],
                   [sin, cos, oy - sin * ox - cos * oy],
                   [0.0, 0.0, 1.0]])
    end

    def self.scaling(origin, sx, sy, _sz)
      ox = origin.respond_to?(:x) ? origin.x : 0.0
      oy = origin.respond_to?(:y) ? origin.y : 0.0
      new(matrix: [[sx.to_f, 0.0, ox * (1.0 - sx)],
                   [0.0, sy.to_f, oy * (1.0 - sy)],
                   [0.0, 0.0, 1.0]])
    end

    # Plan-view (2D) axes; the z axis only matters for mirroring, which the
    # determinant of the x/y columns already carries here.
    def self.axes(origin, xaxis, yaxis, _zaxis)
      new(matrix: [[xaxis.x, yaxis.x, origin.x],
                   [xaxis.y, yaxis.y, origin.y],
                   [0.0, 0.0, 1.0]])
    end

    def self.translation(vector)
      new(Geom::Point3d.new(vector.x, vector.y, vector.z))
    end

    def xaxis = Geom::Vector3d.new(@matrix[0][0], @matrix[1][0], 0)
    def yaxis = Geom::Vector3d.new(@matrix[0][1], @matrix[1][1], 0)
    def zaxis = Geom::Vector3d.new(0, 0, 1)

    def *(other)
      self.class.new(matrix: multiply(@matrix, other.matrix))
    end

    def inverse
      a = @matrix[0][0]
      b = @matrix[0][1]
      c = @matrix[1][0]
      d = @matrix[1][1]
      tx = @matrix[0][2]
      ty = @matrix[1][2]
      determinant = a * d - b * c
      raise ArgumentError, "transformation is not invertible" if determinant.zero?

      self.class.new(matrix: [
        [d / determinant, -b / determinant, (b * ty - d * tx) / determinant],
        [-c / determinant, a / determinant, (c * tx - a * ty) / determinant],
        [0.0, 0.0, 1.0]
      ])
    end

    def apply(point)
      Geom::Point3d.new(
        @matrix[0][0] * point.x + @matrix[0][1] * point.y + @matrix[0][2],
        @matrix[1][0] * point.x + @matrix[1][1] * point.y + @matrix[1][2],
        point.z
      )
    end

    private

    def identity_matrix
      [[1.0, 0.0, 0.0],
       [0.0, 1.0, 0.0],
       [0.0, 0.0, 1.0]]
    end

    def multiply(left, right)
      Array.new(3) do |row|
        Array.new(3) do |column|
          (0...3).sum { |index| left[row][index] * right[index][column] }
        end
      end
    end
  end
end

ORIGIN = Geom::Point3d.new(0, 0, 0)
X_AXIS = Object.new
Z_AXIS = Object.new
GL_LINES = 1
GL_LINE_STRIP = 3
VK_LEFT = 37
VK_RIGHT = 39
VK_UP = 38
VK_DOWN = 40
CONSTRAIN_MODIFIER_MASK = 4
CONSTRAIN_MODIFIER_KEY = 16

module Sketchup
  class << self
    attr_accessor :active_model, :platform, :version
    attr_reader :loaded_files, :written_defaults
    attr_reader :status_text, :vcb_label, :vcb_value, :focus_calls

    def require(path)
      Kernel.require(path.end_with?(".rb") ? path : "#{path}.rb")
    end

    def read_default(namespace, key, fallback = nil)
      return fallback unless @defaults.key?([namespace, key])
      value = @defaults[[namespace, key]]
      return value unless value.is_a?(String)
      # SketchUp stores strings in the registry/prefs and reconstructs them by
      # eval'ing a double-quoted literal, so values written through
      # write_default must already be escaped for that round-trip.
      eval("\"#{value}\"")
    end

    def write_default(namespace, key, value)
      @defaults[[namespace, key]] = value
      @written_defaults << [namespace, key, value]
      value
    end

    def set_default(namespace, key, value)
      @defaults[[namespace, key]] =
        value.is_a?(String) ? value.inspect[1...-1] : value
    end

    def status_text=(value)
      @status_text = value
    end

    def vcb_label=(value)
      @vcb_label = value
    end

    def vcb_value=(value)
      @vcb_value = value
    end

    def focus
      @focus_calls += 1
      true
    end

    def file_loaded?(path)
      @loaded_files.include?(canonical_path(path))
    end

    def file_loaded(path)
      @loaded_files << canonical_path(path) unless file_loaded?(path)
      true
    end

    def reset_runtime!
      @active_model = nil
      @platform = :platform_osx
      @version = "26.0"
      @defaults = {}
      @written_defaults = []
      @status_text = nil
      @vcb_label = nil
      @vcb_value = nil
      @focus_calls = 0
      RegionalSettings.decimal_separator = "."
      InputPoint.reset!
      UI.reset_interactions!
    end

    private

    def canonical_path(path)
      File.expand_path(path.to_s)
    end
  end

  @loaded_files = []

  module RegionalSettings
    class << self
      attr_accessor :decimal_separator
    end
    self.decimal_separator = "."
  end

  class Color
    attr_reader :values

    def initialize(*values)
      @values = values
    end
  end

  class InputPoint
    class << self
      attr_accessor :next_position, :next_tooltip, :next_vertex

      def reset!
        self.next_position = nil
        self.next_tooltip = ""
        self.next_vertex = nil
      end
    end

    attr_reader :position, :pick_calls, :vertex

    def initialize(position = nil)
      @position = position || self.class.next_position
      @tooltip = self.class.next_tooltip
      @vertex = self.class.next_vertex
      @pick_calls = []
    end

    def pick(view, x, y, _inference = nil)
      @pick_calls << [view, x, y]
      @position = self.class.next_position
      @tooltip = self.class.next_tooltip
      @vertex = self.class.next_vertex
      self
    end

    def copy!(other)
      @position = other.position
      @vertex = other.vertex
      self
    end

    def transformation
      nil
    end

    def display?
      valid?
    end

    def valid?
      !@position.nil?
    end

    def tooltip
      @tooltip.to_s
    end

    def draw(view)
      view.record_input_point(self) if view.respond_to?(:record_input_point)
    end
  end

  module Test
    class Layer
      attr_reader :name

      def initialize(name)
        @name = name
      end
    end

    class Layers
      include Enumerable

      attr_reader :added

      def initialize
        @by_name = {}
        @added = []
      end

      def [](name)
        @by_name[name]
      end

      def add(name)
        layer = (@by_name[name] ||= Layer.new(name))
        @added << layer unless @added.include?(layer)
        layer
      end

      def each(&block)
        @by_name.each_value(&block)
      end
    end

    class Instance
      def entityID; object_id; end
      attr_accessor :layer, :definition, :transformation

      def initialize(definition, transformation)
        @definition = definition
        @transformation = transformation
      end
    end

    class Entities
      include Enumerable

      attr_accessor :add_instance_error
      attr_reader :lines, :circles, :arcs, :instances

      Vertex = Struct.new(:position)
      Edge = Struct.new(:start, :end)

      def initialize
        @lines = []
        @circles = []
        @arcs = []
        @curves = []
        @instances = []
      end

      attr_reader :curves

      # Match the part of SketchUp's Entities API used by the definition
      # integrity check. The recording arrays remain available to assertions,
      # while enumeration exposes the generated geometry as edges.
      def each
        return enum_for(:each) unless block_given?

        @instances.each { |instance| yield instance }
        @lines.each do |from, to|
          yield Edge.new(Vertex.new(from), Vertex.new(to))
        end
        @circles.each do |center, _normal, radius, segments|
          each_arc_edge(center, radius, 0.0, Math::PI * 2.0, segments) { |edge| yield edge }
        end
        @arcs.each do |center, _x_axis, _normal, radius, start_angle, end_angle, segments|
          each_arc_edge(center, radius, start_angle, end_angle, segments) { |edge| yield edge }
        end
        @curves.each do |points|
          points.each_cons(2) do |from, to|
            yield Edge.new(Vertex.new(from), Vertex.new(to))
          end
        end
      end

      def add_curve(points)
        @curves << points
        points
      end

      def add_line(from, to)
        @lines << [from, to]
        @lines.last
      end

      def add_circle(center, normal, radius, segments)
        @circles << [center, normal, radius, segments]
        @circles.last
      end

      def add_arc(center, x_axis, normal, radius, start_angle, end_angle, segments)
        @arcs << [center, x_axis, normal, radius, start_angle, end_angle, segments]
        @arcs.last
      end

      def add_instance(definition, transformation)
        raise @add_instance_error if @add_instance_error

        instance = Instance.new(definition, transformation)
        @instances << instance
        definition.instances << instance
        instance
      end

      private

      def each_arc_edge(center, radius, start_angle, end_angle, segments)
        points = (0..segments).map do |index|
          angle = start_angle + (end_angle - start_angle) * index / segments.to_f
          Geom::Point3d.new(center.x + radius * Math.cos(angle),
                            center.y + radius * Math.sin(angle), center.z)
        end
        points.each_cons(2) do |from, to|
          yield Edge.new(Vertex.new(from), Vertex.new(to))
        end
      end
    end

    class Definition
      attr_reader :name, :entities, :instances

      def initialize(name, deleted: false)
        @name = name
        @deleted = deleted
        @entities = Entities.new
        @instances = []
        @attributes = {}
      end

      def deleted?
        @deleted
      end

      def set_attribute(dictionary, key, value)
        @attributes[[dictionary, key]] = value
      end

      def get_attribute(dictionary, key, default = nil)
        @attributes.fetch([dictionary, key], default)
      end
    end

    class Definitions
      include Enumerable

      attr_reader :removed

      def initialize
        @items = []
        @removed = []
      end

      def [](name)
        @items.find { |definition| definition.name == name }
      end

      def add(name)
        definition = Definition.new(name)
        @items << definition
        definition
      end

      def remove(definition)
        @items.delete(definition)
        @removed << definition
        definition
      end

      def each(&block)
        @items.each(&block)
      end

      def size
        @items.size
      end
    end

    class Model
      attr_reader :definitions, :layers, :active_entities, :operations, :selected_tools
      attr_accessor :options, :bounds, :edit_transform

      def initialize(length_unit: 2)
        @definitions = Definitions.new
        @layers = Layers.new
        @active_entities = Entities.new
        @options = { "UnitsOptions" => { "LengthUnit" => length_unit } }
        @bounds = Object.new
        @edit_transform = Geom::Transformation.new
        @operations = []
        @selected_tools = []
      end

      def start_operation(name, disable_ui)
        @operations << [:start, name, disable_ui]
        true
      end

      def commit_operation
        @operations << [:commit]
        true
      end

      def abort_operation
        @operations << [:abort]
        true
      end

      def select_tool(tool)
        @selected_tools << tool
        tool
      end

      # Sketchup::Model#active_view; tools reach for it to redraw the ghost
      # after a change that did not come from a mouse event.
      def active_view
        @active_view ||= View.new
      end
    end

    class View
      # SketchUp's View can set a drawing colour but has no reader for it.
      attr_accessor :tooltip, :line_width
      attr_writer :drawing_color
      attr_accessor :line_stipple

      def draw_points(points, _size, _style, _color)
        @draw_calls << [:points, points]
      end

      def draw_text(point, text)
        @draw_calls << [:text, point, text]
      end

      def draw2d(mode, points)
        @draw_calls << [:screen, mode, points]
      end

      def screen_coords(point)
        point
      end
      attr_reader :invalidations, :draw_calls, :input_points

      def initialize
        @invalidations = 0
        @draw_calls = []
        @input_points = []
      end

      def invalidate
        @invalidations += 1
      end

      def draw(mode, points)
        @draw_calls << [mode, points]
      end

      def record_input_point(input_point)
        @input_points << input_point
      end
    end
  end
end

module UI
  class << self
    attr_reader :commands, :toolbars, :messages, :inputbox_calls
    attr_reader :context_menu_handlers

    def menu(name)
      @menus[name] ||= Menu.new(name)
    end

    def menus
      @menus
    end

    def messagebox(message)
      @messages << message
      nil
    end

    def add_context_menu_handler(&block)
      @context_menu_handlers << block
      @context_menu_handlers.length
    end

    def inputbox(prompts, defaults, lists_or_title = nil, title = nil)
      lists = title.nil? ? nil : lists_or_title
      actual_title = title || lists_or_title
      @inputbox_calls << {
        prompts: prompts,
        defaults: defaults,
        lists: lists,
        title: actual_title
      }
      @inputbox_responses.empty? ? defaults : @inputbox_responses.shift
    end

    def queue_inputbox(*responses)
      @inputbox_responses.concat(responses)
    end

    def reset_interactions!
      @messages = []
      @inputbox_calls = []
      @inputbox_responses = []
    end

    def reset_registrations!
      @commands = []
      @toolbars = []
      @menus = {}
      @context_menu_handlers = []
    end
  end

  class Command
    attr_accessor :tooltip, :status_bar_text, :small_icon, :large_icon
    attr_reader :name

    def initialize(name, &callback)
      @name = name
      @callback = callback
      UI.commands << self
    end

    def invoke
      @callback&.call
    end
  end

  class Toolbar
    attr_reader :name, :items

    def initialize(name)
      @name = name
      @items = []
      @restored = false
      UI.toolbars << self
    end

    def add_item(command)
      @items << command
      command
    end

    def restore
      @restored = true
    end

    def restored?
      @restored
    end
  end

  class Menu
    attr_reader :name, :items

    def initialize(name)
      @name = name
      @items = []
    end

    def add_item(command, &block)
      item = block ? MenuItem.new(command, &block) : command
      @items << item
      item
    end
  end

  class MenuItem
    attr_reader :name

    def initialize(name, &callback)
      @name = name
      @callback = callback
    end

    def invoke
      @callback.call if @callback
    end
  end

  reset_registrations!
  reset_interactions!
end

class Numeric
  def degrees = self * Math::PI / 180.0
  def mm = self / 25.4
end

def file_loaded?(path)
  Sketchup.file_loaded?(path)
end

def file_loaded(path)
  Sketchup.file_loaded(path)
end

Sketchup.reset_runtime!
