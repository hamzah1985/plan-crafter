# main.rb — Plan Crafter: catalog dialog + 2D block placement tool.
# by Bogdan Demchenko

require "sketchup.rb"
require "json"
require "digest/sha2"

module Demchenko
  module CadDrawer

    Sketchup.require File.join(File.dirname(__FILE__.dup.force_encoding("UTF-8")), "blocks")

    DIR = File.dirname(__FILE__.dup.force_encoding("UTF-8"))

    MM = 1.0 / 25.4          # mm -> inches (SketchUp internal unit)
    PRODUCT_NAME = EXTENSION_NAME
    TAG_NAME = PRODUCT_NAME.freeze
    PREF_KEY = "Demchenko_CadDrawer".freeze
    ARC_SEGMENTS = 48
    CUSTOM_INPUT_DECIMALS = 6
    DEFINITION_SCHEMA = 1
    DEFINITION_OWNER = "cad_drawer".freeze
    LIBRARY_SCHEMA = 1
    PACK_FORMAT = "cad-drawer-pack".freeze
    MAX_FAVORITES = 100
    MAX_RECENTS = 12
    MAX_MY_BLOCKS = 100
    MAX_PACKS = 20
    MAX_PACK_BLOCKS = 250
    MAX_BLOCK_PRIMITIVES = 5_000
    MAX_BLOCK_SEGMENTS = 5_000
    MAX_BLOCK_DIMENSION_MM = 1_000_000
    MAX_PACK_BYTES = 10 * 1024 * 1024
    PLANAR_TOLERANCE_MM = 1.0
    BLOCK_BOUNDS_TOLERANCE_MM = 1.0

    CATEGORY_MIGRATIONS = {
      "beds" => "bedroom",
      "seating" => "living",
      "decor" => "living",
      "doors" => "openings",
      "vehicles" => "site"
    }.freeze

    DEFAULT_PREFERENCES = {
      "repeat" => false,
      "anchor" => "center",
      "angle" => 0.0,
      "flip" => false,
      "smartAlign" => true,
      "proportional" => true,
      "density" => "compact",
      "view" => "all",
      "query" => ""
    }.freeze

    PREFERENCE_KEYS = DEFAULT_PREFERENCES.keys.freeze
    ANCHORS = %w[center back corner front left right hinge insertion].freeze

    BEZIER_SEGMENTS = 16

    PRIMITIVE_ARITY = {
      "l" => 5,                 # line      x1 y1 x2 y2
      "r" => 5,                 # rectangle x y w h
      "c" => 4,                 # circle    cx cy r
      "a" => 6,                 # arc       cx cy r a1 a2
      "e" => 5,                 # ellipse   cx cy rx ry
      "rr" => 6,                # rounded rectangle x y w h corner_r
      "b" => 9                  # cubic bezier x1 y1 cx1 cy1 cx2 cy2 x2 y2
    }.freeze

    # Kept for compatibility; the validator now measures real tessellation
    # instead of these estimates (rounded rectangles emit more).
    PRIMITIVE_SEGMENT_COUNTS = {
      "l" => 1,
      "r" => 4,
      "c" => ARC_SEGMENTS,
      "a" => ARC_SEGMENTS,
      "e" => ARC_SEGMENTS,
      "rr" => 4 + ARC_SEGMENTS,
      "b" => BEZIER_SEGMENTS
    }.freeze

    # Optional trailing style flag on any primitive, e.g.
    # ["l", 0, 0, 100, 0, "dashed"]. Absent means "normal".
    # Geometry expansion ignores it; thumbnails and the viewport
    # ghost use it for thick / thin / dashed hierarchy.
    ALLOWED_LINE_STYLES = %w[thick normal thin dashed].freeze

    # SketchUp LengthUnit code => [label, millimetres per unit, display decimals]
    UNITS = {
      0 => ["in", 25.4,   1],
      1 => ["ft", 304.8,  2],
      2 => ["mm", 1.0,    0],
      3 => ["cm", 10.0,   1],
      4 => ["m",  1000.0, 2],
      5 => ["yd", 914.4,  2]
    }.freeze

    Sketchup.require File.join(DIR, "workflow")

    def self.decimal_separator
      if defined?(Sketchup::RegionalSettings) && Sketchup::RegionalSettings.respond_to?(:decimal_separator)
        sep = Sketchup::RegionalSettings.decimal_separator.to_s
        return sep unless sep.empty?
      end
      "."
    rescue StandardError => e
      log_error("decimal separator", e)
      "."
    end

    def self.sized_name(name, before, after)
      text = name.to_s
      ow = (before['width'] || before['bed_width']).to_f; od = (before['depth'] || before['bed_length']).to_f
      nw = (after['width'] || after['bed_width']).to_f; nd = (after['depth'] || after['bed_length']).to_f
      return text if ow <= 0 || od <= 0 || nw <= 0 || nd <= 0
      return text if (ow - nw).abs < 0.0005 && (od - nd).abs < 0.0005
      old_w = Regexp.escape(dimension_label(ow)); old_d = Regexp.escape(dimension_label(od))
      pair = /(\A|[^\d.])#{old_w}(\s*[x×]\s*)#{old_d}(?![\d.])/
      return text.sub(pair) { "#{$1}#{dimension_label(nw)}#{$2}#{dimension_label(nd)}" } if text =~ pair
      single = /(\A|[^\d.])#{old_w}(?![\d.])/
      text =~ single ? text.sub(single) { "#{$1}#{dimension_label(nw)}" } : text
    end

    def self.unique_block_ids(blocks)
      seen = {}
      blocks.each do |block|
        base = block["id"].to_s
        id = base
        n = 1
        while seen[id]
          n += 1
          id = "#{base}_#{n}"
        end
        seen[id] = true
        block["id"] = id
      end
      blocks
    end

    def self.geometry_keys(block)
      [geometry_key(block), geometry_key(block, true)].uniq
    end

    def self.key_number(value, float_form)
      return value unless value.is_a?(Numeric)
      return value.to_f if float_form
      value.is_a?(Float) && value.finite? && value == value.round ? value.round : value
    end

    Sketchup.require File.join(DIR, "face_drafting")

    def self.unit_info
      model = Sketchup.active_model
      return UNITS[2] if model.nil?
      code = model.options["UnitsOptions"]["LengthUnit"]
      UNITS[code] || UNITS[2]
    rescue StandardError => e
      log_error("unit_info", e)
      UNITS[2]
    end

    def self.log_error(context, e)
      # Keep a diagnostic and report handled errors, as required by the shared
      # review contract. Normal operation stays quiet.
      @logged_errors ||= {}
      key = "#{context}|#{e.class}|#{e.message}"
      @logged_errors[key] = (@logged_errors[key] || 0) + 1
      # Once per distinct failure per session (shared Ruby Console).
      warn "[#{PRODUCT_NAME}] #{context}: #{e.class}: #{e.message}" if @logged_errors[key] == 1
      @last_error = {
        "context" => context.to_s,
        "class" => e.class.to_s,
        "message" => e.message.to_s
      }
      nil
    end

    # The pen shown while drawing a line. The hot spot is the nib, 2 px from
    # the left and 22 px down in the 24 px image. Nil (the default cursor)
    # when the host cannot make one.
    PEN_CURSOR_HOTSPOT = [2, 22].freeze

    def self.pen_cursor
      return @pen_cursor if defined?(@pen_cursor) && @pen_cursor
      return nil unless defined?(UI) && UI.respond_to?(:create_cursor)
      path = File.join(File.dirname(__FILE__), "icons", "pen_cursor.png")
      return nil unless File.file?(path)
      @pen_cursor = UI.create_cursor(path, PEN_CURSOR_HOTSPOT[0], PEN_CURSOR_HOTSPOT[1])
    rescue StandardError => e
      log_error("pen cursor", e)
      nil
    end

    # HtmlDialog retains browser focus after a Place click. Return input to the
    # model only after PlaceTool has been selected and activated.
    def self.focus_model_window
      return false unless Sketchup.respond_to?(:focus)

      Sketchup.focus
      true
    rescue StandardError => e
      log_error("model focus", e)
      false
    end

    def self.block_by_id(id)
      BLOCKS.each { |b| return b if b["id"] == id }
      nil
    end

    def self.user_block?(block)
      source = block.is_a?(Hash) ? block["source"].to_s : ""
      source == "my_blocks" || source == "current_model" ||
        source.index("pack:") == 0
    end

    def self.validate_block!(block)
      unless block.is_a?(Hash)
        raise ArgumentError, "block must be a Hash"
      end

      id = block["id"].to_s
      name = block["name"].to_s
      raise ArgumentError, "block id is empty" if id.empty?
      raise ArgumentError, "#{id}: block name is empty" if name.empty?
      unless CATEGORIES.any? { |category| category[0] == block["cat"] } ||
             (user_block?(block) && !block["cat"].to_s.empty?)
        raise ArgumentError, "#{id}: unknown category"
      end

      %w[w d].each do |key|
        value = block[key]
        unless value.is_a?(Numeric) && value.to_f.finite? && value > 0
          raise ArgumentError, "#{id}: #{key} must be a positive finite number"
        end
        if value.to_f > MAX_BLOCK_DIMENSION_MM
          raise ArgumentError, "#{id}: #{key} exceeds the supported size"
        end
      end

      prims = block["prims"]
      unless prims.is_a?(Array) && !prims.empty?
        raise ArgumentError, "#{id}: primitives must be a non-empty Array"
      end
      if prims.length > MAX_BLOCK_PRIMITIVES
        raise ArgumentError, "#{id}: too many primitives"
      end

      probe = []
      prims.each do |primitive|
        type = primitive.is_a?(Array) ? primitive[0] : nil
        arity = PRIMITIVE_ARITY[type]
        style = nil
        if arity && primitive.length == arity + 1 && primitive[-1].is_a?(String)
          style = primitive[-1]
          unless ALLOWED_LINE_STYLES.include?(style)
            raise ArgumentError, "#{id}: invalid #{type} line style"
          end
        elsif !(arity && primitive.length == arity)
          raise ArgumentError, "#{id}: invalid #{type || 'unknown'} primitive"
        end
        numbers = style ? primitive[1..-2] : primitive[1..-1]
        numbers.each do |value|
          unless value.is_a?(Numeric) && value.to_f.finite?
            raise ArgumentError, "#{id}: #{type} primitive contains a non-finite number"
          end
          if value.to_f.abs > MAX_BLOCK_DIMENSION_MM
            raise ArgumentError, "#{id}: #{type} primitive exceeds the supported size"
          end
        end
        if (type == "r" && (primitive[3] <= 0 || primitive[4] <= 0)) ||
           ((type == "c" || type == "a") && primitive[3] <= 0) ||
           (type == "e" && (primitive[3] <= 0 || primitive[4] <= 0))
          raise ArgumentError, "#{id}: #{type} primitive must have positive dimensions"
        end
        if type == "rr"
          if primitive[3] <= 0 || primitive[4] <= 0 || primitive[5] < 0
            raise ArgumentError, "#{id}: rr primitive must have positive dimensions"
          end
          if primitive[5] * 2.0 > [primitive[3], primitive[4]].min + 1.0e-6
            raise ArgumentError, "#{id}: rr corner radius exceeds half the smaller side"
          end
        end
        if type == "l" &&
           (primitive[1].to_f - primitive[3].to_f).abs <= 1.0e-9 &&
           (primitive[2].to_f - primitive[4].to_f).abs <= 1.0e-9
          raise ArgumentError, "#{id}: line primitive must have non-zero length"
        end
        if type == "a" && primitive[4] == primitive[5]
          raise ArgumentError, "#{id}: arc primitive must have a non-zero sweep"
        end
        if type == "a" && (primitive[5].to_f - primitive[4].to_f).abs > 360.0
          raise ArgumentError, "#{id}: arc primitive sweep exceeds 360 degrees"
        end
        # Measure with the real tessellation (rounded rectangles emit more
        # than the old 4 + ARC_SEGMENTS estimate), so a hostile pack cannot
        # slip past MAX_BLOCK_SEGMENTS and bloat the dialog payload.
        append_primitive_coords(probe, primitive, 0.0, 0.0)
        if probe.length > MAX_BLOCK_SEGMENTS
          raise ArgumentError,
                "#{id}: expanded geometry exceeds #{MAX_BLOCK_SEGMENTS} segments"
        end
      end
      validate_block_bounds!(block) if user_block?(block)
      block
    end

    def self.validate_block_bounds!(block)
      segments = segment_coords_from_primitives(block, false)
      xs = []
      ys = []
      segments.each do |segment|
        xs << segment[0] << segment[2]
        ys << segment[1] << segment[3]
      end
      if xs.empty? || ys.empty?
        raise ArgumentError, "#{block['id']}: expanded geometry is empty"
      end

      tolerance = BLOCK_BOUNDS_TOLERANCE_MM
      width = block["w"].to_f
      depth = block["d"].to_f
      if xs.min < -tolerance || ys.min < -tolerance ||
         xs.max > width + tolerance || ys.max > depth + tolerance
        raise ArgumentError,
              "#{block['id']}: geometry lies outside its declared #{width} x #{depth} mm bounds"
      end
      true
    end

    # The definition origin can be user-selected for saved blocks. Built-in
    # blocks retain their historic centred origin.
    def self.insertion_point_for(block)
      point = block["insert"]
      if point.is_a?(Array) && point.length == 2 &&
         point.all? { |value| value.is_a?(Numeric) && value.to_f.finite? }
        return [point[0].to_f, point[1].to_f]
      end
      [block["w"].to_f / 2.0, block["d"].to_f / 2.0]
    end

    def self.each_primitive(block)
      return enum_for(:each_primitive, block) unless block_given?
      validate_block!(block)
      block["prims"].each { |primitive| yield primitive }
    end

    def self.segment_set(prims)
      segments = []
      prims.each { |p| append_primitive_coords(segments, p, 0.0, 0.0) }
      segments.map do |x1, y1, x2, y2|
        a = [x1.to_f.round(3), y1.to_f.round(3)]; b = [x2.to_f.round(3), y2.to_f.round(3)]
        (a <=> b) <= 0 ? [a, b] : [b, a]
      end.uniq.sort
    end

    def self.geometry_key(block, float_form = false)
      validate_block!(block)
      identity = [
        DEFINITION_SCHEMA,
        ARC_SEGMENTS,
        block["id"],
        key_number(block["w"], float_form),
        key_number(block["d"], float_form),
        block["prims"]
      ]
      identity << block["insert"].map { |value| key_number(value, float_form) } if block["insert"].is_a?(Array)
      identity << block["configuration"] if block["configuration"]
      identity << block["detail_primitives"] if block["detail_primitives"]
      source = JSON.generate(identity)
      Digest::SHA256.hexdigest(source)[0, 16]
    end

    def self.owned_definition?(definition)
      return false unless definition && !definition.deleted?
      definition.get_attribute(PREF_KEY, "owner") == DEFINITION_OWNER
    rescue StandardError => e
      log_error("owned_definition?", e)
      false
    end

    def self.mark_definition(definition, block, key)
      definition.set_attribute(PREF_KEY, "owner", DEFINITION_OWNER)
      definition.set_attribute(PREF_KEY, "schema", DEFINITION_SCHEMA)
      definition.set_attribute(PREF_KEY, "geometry_key", key)
      definition.set_attribute(PREF_KEY, "block_id", block["id"])
      definition.set_attribute(PREF_KEY, "block_json",
                               JSON.generate(persistable_block(block)))
    end

    def self.canonical_segment(from, to)
      a = [from.x.to_f.round(6), from.y.to_f.round(6), from.z.to_f.round(6)]
      b = [to.x.to_f.round(6), to.y.to_f.round(6), to.z.to_f.round(6)]
      (a <=> b) <= 0 ? [a, b] : [b, a]
    end

    def self.definition_segments(definition)
      entities = definition && definition.respond_to?(:entities) ? definition.entities : nil
      return nil unless entities && entities.respond_to?(:each)
      segments = []
      visited = []
      entities.each do |entity|
        collect_entity_segments(entity, identity_transformation, segments, visited)
      end
      segments
    rescue StandardError => e
      log_error("definition segments", e)
      nil
    end

    def self.definition_geometry_matches?(definition, block)
      actual = definition_segments(definition)
      return false if actual.nil?
      observed = actual.map { |pair| canonical_segment(pair[0], pair[1]) }
      baseline = definition.get_attribute(PREF_KEY, "native_geometry_digest")
      if baseline
        return geometry_keys(block).include?(definition.get_attribute(PREF_KEY, "geometry_key")) &&
          baseline == Digest::SHA256.hexdigest(JSON.generate(observed.sort))
      end
      expected_points = segments_for(block)
      expected = []
      expected_points.each_slice(2) do |pair|
        expected << canonical_segment(pair[0], pair[1]) if pair.length == 2
      end
      observed.sort == expected.sort
    rescue StandardError => e
      # A definition can be deleted between the ownership check and this
      # comparison, and a stored block can carry a string this Ruby cannot
      # encode. "Does not match" is the answer every caller already handles.
      log_error("definition geometry match", e)
      false
    end

    def self.find_owned_definition(definitions, name, key, block = nil)
      keys = block ? ([key] + geometry_keys(block)).uniq : [key]
      candidate = definitions[name]
      if owned_definition?(candidate) &&
         keys.include?(candidate.get_attribute(PREF_KEY, "geometry_key")) &&
         (!block || definition_geometry_matches?(candidate, block))
        return candidate
      end
      definitions.each do |definition|
        next unless owned_definition?(definition)
        if block && block["source"] == "my_blocks"
          stored = definition.get_attribute(PREF_KEY, "block_json").to_s
          next unless !stored.empty? && JSON.parse(stored)["name"] == block["name"]
        end
        if keys.include?(definition.get_attribute(PREF_KEY, "geometry_key")) &&
           (!block || definition_geometry_matches?(definition, block))
          return definition
        end
      end
      nil
    end

    # ------------------------------------------------------------------
    # Geometry
    # ------------------------------------------------------------------

    # Build (or reuse) a ComponentDefinition of pure edges, centered on origin.
    # Geometry identity is content-addressed so artwork and fractional custom
    # dimensions never reuse stale model definitions. Unused owned definitions
    # are deliberately retained because users may edit them for later reuse.
    def self.definition_for(block)
      model = Sketchup.active_model
      return nil unless model
      key = geometry_key(block)
      name = "#{PRODUCT_NAME} - #{block['name']} [#{key}]"
      # A Current Model card placed as it is reuses its own definition; once
      # resized, its geometry (and so its key) differs and it is built anew.
      if block["model_identity"] && block["model_geometry"] == key
        model.definitions.each do |definition|
          next unless owned_definition?(definition) && model_definition_identity(definition) == block["model_identity"]
          return definition if block["model_signature"] == definition_signature(definition)
        end
      end
      defn = find_owned_definition(model.definitions, name, key, block)
      return defn if defn

      defn = model.definitions.add(name)
      begin
        # Mark only inside the cleanup boundary. If metadata serialization or
        # any primitive setup fails, the new definition must not remain as a
        # half-owned catalog entry.
        mark_definition(defn, block, key)
        ents = defn.entities
        insertion = insertion_point_for(block)
        ox = -insertion[0]
        oy = -insertion[1]
        each_primitive(block) do |p|
        case p[0]
        when "l"
          ents.add_line(pt(p[1] + ox, p[2] + oy), pt(p[3] + ox, p[4] + oy))
        when "r"
          x = p[1] + ox; y = p[2] + oy; w = p[3]; h = p[4]
          ents.add_line(pt(x, y), pt(x + w, y))
          ents.add_line(pt(x + w, y), pt(x + w, y + h))
          ents.add_line(pt(x + w, y + h), pt(x, y + h))
          ents.add_line(pt(x, y + h), pt(x, y))
        when "c"
          ents.add_circle(pt(p[1] + ox, p[2] + oy), Z_AXIS, p[3] * MM, ARC_SEGMENTS)
        when "a"
          ents.add_arc(pt(p[1] + ox, p[2] + oy), X_AXIS, Z_AXIS,
                       p[3] * MM, p[4].degrees, p[5].degrees, ARC_SEGMENTS)
        when "e", "rr", "b"
          # Curved primitives without a native SketchUp entity are drawn as
          # smooth curves from the same tessellation the thumbnails use.
          coords = []
          expanded = []
          append_primitive_coords(expanded, p, ox, oy)
          expanded.each do |seg|
            coords << pt(seg[0], seg[1]) if coords.empty?
            coords << pt(seg[2], seg[3])
          end
          ents.add_curve(coords) if coords.length > 1
        end
        end
        # SketchUp normalizes coincident edges during construction. Record the
        # completed native topology so later manual edits remain detectable.
        native = definition_segments(defn)
        raise "Could not verify generated geometry" unless native
        signature = native.map { |pair| canonical_segment(pair[0], pair[1]) }.sort
        defn.set_attribute(PREF_KEY, "native_geometry_digest",
                           Digest::SHA256.hexdigest(JSON.generate(signature)))
      rescue StandardError
        # Do not retain a marked-but-partially-drawn definition when a bad
        # primitive or SketchUp geometry error interrupts construction.
        begin
          model.definitions.remove(defn) if model.definitions.respond_to?(:remove)
        rescue StandardError => cleanup_error
          log_error("definition cleanup", cleanup_error)
        end
        raise
      end
      defn
    end

    # Ask for a width (in the project's unit) and build a custom-size block.
    # Remembers the last width per type. Returns nil if the user cancels.
    def self.prompt_custom(card)
      base = card["id"].to_s.sub("custom_", "")
      spec = CUSTOM_BASES[base]
      return nil unless spec
      label, mm_per, dp = unit_info
      last_mm = Sketchup.read_default(PREF_KEY, "custom_#{base}", spec["default"]).to_f
      result = UI.inputbox(
        ["Width (#{label})"], [(last_mm / mm_per).round(CUSTOM_INPUT_DECIMALS)],
        "Custom #{spec['label']} " \
        "(#{(spec['min'] / mm_per).round(dp)}–#{(spec['max'] / mm_per).round(dp)} #{label})"
      )
      return nil unless result
      w = to_num(result[0]) * mm_per
      w = [[w, spec["min"]].max, spec["max"]].min
      w = normalize_dimension(w)
      Sketchup.write_default(PREF_KEY, "custom_#{base}", w)
      custom_block(base, w)
    rescue StandardError => e
      log_error("prompt_custom", e)
      nil
    end

    def self.to_num(value)
      s = value.to_s.strip
      return 0.0 if s.empty?
      if defined?(Sketchup::RegionalSettings) &&
         Sketchup::RegionalSettings.respond_to?(:decimal_separator)
        sep = Sketchup::RegionalSettings.decimal_separator
        s = s.tr(sep, ".") unless sep == "."
      end
      s.delete("  ").to_f
    end

    def self.pt(xmm, ymm)
      Geom::Point3d.new(xmm * MM, ymm * MM, 0)
    end

    # Numeric millimetre segments shared by the viewport ghost and HTML
    # thumbnails. Each entry is [x1, y1, x2, y2].
    def self.segment_coords_for(block, centered = false)
      expanded_coords_and_styles(block, centered)[0]
    end

    # Expand already-validated primitive data without recursing through the
    # validator. The validator also uses this exact tessellation for bounds
    # checks, so imported artwork is checked against what will actually render.
    def self.segment_coords_from_primitives(block, centered = false)
      segments = []
      insertion = insertion_point_for(block)
      ox = centered ? -insertion[0] : 0.0
      oy = centered ? -insertion[1] : 0.0
      block["prims"].each do |p|
        append_primitive_coords(segments, p, ox, oy)
      end
      segments
    end

    # Single-primitive expansion shared by the coordinate and style paths so
    # the two parallel arrays can never drift out of alignment.
    def self.append_primitive_coords(segments, p, ox, oy)
      case p[0]
      when "l"
        segments << [p[1] + ox, p[2] + oy, p[3] + ox, p[4] + oy]
      when "r"
        x = p[1] + ox; y = p[2] + oy; w = p[3]; h = p[4]
        segments << [x, y, x + w, y]
        segments << [x + w, y, x + w, y + h]
        segments << [x + w, y + h, x, y + h]
        segments << [x, y + h, x, y]
      when "c"
        append_arc_coords(segments, p[1] + ox, p[2] + oy, p[3], 0.0, 360.0)
      when "a"
        append_arc_coords(segments, p[1] + ox, p[2] + oy, p[3],
                          p[4].to_f, p[5].to_f)
      when "e"
        append_ellipse_coords(segments, p[1] + ox, p[2] + oy, p[3], p[4])
      when "rr"
        append_rounded_rect_coords(segments, p[1] + ox, p[2] + oy,
                                   p[3], p[4], p[5])
      when "b"
        append_bezier_coords(segments,
                             [p[1] + ox, p[2] + oy], [p[3] + ox, p[4] + oy],
                             [p[5] + ox, p[6] + oy], [p[7] + ox, p[8] + oy])
      end
      segments
    end

    def self.append_ellipse_coords(segments, cx, cy, rx, ry)
      previous = nil
      (0..ARC_SEGMENTS).each do |i|
        angle = 2.0 * Math::PI * i / ARC_SEGMENTS
        current = [cx + rx * Math.cos(angle), cy + ry * Math.sin(angle)]
        segments << [previous[0], previous[1], current[0], current[1]] if previous
        previous = current
      end
    end

    # Continuous closed perimeter: bottom line, BR arc, right line, TR arc,
    # top line, TL arc, left line, BL arc. Chained order matters — the
    # definition builder joins these into one smooth curve.
    def self.append_rounded_rect_coords(segments, x, y, w, h, r)
      r = [[r.to_f, 0.0].max, [w, h].min / 2.0].min
      quarter = [(ARC_SEGMENTS / 4).to_i, 2].max
      points = []
      corner = lambda do |cx, cy, a1|
        (0..quarter).each do |i|
          angle = (a1 + 90.0 * i / quarter) * Math::PI / 180.0
          points << [cx + r * Math.cos(angle), cy + r * Math.sin(angle)]
        end
      end
      points << [x + r, y]
      points << [x + w - r, y]
      corner.call(x + w - r, y + r, 270.0) if r > 0
      points << [x + w, y + h - r]
      corner.call(x + w - r, y + h - r, 0.0) if r > 0
      points << [x + r, y + h]
      corner.call(x + r, y + h - r, 90.0) if r > 0
      points << [x, y + r]
      corner.call(x + r, y + r, 180.0) if r > 0
      points << [x + r, y]
      previous = nil
      points.each do |current|
        if previous &&
           ((previous[0] - current[0]).abs > 1.0e-9 ||
            (previous[1] - current[1]).abs > 1.0e-9)
          segments << [previous[0], previous[1], current[0], current[1]]
        end
        previous = current
      end
    end

    def self.append_bezier_coords(segments, p0, p1, p2, p3)
      previous = nil
      (0..BEZIER_SEGMENTS).each do |i|
        t = i / BEZIER_SEGMENTS.to_f
        u = 1.0 - t
        current = [
          u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0],
          u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1]
        ]
        segments << [previous[0], previous[1], current[0], current[1]] if previous
        previous = current
      end
    end

    def self.append_arc_coords(segments, cx, cy, radius, a1, a2)
      previous = nil
      (0..ARC_SEGMENTS).each do |i|
        angle = (a1 + (a2 - a1) * i / ARC_SEGMENTS.to_f) * Math::PI / 180.0
        current = [cx + radius * Math.cos(angle), cy + radius * Math.sin(angle)]
        if previous
          segments << [previous[0], previous[1], current[0], current[1]]
        end
        previous = current
      end
    end

    # Flat list of ghost-preview segment endpoints (Point3d pairs), centered.
    def self.segments_for(block)
      segment_coords_for(block, true).each_with_object([]) do |segment, points|
        points << pt(segment[0], segment[1]) << pt(segment[2], segment[3])
      end
    end

    # One validation + one expansion producing coordinates and their
    # parallel line styles together, so the two arrays can never drift out
    # of alignment and dialog payloads do not pay for the work twice.
    def self.maximum_fill_area(primitives)
      max_area = 0.0
      primitives.each do |primitive|
        next unless primitive[0] == "r" || primitive[0] == "rr"
        area = primitive[3].to_f * primitive[4].to_f
        max_area = area if area > max_area
      end
      max_area
    end

    def self.expanded_coords_and_styles(block, centered = false)
      validate_block!(block)
      max_area = maximum_fill_area(block["prims"])
      segments = []
      styles = []
      insertion = insertion_point_for(block)
      ox = centered ? -insertion[0] : 0.0
      oy = centered ? -insertion[1] : 0.0
      block["prims"].each do |primitive|
        style = style_for_primitive(primitive, block, max_area)
        before = segments.length
        append_primitive_coords(segments, primitive, ox, oy)
        (segments.length - before).times { styles << style }
      end
      [segments, styles]
    end

    def self.style_for_primitive(primitive, block, max_area)
      type = primitive[0]
      arity = PRIMITIVE_ARITY[type]
      if arity && primitive.length == arity + 1 && primitive[-1].is_a?(String)
        return primitive[-1]
      end
      if block["cat"] == "openings" && type == "a"
        "dashed"
      elsif type == "c" && primitive[3].to_f <= 60.0
        "thin"
      elsif (type == "r" || type == "rr") &&
            primitive[1].to_f == 0.0 && primitive[2].to_f == 0.0 &&
            primitive[3].to_f == block["w"].to_f &&
            primitive[4].to_f == block["d"].to_f
        "thick"
      elsif (type == "r" || type == "rr") && max_area > 40000.0 &&
            (primitive[3].to_f * primitive[4].to_f) >= max_area - 1.0e-6
        "thick"
      else
        "normal"
      end
    end

    # Non-parametric blocks resize by stretching their linework. Scaling the
    # tessellated segments would rewrite every circle, arc and rounded corner as
    # dozens of individually selectable loose edges, so each primitive is mapped
    # in place and keeps its native construction wherever the two axis scales
    # allow it to stay representable.
    def self.scale_primitives(primitives, sx, sy, block)
      return primitives if sx == 1 && sy == 1
      uniform = (sx - sy).abs < 1.0e-9
      max_area = maximum_fill_area(primitives)
      primitives.each_with_object([]) do |primitive, out|
        style = style_for_primitive(primitive, block, max_area)
        scale_primitive(primitive, sx, sy, uniform, style, out)
      end
    end

    def self.scale_primitive(p, sx, sy, uniform, style, out)
      case p[0]
      when "l"
        out << ["l", p[1] * sx, p[2] * sy, p[3] * sx, p[4] * sy, style]
      when "r"
        out << ["r", p[1] * sx, p[2] * sy, p[3] * sx, p[4] * sy, style]
      when "e"
        out << ["e", p[1] * sx, p[2] * sy, p[3] * sx, p[4] * sy, style]
      when "b"
        out << ["b", p[1] * sx, p[2] * sy, p[3] * sx, p[4] * sy,
                p[5] * sx, p[6] * sy, p[7] * sx, p[8] * sy, style]
      when "c"
        # A stretched circle is an ellipse, which still draws as one curve.
        out << (uniform ? ["c", p[1] * sx, p[2] * sy, p[3] * sx, style]
                        : ["e", p[1] * sx, p[2] * sy, p[3] * sx, p[3] * sy, style])
      when "a"
        if uniform
          out << ["a", p[1] * sx, p[2] * sy, p[3] * sx, p[4], p[5], style]
        else
          tessellate_primitive(p, sx, sy, style, out)
        end
      when "rr"
        if uniform
          out << ["rr", p[1] * sx, p[2] * sy, p[3] * sx, p[4] * sy, p[5] * sx, style]
        else
          tessellate_primitive(p, sx, sy, style, out)
        end
      else
        tessellate_primitive(p, sx, sy, style, out)
      end
    end

    def self.tessellate_primitive(p, sx, sy, style, out)
      segments = []
      append_primitive_coords(segments, p, 0, 0)
      segments.each do |s|
        out << ["l", s[0] * sx, s[1] * sy, s[2] * sx, s[3] * sy, style]
      end
      out
    end

    # Parallel style per expanded segment ("thick"/"normal"/"thin"/"dashed").
    # Explicit trailing flags win; otherwise the largest rect outlines go
    # thick, small circles go thin and opening swings go dashed, so catalog
    # cards read with cut-line hierarchy without retagging every block.
    # Counts are measured with the same expansion the thumbnails use, so
    # rounded rectangles with square corners stay aligned.
    def self.segment_styles_for(block)
      expanded_coords_and_styles(block, false)[1]
    end

    def self.tag_for(model)
      layer = model.layers[TAG_NAME]
      layer || model.layers.add(TAG_NAME)
    end

    # ------------------------------------------------------------------
    # Persistent catalog state and personal libraries
    # ------------------------------------------------------------------

    def self.read_json_default(key, fallback)
      raw = Sketchup.read_default(PREF_KEY, key, nil)
      return fallback if raw.nil?
      return raw if raw.is_a?(Array) || raw.is_a?(Hash)
      text = raw.to_s
      return fallback if text.empty?
      JSON.parse(text)
    rescue ScriptError, StandardError => e
      log_error("read #{key}", e)
      fallback
    end

    def self.write_json_default(key, value)
      json = JSON.generate(value)
      Sketchup.write_default(PREF_KEY, key, json.inspect[1...-1])
      value
    end

    def self.boolean_value(value)
      value == true || value.to_s.downcase == "true" || value.to_s == "1"
    end

    def self.string_list(key, maximum)
      values = read_json_default(key, [])
      return [] unless values.is_a?(Array)
      result = []
      values.each do |value|
        id = value.to_s
        next if id.empty? || result.include?(id)
        result << id
        break if result.length >= maximum
      end
      result
    end

    def self.favorites
      string_list("favorites", MAX_FAVORITES)
    end

    def self.recents
      string_list("recents", MAX_RECENTS)
    end

    def self.set_favorite(id, enabled = nil)
      block_id = id.to_s
      return favorites if block_id.empty?
      values = favorites
      requested = enabled.nil? ? !values.include?(block_id) : boolean_value(enabled)
      values.delete(block_id)
      values.unshift(block_id) if requested
      values = values[0, MAX_FAVORITES]
      write_json_default("favorites", values)
      push_library_state
      values
    end

    def self.record_recent(id)
      block_id = id.to_s
      return recents if block_id.empty?
      values = recents
      values.delete(block_id)
      values.unshift(block_id)
      values = values[0, MAX_RECENTS]
      write_json_default("recents", values)
      push_library_state
      values
    end

    def self.preferences
      raw = read_json_default("preferences", {})
      raw = {} unless raw.is_a?(Hash)
      result = DEFAULT_PREFERENCES.dup
      result["repeat"] = boolean_value(raw["repeat"]) if raw.key?("repeat")
      result["flip"] = boolean_value(raw["flip"]) if raw.key?("flip")
      result["smartAlign"] = boolean_value(raw["smartAlign"]) if raw.key?("smartAlign")
      result["proportional"] = boolean_value(raw["proportional"]) if raw.key?("proportional")
      if raw.key?("angle") && raw["angle"].to_f.finite?
        result["angle"] = raw["angle"].to_f % 360.0
      end
      anchor = raw["anchor"].to_s
      result["anchor"] = anchor if ANCHORS.include?(anchor)
      density = raw["density"].to_s
      result["density"] = density if %w[compact comfortable spacious].include?(density)
      view = raw["view"].to_s
      result["view"] = view if %w[sets all recent favorites].include?(view)
      result["query"] = raw["query"].to_s[0, 200] if raw.key?("query")
      result
    end

    def self.set_preference(key, value, apply_to_tool = true)
      name = key.to_s
      return preferences unless PREFERENCE_KEYS.include?(name)
      values = preferences
      case name
      when "repeat", "flip", "smartAlign", "proportional"
        values[name] = boolean_value(value)
      when "angle"
        angle = to_num(value)
        values[name] = angle.finite? ? angle % 360.0 : 0.0
      when "anchor"
        values[name] = value.to_s if ANCHORS.include?(value.to_s)
      when "density"
        values[name] = value.to_s if %w[compact comfortable spacious].include?(value.to_s)
      when "view"
        values[name] = value.to_s if %w[sets all recent favorites].include?(value.to_s)
      when "query"
        values[name] = value.to_s[0, 200]
      end
      write_json_default("preferences", values)
      if apply_to_tool && @placement_tool && @placement_tool.respond_to?(:apply_preference)
        @placement_tool.apply_preference(name, values[name])
      end
      values
    end

    def self.persistable_block(block)
      copy = {}
      %w[id name cat w d prims source insert insertion tags aliases keywords
         createdAt sleep_w sleep_d bed_x nightstand_count nightstand_width nightstand_depth nightstand_gap hinge preset set_items configuration detail_primitives layout_width layout_depth component_dimensions
         frame frame_depth clear_w wall_piece].each do |key|
        copy[key] = block[key] if block.key?(key)
      end
      copy
    end

    def self.safe_slug(value, fallback)
      slug = value.to_s.downcase.gsub(/[^a-z0-9_-]+/, "_")
      slug = slug.gsub(/\A_+|_+\z/, "")
      slug = fallback if slug.empty?
      slug[0, 60]
    end

    def self.catalog_category(value, fallback = "living")
      candidate = safe_slug(value, fallback)
      candidate = CATEGORY_MIGRATIONS[candidate] || candidate
      return candidate if CATEGORIES.any? { |category| category[0] == candidate }
      fallback
    end

    def self.clean_tags(value)
      values = value.is_a?(Array) ? value : value.to_s.split(/[,;]/)
      result = []
      values.each do |tag|
        clean = tag.to_s.strip[0, 40]
        next if clean.empty? || result.include?(clean)
        result << clean
        break if result.length >= 20
      end
      result
    end

    def self.clean_set_items(value)
      return {} unless value.is_a?(Hash)
      result = {}
      value.each do |name, count|
        key = safe_slug(name, "item")
        amount = begin
          Integer(count)
        rescue ArgumentError, TypeError => e
          log_error("set item count", e)
          0
        end
        next if amount <= 0 || result.key?(key)
        result[key] = [amount, 99].min
        break if result.length >= 20
      end
      result
    end

    def self.sanitize_user_block(raw, source, id_prefix = nil)
      raise ArgumentError, "block must be an object" unless raw.is_a?(Hash)
      block = JSON.parse(JSON.generate(raw))
      original_id = safe_slug(block["id"], "block")
      block["id"] = id_prefix ? "#{id_prefix}#{original_id}" : original_id
      block["name"] = block["name"].to_s.strip[0, 100]
      block["name"] = "Untitled Block" if block["name"].empty?
      block["cat"] = catalog_category(block["cat"], "living")
      block["source"] = source
      block["tags"] = clean_tags(block["tags"] || block["keywords"])
      if block["preset"] == true
        block["set_items"] = clean_set_items(block["set_items"])
      else
        block.delete("preset")
        block.delete("set_items")
      end
      block["w"] = block["w"].to_f if block["w"].is_a?(Numeric)
      block["d"] = block["d"].to_f if block["d"].is_a?(Numeric)
      if block["insert"].is_a?(Array) && block["insert"].length == 2
        block["insert"] = [block["insert"][0].to_f, block["insert"][1].to_f]
      else
        block.delete("insert")
      end
      validate_block!(block)
      block
    end

    def self.my_blocks
      raw = read_json_default("my_blocks", [])
      return [] unless raw.is_a?(Array)
      result = []
      raw.each do |block|
        begin
          result << sanitize_user_block(block, "my_blocks")
        rescue StandardError => e
          log_error("saved block", e)
        end
      end
      result
    end

    def self.save_my_blocks(blocks)
      raise ArgumentError, "My Blocks can contain at most #{MAX_MY_BLOCKS} blocks." if
        blocks.length > MAX_MY_BLOCKS
      values = blocks.map { |block| persistable_block(block) }
      write_json_default("my_blocks", values)
    end

    def self.packs
      raw = read_json_default("packs", [])
      return [] unless raw.is_a?(Array)
      result = []
      raw.each do |pack|
        next unless pack.is_a?(Hash) && pack["blocks"].is_a?(Array)
        id = safe_slug(pack["id"], "pack")
        source = "pack:#{id}"
        blocks = []
        pack["blocks"].each do |block|
          begin
            # Stored pack ids are already globally prefixed.
            prefix = "pack_#{id}_"
            original = block["id"].to_s
            blocks << sanitize_user_block(block.merge("id" => original.sub(/\A#{Regexp.escape(prefix)}/, "")), source, prefix)
          rescue StandardError => e
            log_error("saved pack block", e)
          end
        end
        result << {
          "id" => id,
          "name" => pack["name"].to_s.strip[0, 100],
          "blocks" => blocks
        }
      end
      result
    end

    def self.save_packs(values)
      raise ArgumentError, "You can import at most #{MAX_PACKS} packs." if
        values.length > MAX_PACKS
      stored = values.map do |pack|
        if pack["blocks"].length > MAX_PACK_BLOCKS
          raise ArgumentError, "A pack can contain at most #{MAX_PACK_BLOCKS} blocks."
        end
        {
          "id" => pack["id"],
          "name" => pack["name"],
          "blocks" => pack["blocks"].map { |block| persistable_block(block) }
        }
      end
      write_json_default("packs", stored)
    end

    def self.pack_blocks
      values = []
      packs.each { |pack| values.concat(pack["blocks"]) }
      values
    end

    def self.catalog_block_by_id(id)
      block = block_by_id(id.to_s)
      return block if block
      (my_blocks + pack_blocks).each { |item| return item if item["id"] == id.to_s }
      current_model_blocks.each { |item| return item if item["id"] == id.to_s }
      nil
    end

    def self.block_from_definition_segments(block, segments)
      return nil if segments.nil? || segments.empty?
      coordinates = segments.map do |segment|
        [segment[0].x / MM, segment[0].y / MM,
         segment[1].x / MM, segment[1].y / MM]
      end
      xs = []; ys = []
      coordinates.each do |line|
        xs << line[0] << line[2]
        ys << line[1] << line[3]
      end
      min_x = xs.min; min_y = ys.min
      copy = JSON.parse(JSON.generate(block))
      copy["w"] = [xs.max - min_x, 0.001].max
      copy["d"] = [ys.max - min_y, 0.001].max
      copy["insert"] = [-min_x, -min_y]
      copy.delete("detail_primitives")
      copy["prims"] = coordinates.map do |line|
        ["l", line[0] - min_x, line[1] - min_y,
         line[2] - min_x, line[3] - min_y]
      end
      copy["name"] = "#{copy['name']} — Edited"
      validate_block!(copy)
      copy
    end

    def self.definition_signature(definition)
      segments = definition_segments(definition) || []
      Digest::SHA256.hexdigest(JSON.generate(segments.map { |a,b| canonical_segment(a,b) }.sort))
    end

    def self.model_definition_identity(definition)
      return definition.persistent_id.to_s if definition.respond_to?(:persistent_id)
      definition.name.to_s
    end

    def self.current_model_blocks
      model = Sketchup.active_model
      return [] unless model && model.respond_to?(:definitions)
      values = []
      ids = []
      model.definitions.each do |definition|
        next unless owned_definition?(definition)
        raw = definition.get_attribute(PREF_KEY, "block_json")
        block = nil
        begin
          block = sanitize_user_block(JSON.parse(raw.to_s), "current_model") unless raw.to_s.empty?
        rescue StandardError => e
          log_error("current model block", e)
        end
        unless block
          known = block_by_id(definition.get_attribute(PREF_KEY, "block_id").to_s)
          block = known ? sanitize_user_block(known, "current_model") : nil
        end
        if block && !definition_geometry_matches?(definition, block)
          begin
            block = block_from_definition_segments(block, definition_segments(definition))
          rescue StandardError => e
            # A user-edited definition can contain malformed or partial edges.
            # One bad definition must not blank the whole catalog.
            log_error("current model block geometry", e)
            block = nil
          end
        end
        if block
          original_id = safe_slug(block["id"], "block")
          definition_key = definition.get_attribute(PREF_KEY, "geometry_key").to_s
          definition_key = Digest::SHA256.hexdigest(definition.name.to_s)[0, 12] if
            definition_key.empty?
          definition_key += "_" + definition_signature(definition)[0,12] if block["name"].end_with?(" — Edited")
          block["id"] = "model_#{safe_slug(definition_key, 'definition')}_#{original_id}"
          identity = model_definition_identity(definition)
          if ids.include?(block["id"])
            block["id"] += "_#{Digest::SHA256.hexdigest(identity)[0, 16]}"
          end
          block["model_identity"] = identity
          block["model_signature"] = definition_signature(definition)
          block["model_geometry"] = geometry_key(block)
        end
        next unless block && !ids.include?(block["id"])
        ids << block["id"]
        values << block
      end
      values
    end

    def self.library_map
      result = {
        "built_in" => BLOCKS,
        "my_blocks" => my_blocks,
        "current_model" => current_model_blocks
      }
      packs.each { |pack| result["pack:#{pack['id']}"] = pack["blocks"] }
      result
    end

    def self.library_sources
      libraries = library_map
      all_count = libraries.values.inject(0) { |total, blocks| total + blocks.length }
      sources = [
        { "id" => "built_in", "name" => "Built-in", "kind" => "built_in",
          "count" => libraries["built_in"].length },
        { "id" => "my_blocks", "name" => "My Blocks", "kind" => "user",
          "count" => libraries["my_blocks"].length },
        { "id" => "current_model", "name" => "Current Model", "kind" => "model",
          "count" => libraries["current_model"].length }
      ]
      packs.each do |pack|
        sources << { "id" => "pack:#{pack['id']}", "name" => pack["name"], "kind" => "pack",
                     "count" => pack["blocks"].length }
      end
      sources << { "id" => "all", "name" => "All libraries", "kind" => "all",
                   "count" => all_count }
      sources
    end

    def self.active_source
      requested = Sketchup.read_default(PREF_KEY, "active_source", "built_in").to_s
      return "all" if requested == "all"
      library_map.key?(requested) ? requested : "built_in"
    end

    def self.set_active_source(source)
      id = source.to_s
      id = "built_in" unless id == "all" || library_map.key?(id)
      Sketchup.write_default(PREF_KEY, "active_source", id)
      id
    end

    def self.callback_data(value)
      return value if value.is_a?(Hash)
      text = value.to_s.strip
      return {} if text.empty?
      parsed = JSON.parse(text)
      parsed.is_a?(Hash) ? parsed : { "value" => parsed }
    rescue JSON::ParserError => e
      # A plain catalog ID is also a supported callback argument.
      log_error("callback JSON", e) if text[0, 1] == "{" || text[0, 1] == "["
      { "value" => value }
    end

    def self.identity_transformation
      Geom::Transformation.new
    end

    def self.collect_entity_segments(entity, transformation, segments, visited)
      return if entity.nil?
      object_id = entity.object_id
      return if visited.include?(object_id)
      visited << object_id

      if entity.respond_to?(:start) && entity.respond_to?(:end)
        from_vertex = entity.start
        to_vertex = entity.end
        if from_vertex.respond_to?(:position) && to_vertex.respond_to?(:position)
          from = from_vertex.position.transform(transformation)
          to = to_vertex.position.transform(transformation)
          segments << [from, to]
        end
        visited.delete(object_id)
        return
      end

      child_transformation = transformation
      if entity.respond_to?(:transformation) && entity.transformation
        child_transformation = transformation * entity.transformation
      end
      children = nil
      if entity.respond_to?(:definition) && entity.definition
        children = entity.definition.entities
      elsif entity.respond_to?(:entities)
        children = entity.entities
      elsif entity.respond_to?(:edges)
        children = entity.edges
      end
      children.each do |child|
        collect_entity_segments(child, child_transformation, segments, visited)
      end if children && children.respond_to?(:each)
      visited.delete(object_id)
    end

    def self.block_from_selection(model, options = {})
      unless model && model.respond_to?(:selection) && model.selection
        raise ArgumentError, "Select linework or a component first."
      end
      entities = model.selection.respond_to?(:to_a) ? model.selection.to_a : model.selection
      raise ArgumentError, "Select linework or a component first." if entities.empty?

      segments = []
      visited = []
      entities.each do |entity|
        collect_entity_segments(entity, identity_transformation, segments, visited)
      end
      raise ArgumentError, "The selection contains no usable edges." if segments.empty?

      elevations = []
      segments.each do |segment|
        elevations << segment[0].z / MM << segment[1].z / MM
      end
      if elevations.max - elevations.min > PLANAR_TOLERANCE_MM
        raise ArgumentError,
              "The selection must be planar (within #{PLANAR_TOLERANCE_MM} mm)."
      end

      numeric = []
      seen = []
      segments.each do |segment|
        x1 = segment[0].x / MM
        y1 = segment[0].y / MM
        x2 = segment[1].x / MM
        y2 = segment[1].y / MM
        key = [x1.round(6), y1.round(6), x2.round(6), y2.round(6)]
        reverse = [key[2], key[3], key[0], key[1]]
        next if seen.include?(key) || seen.include?(reverse)
        next if key[0] == key[2] && key[1] == key[3]
        seen << key
        numeric << [x1, y1, x2, y2]
        if numeric.length > MAX_BLOCK_PRIMITIVES
          raise ArgumentError, "The selection has too many edges (maximum #{MAX_BLOCK_PRIMITIVES})."
        end
      end
      raise ArgumentError, "The selection contains no usable edges." if numeric.empty?

      xs = []; ys = []
      numeric.each do |line|
        xs << line[0] << line[2]
        ys << line[1] << line[3]
      end
      min_x = xs.min; min_y = ys.min
      width = [xs.max - min_x, 0.001].max
      depth = [ys.max - min_y, 0.001].max
      primitives = numeric.map do |line|
        ["l", line[0] - min_x, line[1] - min_y,
         line[2] - min_x, line[3] - min_y]
      end

      name = options["name"].to_s.strip
      name = "Saved Selection" if name.empty?
      category = catalog_category(options["category"] || options["cat"], "living")
      insertion_mode = (options["insertionPoint"] || options["insertion"] || "center").to_s
      insertion = case insertion_mode
                  when "lower_left", "corner" then [0.0, 0.0]
                  when "back" then [width / 2.0, depth]
                  when "upper_left" then [0.0, depth]
                  when "upper_right" then [width, depth]
                  when "lower_right" then [width, 0.0]
                  else [width / 2.0, depth / 2.0]
                  end
      if options["insert"].is_a?(Array) && options["insert"].length == 2
        insertion = [options["insert"][0].to_f, options["insert"][1].to_f]
        insertion_mode = "custom"
      end
      stamp = Time.now.to_f
      digest = Digest::SHA256.hexdigest(JSON.generate([name, primitives, stamp]))[0, 12]
      sanitize_user_block({
        "id" => "my_#{digest}",
        "name" => name,
        "cat" => category,
        "w" => width,
        "d" => depth,
        "prims" => primitives,
        "insert" => insertion,
        "insertion" => insertion_mode,
        "tags" => clean_tags(options["tags"]),
        "createdAt" => stamp
      }, "my_blocks")
    end

    def self.add_selection(payload = nil)
      options = callback_data(payload)
      if options.empty?
        category_names = CATEGORIES.map { |category| category[1] }
        insertion_names = ["Center", "Corner", "Back center"]
        result = UI.inputbox(
          ["Name", "Category", "Tags", "Insertion point"],
          ["Saved Selection", "Living", "", "Center"],
          ["", category_names.join("|"), "", insertion_names.join("|")],
          "Add Selection to #{PRODUCT_NAME}"
        )
        return nil unless result
        category = CATEGORIES.find do |entry|
          entry[1].to_s.downcase == result[1].to_s.downcase ||
            entry[0].to_s.downcase == result[1].to_s.downcase
        end
        insertion = case result[3].to_s.downcase
                    when "corner" then "corner"
                    when "back center", "back" then "back"
                    else "center"
                    end
        options = {
          "name" => result[0],
          "category" => category ? category[0] : "living",
          "tags" => result[2],
          "insertionPoint" => insertion
        }
      end
      block = block_from_selection(Sketchup.active_model, options)
      values = my_blocks
      if values.length >= MAX_MY_BLOCKS
        raise ArgumentError, "My Blocks is full (maximum #{MAX_MY_BLOCKS})."
      end
      values.unshift(block)
      save_my_blocks(values)
      set_active_source("my_blocks")
      refresh_dialog
      block
    rescue StandardError => e
      log_error("add selection", e)
      UI.messagebox("#{PRODUCT_NAME} could not save the selection:\n#{e.message}")
      nil
    end

    def self.remove_my_block(id)
      values = my_blocks
      before = values.length
      values.delete_if { |block| block["id"] == id.to_s }
      if values.length != before
        save_my_blocks(values)
        prune_saved_id(id)
      end
      refresh_dialog
      values.length != before
    end

    def self.import_pack(path = nil)
      if path.to_s.empty? && UI.respond_to?(:openpanel)
        path = UI.openpanel("Import #{PRODUCT_NAME} Pack", "", "JSON Files|*.json||")
      end
      return nil if path.to_s.empty?
      if File.size(path.to_s) > MAX_PACK_BYTES
        raise ArgumentError, "The pack is larger than #{MAX_PACK_BYTES / (1024 * 1024)} MB."
      end
      bytes = File.binread(path.to_s)
      if bytes.bytesize > MAX_PACK_BYTES
        raise ArgumentError, "The pack is larger than #{MAX_PACK_BYTES / (1024 * 1024)} MB."
      end
      # binread hands back ASCII-8BIT, which JSON.generate later refuses to
      # encode once a pack carries non-ASCII block names.
      pack_text = bytes.dup.force_encoding("UTF-8")
      raise ArgumentError, "Not a compatible #{PRODUCT_NAME} pack." unless pack_text.valid_encoding?
      manifest = JSON.parse(pack_text)
      unless manifest.is_a?(Hash) && manifest["format"] == PACK_FORMAT &&
             manifest["schema"].to_i == LIBRARY_SCHEMA && manifest["blocks"].is_a?(Array)
        raise ArgumentError, "Not a compatible #{PRODUCT_NAME} pack."
      end
      if manifest["blocks"].empty? || manifest["blocks"].length > MAX_PACK_BLOCKS
        raise ArgumentError, "A pack must contain 1–#{MAX_PACK_BLOCKS} blocks."
      end
      pack_id = Digest::SHA256.hexdigest(JSON.generate(manifest))[0, 12]
      source = "pack:#{pack_id}"
      prefix = "pack_#{pack_id}_"
      invalid_blocks = 0
      blocks = manifest["blocks"].each_with_object([]) do |raw, result|
        begin
          result << sanitize_user_block(raw, source, prefix)
        rescue StandardError => e
          invalid_blocks += 1
          log_error("imported pack block", e)
        end
      end
      raise ArgumentError, "The pack contains no valid blocks." if blocks.empty?
      blocks = unique_block_ids(blocks)
      pack = {
        "id" => pack_id,
        "name" => manifest["name"].to_s.strip[0, 100],
        "blocks" => blocks
      }
      pack["name"] = File.basename(path.to_s, ".*") if pack["name"].empty?
      if invalid_blocks > 0 && Sketchup.respond_to?(:set_status_text)
        Sketchup.set_status_text(
          "#{PRODUCT_NAME}: skipped #{invalid_blocks} invalid imported block(s)."
        )
      end
      values = packs
      values.delete_if { |item| item["id"] == pack_id }
      if values.length >= MAX_PACKS
        raise ArgumentError, "The imported-pack limit is #{MAX_PACKS}. Remove a pack first."
      end
      values.unshift(pack)
      save_packs(values)
      set_active_source(source)
      refresh_dialog
      pack
    rescue StandardError => e
      log_error("import pack", e)
      UI.messagebox("#{PRODUCT_NAME} could not import the pack:\n#{e.message}")
      nil
    end

    def self.export_pack(source = "my_blocks", path = nil)
      source_id = source.to_s
      blocks = library_map[source_id] || []
      raise ArgumentError, "That library is empty." if blocks.empty?
      source_entry = library_sources.find { |entry| entry["id"] == source_id }
      name = source_entry ? source_entry["name"] : "#{PRODUCT_NAME} Pack"
      if path.to_s.empty? && UI.respond_to?(:savepanel)
        path = UI.savepanel("Export #{PRODUCT_NAME} Pack", "", "#{safe_slug(name, 'plan_crafter_pack')}.json")
      end
      return nil if path.to_s.empty?
      manifest = {
        "format" => PACK_FORMAT,
        "schema" => LIBRARY_SCHEMA,
        "name" => name,
        "blocks" => blocks.map { |block| persistable_block(block) }
      }
      encoded = JSON.generate(manifest)
      raise ArgumentError, "Pack exceeds the 10 MB import limit. Export fewer blocks." if encoded.bytesize > MAX_PACK_BYTES
      File.open(path.to_s, "wb") { |file| file.write(encoded) }
      path.to_s
    rescue StandardError => e
      log_error("export pack", e)
      UI.messagebox("#{PRODUCT_NAME} could not export the pack:\n#{e.message}")
      nil
    end

    def self.remove_pack(id)
      pack_id = id.to_s.sub(/\Apack:/, "")
      values = packs
      before = values.length
      removed_ids = []
      values.each do |pack|
        if pack["id"] == pack_id
          removed_ids = pack["blocks"].map { |block| block["id"] }
        end
      end
      values.delete_if { |pack| pack["id"] == pack_id }
      if values.length != before
        save_packs(values)
        prune_saved_ids(removed_ids)
      end
      set_active_source("built_in") if active_source == "pack:#{pack_id}"
      refresh_dialog
      values.length != before
    end

    # ------------------------------------------------------------------
    # Placement tool
    # ------------------------------------------------------------------

    # Overlays retain the last placement ghost while another modeling tool is
    # active. Older hosts keep the original Tool#draw fallback.
    if defined?(Sketchup::Overlay)
      class PlacementOverlay < Sketchup::Overlay
        def initialize(tool, model)
          super("demchenko.plan_crafter.placement", "Plan Crafter Preview")
          @tool = tool
          @model = model
        end

        def draw(view)
          @tool.draw_ghost(view) if Sketchup.active_model == @model
        end

        def getExtents
          @tool.getExtents
        end
      end
    end

    def self.attach_placement_overlay(tool)
      detach_placement_overlay
      model = Sketchup.active_model
      return false unless defined?(PlacementOverlay) && model && model.respond_to?(:overlays)
      # Collect first: Overlays#remove invalidates the live collection, so
      # removing from inside each would skip entries.
      stale = []
      model.overlays.each do |overlay|
        stale << overlay if overlay.overlay_id == "demchenko.plan_crafter.placement"
      end
      stale.each { |overlay| model.overlays.remove(overlay) }
      overlay = PlacementOverlay.new(tool, model)
      raise "Could not register placement preview." unless model.overlays.add(overlay)
      @placement_overlay = overlay
      @overlay_model = model
      overlay.enabled = true
      true
    rescue StandardError => e
      log_error("placement overlay", e)
      detach_placement_overlay
      false
    end

    def self.placement_overlay_active?
      @placement_overlay && @placement_overlay.valid? && @placement_overlay.enabled?
    end

    def self.detach_placement_overlay
      if @placement_overlay && @overlay_model && @placement_overlay.valid?
        @overlay_model.overlays.remove(@placement_overlay)
        @overlay_model.active_view.invalidate
      end
    rescue StandardError => e
      log_error("overlay cleanup", e)
    ensure
      @placement_overlay = nil
      @overlay_model = nil
    end

    class PlaceTool
      attr_reader :angle, :flip, :anchor, :repeat

      def initialize(block, options = nil)
        @drawing_model = Sketchup.active_model
        @block = block
        @catalog_id = block["catalog_id"] || block["id"]
        begin
          coords, @styles = CadDrawer.expanded_coords_and_styles(block, true)
          @segs = coords.each_with_object([]) do |segment, points|
            points << CadDrawer.pt(segment[0], segment[1]) << CadDrawer.pt(segment[2], segment[3])
          end
        rescue StandardError => e
          CadDrawer.log_error("placement geometry", e)
          @segs = CadDrawer.segments_for(block)
          @styles = nil
        end
        supplied = options.is_a?(Hash) ? options : {}
        settings = CadDrawer.preferences.merge(supplied)
        @angle_offset = settings["angle"].to_f % 360.0
        @angle = @angle_offset
        @flip = CadDrawer.boolean_value(settings["flip"])
        @repeat = CadDrawer.boolean_value(settings["repeat"])
        @smart_align = CadDrawer.boolean_value(settings["smartAlign"])
        @anchors = %w[center back corner front left right]
        tags = @block["tags"].is_a?(Array) ? @block["tags"] : []
        door_like = tags.any? { |tag| tag.to_s.downcase == "door" } ||
                    @block["name"].to_s.downcase =~ /\bdoor\b/
        has_hinge = door_like &&
                    (@block["hinge"] || @block["prims"].any? { |primitive| primitive[0] == "a" })
        @anchors << "hinge" if has_hinge
        @anchors << "insertion" if @block["insert"].is_a?(Array)
        requested_anchor = supplied.key?("anchor") ? supplied["anchor"].to_s : nil
        requested_anchor = "insertion" if requested_anchor.nil? && @anchors.include?("insertion")
        requested_anchor ||= settings["anchor"].to_s
        @anchor = @anchors.include?(requested_anchor) ? requested_anchor : "center"
        @pos = nil
        # Arrow keys step the ghost away from the cursor; the next mouse move
        # picks the cursor up again and drops the offset.
        @nudge = [0.0, 0.0]
        @wall_angle = nil
        @edge_angle = nil
        @direction_locked = false
        @facing = nil
        @tab_down_seen = false
        @ip = Sketchup::InputPoint.new
      end

      def activate
        @deactivated = false
        CadDrawer.placement_tool_activated(self)
        update_status_text
        Sketchup.vcb_label = "Angle"
        Sketchup.vcb_value = @angle.round(1).to_s
        CadDrawer.push_placement_status(status_payload)
      end

      def deactivate(view)
        @deactivated = true
        unless CadDrawer.placement_overlay_active?
          CadDrawer.placement_tool_deactivated(self)
        end
        view.invalidate
      end

      def onCancel(_reason, view)
        model = Sketchup.active_model
        model.select_tool(nil) if model && model.equal?(@drawing_model) && !@deactivated
        CadDrawer.placement_tool_deactivated(self)
        view.invalidate
      end

      # Required for onUserText to receive typed input (angle / "f" to flip).
      def enableVCB?
        true
      end

      def onMouseMove(flags, x, y, view)
        pick_at(view, x, y, flags)
        update_status_text
        CadDrawer.push_placement_status(status_payload)
        view.invalidate
      end

      def onKeyDown(key, _repeat, flags, view)
        if key == 9 # Tab cycles insertion anchors (delivered on key-down on Windows).
          @tab_down_seen = true
          cycle_anchor
          update_status_text
          CadDrawer.set_preference("anchor", @anchor)
          CadDrawer.push_placement_status(status_payload)
          view.invalidate
          return true
        end
        @tab_down_seen = false
        if key == 65 || key == 97 # A locks alignment to the currently inferred edge.
          if @wall_angle
            @wall_angle=nil
          else
            @facing=nil
            @wall_angle=edge_angle_at_input
            @angle_offset=0.0 if @wall_angle
          end
          @angle=@wall_angle if @wall_angle
          update_status_text
          view.invalidate
          return true
        end
        # 70/102 = "F"/"f" (keycodes differ per OS; onUserText "f" also works)
        if key == 70 || key == 102
          @flip = !@flip
          CadDrawer.set_preference("flip", @flip)
          update_status_text
          CadDrawer.push_placement_status(status_payload)
          view.invalidate
          return true
        end
        if key == 82 || key == 114 # R toggles one-shot/repeat placement.
          @repeat = !@repeat
          CadDrawer.set_preference("repeat", @repeat, false)
          update_status_text
          CadDrawer.push_placement_status(status_payload)
          view.invalidate
          return true
        end
        direction = { VK_DOWN => "down", VK_RIGHT => "right", VK_UP => "up", VK_LEFT => "left" }[key]
        return false unless direction
        # Plain arrows step the ghost across the drawing so a block can be
        # lined up without walking the cursor back; with Shift held they keep
        # their old job of pointing the front of the block.
        shift_down?(flags) ? face(direction) : nudge(direction)
        view.invalidate
        true
      end

      # 50 mm keeps a click-free way to correct a placement that landed a
      # little off, and the steps stay useful whatever the drawing unit is.
      NUDGE_STEP = 50.0
      NUDGE_VECTORS = {
        "left" => [-1.0, 0.0], "right" => [1.0, 0.0],
        "up" => [0.0, 1.0], "down" => [0.0, -1.0]
      }.freeze

      def shift_down?(flags)
        mask = defined?(CONSTRAIN_MODIFIER_MASK) ? CONSTRAIN_MODIFIER_MASK : 4
        (flags.to_i & mask) != 0
      end

      def nudge(direction)
        delta = NUDGE_VECTORS[direction.to_s]
        return false unless delta && @pos
        @nudge = [@nudge[0] + delta[0] * NUDGE_STEP, @nudge[1] + delta[1] * NUDGE_STEP]
        update_status_text
        CadDrawer.push_placement_status(status_payload)
        refresh_view
        true
      end

      # Symbols are drawn facing -Y (front at y = 0, back at y = d), so the
      # front points down the screen in plan at 0 degrees.
      FACING_ANGLES = { "down" => 0.0, "right" => 90.0, "up" => 180.0, "left" => 270.0 }.freeze

      # Arrow keys point the front of the block in a plan direction. The
      # choice is absolute, so it is pinned against edge alignment until the
      # next rotation, typed angle or alignment change.
      def face(direction)
        angle = FACING_ANGLES[direction.to_s]
        return false unless angle
        @facing = direction.to_s
        @angle_offset = angle
        @angle = angle
        Sketchup.vcb_value = @angle.round(1).to_s
        update_status_text
        CadDrawer.push_placement_status(status_payload)
        refresh_view
        true
      end

      # macOS never delivers Tab through onKeyDown, so anchor cycling is
      # picked up on key-up instead (a long-standing SketchUp platform
      # quirk). Windows fires both events; the @tab_down_seen flag makes
      # sure a press cycles exactly once per platform.
      def onKeyUp(key, _repeat, _flags, view)
        mac_tab = Sketchup.platform == :platform_osx && (key == 9 || key == 15)
        return false unless key == 9 || mac_tab
        if @tab_down_seen
          @tab_down_seen = false # Already cycled in onKeyDown.
          return false
        end
        cycle_anchor
        update_status_text
        CadDrawer.set_preference("anchor", @anchor)
        CadDrawer.push_placement_status(status_payload)
        view.invalidate
        true
      end

      def onUserText(text, view)
        s = text.to_s.strip
        if s.downcase == "f"
          @flip = !@flip
          CadDrawer.set_preference("flip", @flip, false)
          update_status_text
          CadDrawer.push_placement_status(status_payload)
          view.invalidate
          return
        end
        if defined?(Sketchup::RegionalSettings) &&
           Sketchup::RegionalSettings.respond_to?(:decimal_separator)
          sep = Sketchup::RegionalSettings.decimal_separator
          s = s.tr(sep, ".") unless sep == "."
        end
        angle = Float(s.delete(" \u00a0"))
        return unless angle.finite?
        @facing = nil
        @angle_offset = angle % 360.0
        @angle = @edge_angle ? (@edge_angle + @angle_offset) % 360.0 : @angle_offset
        CadDrawer.set_preference("angle", @angle_offset)
        Sketchup.vcb_value = @angle.round(1).to_s
        update_status_text
        CadDrawer.push_placement_status(status_payload)
        view.invalidate
      rescue StandardError => e
        CadDrawer.log_error("onUserText", e)
      end

      # The dialog hands focus back with Sketchup.focus, so the very first
      # viewport click can arrive as the window-activating click with no
      # preceding onMouseMove. Picking here means that click still places
      # instead of being silently swallowed.
      def onLButtonDown(flags, x, y, view)
        pick_at(view, x, y, flags) if @pos.nil?
        return unless @pos
        model = Sketchup.active_model
        return unless model && model.equal?(@drawing_model) && !@deactivated
        operation_open = false
        begin
          model.start_operation("Place #{@block['name']}", true)
          operation_open = true
          defn = CadDrawer.definition_for(@block)
          raise "No active model is available." unless defn
          inst = model.active_entities.add_instance(defn, placement_transformation(model))
          inst.layer = CadDrawer.tag_for(model)
          model.commit_operation
          operation_open = false
        rescue StandardError => e
          if operation_open && model.respond_to?(:abort_operation)
            begin
              model.abort_operation
            rescue StandardError => abort_error
              CadDrawer.log_error("abort place #{@block['id']}", abort_error)
            end
          end
          CadDrawer.log_error("place #{@block['id']}", e)
          UI.messagebox("#{PRODUCT_NAME} could not place the block:\n#{e.message}")
          view.invalidate
          return
        end
        # Everything below runs after the instance is committed. Reporting a
        # failure here as "could not place" makes the user click again and place
        # a duplicate, so the follow-up work only ever reaches the log.
        begin
          CadDrawer.record_recent(@catalog_id)
        rescue StandardError => e
          CadDrawer.log_error("recent place #{@block['id']}", e)
        end
        begin
          if @repeat
            # Require a fresh pick for the next repeated placement. Otherwise a
            # fast second click can reuse the previous cursor position.
            @pos = nil
            @nudge = [0.0, 0.0]
            @edge_angle = nil
            @direction_locked = false
          else
            model.select_tool(nil)
            CadDrawer.placement_tool_deactivated(self)
          end
        rescue StandardError => e
          CadDrawer.log_error("placement state #{@block['id']}", e)
        end
        view.invalidate
      end

      def draw(view)
        @ip.draw(view) if @ip.display?
        draw_ghost(view) unless CadDrawer.placement_overlay_active?
      end

      def draw_ghost(view)
        return unless @pos
        tr = transformation
        clearance=CadDrawer.clearance_coords(@block)
        unless clearance.empty?
          insertion=CadDrawer.insertion_point_for(@block)
          pts=clearance.flat_map { |line| line.each_slice(2).map { |x,y| CadDrawer.pt(x-insertion[0],y-insertion[1]).transform(tr) } }
          view.drawing_color=Sketchup::Color.new(40,130,175)
          view.line_width=1
          view.line_stipple='-' if view.respond_to?(:line_stipple=)
          view.draw(GL_LINES,pts)
          view.line_stipple='' if view.respond_to?(:line_stipple=)
        end
        styles = @styles && @styles.length * 2 == @segs.length ? @styles : nil
        if styles
          passes = [
            ["thick", 3, Sketchup::Color.new(10, 10, 10), nil],
            ["normal", 1, Sketchup::Color.new(40, 40, 40), nil],
            ["thin", 1, Sketchup::Color.new(110, 115, 122), nil],
            ["dashed", 1, Sketchup::Color.new(90, 95, 102), "-"]
          ]
          passes.each do |name, width, color, stipple|
            next unless styles.include?(name)
            view.line_width = width
            view.drawing_color = color
            if view.respond_to?(:line_stipple=)
              view.line_stipple = stipple ? stipple : ""
            end
            if stipple
              # Hidden lines draw as connected strips: GL_LINES restarts the
              # stipple on every chord, so a tessellated swing read solid.
              ghost_strips(styles, name).each { |strip| view.draw(GL_LINE_STRIP, strip.map { |p| p.transform(tr) }) }
            else
              pts = []
              styles.each_with_index do |style, i|
                pts << @segs[i * 2].transform(tr) << @segs[i * 2 + 1].transform(tr) if style == name
              end
              view.draw(GL_LINES, pts)
            end
          end
          if view.respond_to?(:line_stipple=)
            view.line_stipple = ""
          end
        else
          pts = @segs.map { |p| p.transform(tr) }
          view.line_width = 1
          view.drawing_color = Sketchup::Color.new(40, 40, 40)
          view.draw(GL_LINES, pts) unless pts.empty?
        end
      end

      # Untransformed point runs for one pen: each segment that starts where
      # the previous one of that pen ended extends the current run.
      def ghost_strips(styles, name)
        @ghost_strips ||= {}
        @ghost_strips[name] ||= begin
          strips = []
          last = nil
          styles.each_with_index do |style, i|
            next unless style == name
            a = @segs[i * 2]; b = @segs[i * 2 + 1]
            if last && last.x == a.x && last.y == a.y && last.z == a.z
              strips.last << b
            else
              strips << [a, b]
            end
            last = b
          end
          strips
        end
      end

      def getExtents
        bb = Geom::BoundingBox.new
        if @pos
          tr = transformation
          @segs.each { |p| bb.add(p.transform(tr)) }
          insertion=CadDrawer.insertion_point_for(@block)
          CadDrawer.clearance_coords(@block).each { |line| line.each_slice(2) { |x,y| bb.add(CadDrawer.pt(x-insertion[0],y-insertion[1]).transform(tr)) } }
        else
          model = Sketchup.active_model
          bb.add(model.bounds) if model
        end
        bb
      end

      def status_payload
        {
          "active" => true,
          "id" => @catalog_id,
          "name" => @block["name"],
          "w" => @block["w"], "d" => @block["d"],
          "angle" => @angle.round(3),
          "angleOffset" => @angle_offset.round(3),
          "facing" => @facing,
          "flip" => @flip,
          "anchor" => @anchor,
          "anchors" => @anchors,
          "repeat" => @repeat,
          "smartAlign" => @smart_align,
          "aligned" => !@edge_angle.nil?,
          "directionLocked" => @direction_locked
        }
      end

      def apply_preference(key, value)
        case key.to_s
        when "repeat"
          @repeat = CadDrawer.boolean_value(value)
        when "flip"
          @flip = CadDrawer.boolean_value(value)
        when "smartAlign"
          @smart_align = CadDrawer.boolean_value(value)
          # A dialog toggle does not generate a mouse move. Clear a previously
          # detected edge immediately when alignment is disabled, and
          # recalculate it immediately when alignment is enabled while the
          # cursor is already over an edge.
          @facing = nil
          @edge_angle = @smart_align && @pos ? edge_angle_at_input : nil
          @direction_locked = false
          @angle = @edge_angle ? (@edge_angle + @angle_offset) % 360.0 : @angle_offset
        when "anchor"
          @anchor = value.to_s if @anchors.include?(value.to_s)
        when "angle"
          @facing = nil
          @angle_offset = value.to_f % 360.0
          @angle = @edge_angle ? (@edge_angle + @angle_offset) % 360.0 : @angle_offset
        end
        update_status_text
        CadDrawer.push_placement_status(status_payload)
        # Flip / anchor / align changes come from the dialog, where no mouse
        # move follows to trigger the redraw on its own.
        refresh_view
      end

      def perform_action(action, value = nil)
        case action.to_s
        when "cancel", "done"
          model = Sketchup.active_model
          model.select_tool(nil) if model && model.equal?(@drawing_model) && !@deactivated
          CadDrawer.placement_tool_deactivated(self)
        when "repeat"
          apply_preference("repeat", value.nil? ? !@repeat : value)
          CadDrawer.set_preference("repeat", @repeat, false)
        when "flip"
          apply_preference("flip", value.nil? ? !@flip : value)
          CadDrawer.set_preference("flip", @flip, false)
        when "face"
          face(value)
        when "anchor"
          apply_preference("anchor", value)
          CadDrawer.set_preference("anchor", @anchor, false)
        when "smartAlign"
          apply_preference("smartAlign", value.nil? ? !@smart_align : value)
          CadDrawer.set_preference("smartAlign", @smart_align, false)
        when "rotate"
          amount = value.nil? ? 45.0 : CadDrawer.to_num(value)
          @facing = nil
          @angle_offset = (@angle_offset + amount) % 360.0
          @angle = @edge_angle ? (@edge_angle + @angle_offset) % 360.0 : @angle_offset
          CadDrawer.set_preference("angle", @angle_offset, false)
          # Keep every surface in sync with the keyboard path: VCB readout,
          # status bar, dialog placement panel and the viewport ghost.
          Sketchup.vcb_value = @angle.round(1).to_s
          update_status_text
          CadDrawer.push_placement_status(status_payload)
          refresh_view
        end
      end

      private

      # Shared by onMouseMove and the activating first click.
      def pick_at(view, x, y, flags = 0)
        return if x.nil? || y.nil?
        @ip.pick(view, x, y)
        @pos = @ip.position
        @nudge = [0.0, 0.0]
        view.tooltip = @ip.tooltip if view.respond_to?(:tooltip=)
        shift_down = shift_down?(flags)
        @direction_locked = shift_down
        if @facing
          @edge_angle = nil
        elsif !shift_down
          @edge_angle = @wall_angle || (@smart_align ? edge_angle_at_input : nil)
          @angle = @edge_angle ? (@edge_angle + @angle_offset) % 360.0 : @angle_offset
          Sketchup.vcb_value = @angle.round(1).to_s
        end
        @pos
      rescue StandardError => e
        @pos = nil
        CadDrawer.log_error("input pick", e)
        nil
      end

      # Dialog-driven changes must redraw the viewport ghost immediately
      # rather than waiting for the next mouse move.
      def refresh_view
        model = Sketchup.active_model
        view = model && model.respond_to?(:active_view) ? model.active_view : nil
        view.invalidate if view
        view
      rescue StandardError => e
        CadDrawer.log_error("view refresh", e)
        nil
      end

      def update_status_text
        mode = @repeat ? "repeat" : "one shot"
        aligned = @wall_angle ? ", wall alignment locked" : (@edge_angle ? ", edge aligned" : "")
        offset = if @nudge[0] == 0.0 && @nudge[1] == 0.0
                   ""
                 else
                   label, mm_per, dp = CadDrawer.unit_info
                   x = (@nudge[0] / mm_per).round(dp)
                   y = (@nudge[1] / mm_per).round(dp)
                   ", nudged #{x >= 0 ? '+' : ''}#{x}/#{y >= 0 ? '+' : ''}#{y} #{label}"
                 end
        Sketchup.status_text = "Click to place #{@block['name']} (#{mode}, #{@anchor} anchor#{aligned}#{offset}). " \
                               "Tab cycles anchors, A locks/unlocks wall alignment, arrows nudge, " \
                               "Shift+arrows set the facing, F flips, R repeats."
      end

      def cycle_anchor
        index = @anchors.index(@anchor) || 0
        @anchor = @anchors[(index + 1) % @anchors.length]
      end

      def edge_angle_at_input
        return nil unless @ip.respond_to?(:edge)
        edge = @ip.edge
        return nil unless edge && edge.respond_to?(:start) && edge.respond_to?(:end)
        from = edge.start.position
        to = edge.end.position
        model = Sketchup.active_model
        path_transformation = nil
        if @ip.respond_to?(:instance_path)
          path = @ip.instance_path
          if path && path.respond_to?(:transformation)
            path_transformation = path.transformation
          end
        end
        if path_transformation
          from = from.transform(path_transformation)
          to = to.transform(path_transformation)
        elsif model && model.respond_to?(:edit_transform) && model.edit_transform
          from = from.transform(model.edit_transform)
          to = to.transform(model.edit_transform)
        end
        dx = to.x - from.x
        dy = to.y - from.y
        return nil if dx.abs < 1.0e-9 && dy.abs < 1.0e-9
        Math.atan2(dy, dx) * 180.0 / Math::PI
      rescue StandardError => e
        CadDrawer.log_error("edge alignment", e)
        nil
      end

      # Symbols are drawn with their back (headboard, cistern, wall side) at
      # y = d, so "back" and the back-left "corner" sit on that edge. The
      # door hinge stays at the swing origin.
      def anchor_shift
        insertion = CadDrawer.insertion_point_for(@block)
        target = case @anchor
                 when "back" then [@block["w"].to_f / 2.0, @block["d"].to_f]
                 when "front" then [@block["w"].to_f / 2.0, 0.0]
                 when "left" then [0.0,@block["d"].to_f/2]
                 when "right" then [@block["w"].to_f,@block["d"].to_f/2]
                 when "corner" then [0.0, @block["d"].to_f]
                 when "hinge" then (@block["prims"].find { |p| p[0] == "a" } || [nil, 0.0, 0.0])[1, 2]
                 when "insertion" then insertion
                 else [@block["w"].to_f / 2.0, @block["d"].to_f / 2.0]
                 end
        [insertion[0] - target[0], insertion[1] - target[1]]
      end

      def transformation
        rot = Geom::Transformation.rotation(ORIGIN, Z_AXIS, @angle.degrees)
        origin = Geom::Point3d.new(@pos.x + @nudge[0] * MM, @pos.y + @nudge[1] * MM, @pos.z)
        tr = Geom::Transformation.new(origin) * rot
        tr *= Geom::Transformation.scaling(ORIGIN, -1, 1, 1) if @flip
        shift = anchor_shift
        unless shift[0] == 0.0 && shift[1] == 0.0
          tr *= Geom::Transformation.new(CadDrawer.pt(shift[0], shift[1]))
        end
        tr
      end

      def placement_transformation(model)
        edit_transform = model.respond_to?(:edit_transform) ? model.edit_transform : nil
        edit_transform ? edit_transform.inverse * transformation : transformation
      end
    end

    # ------------------------------------------------------------------
    # Draw a block along a line clicked in the model
    # ------------------------------------------------------------------

    # Size cards folded into one card each. They stay in the catalog, so
    # placed components, favourites, recents and packs still resolve, but
    # the library lists only the card they fold into.
    VARIANT_CARDS = {}.tap do |map|
      [600, 700, 800, 900, 1000].each { |w| map["door_#{w}"] = "custom_door" }
      [1200, 1500, 1800].each { |w| map["door_double_#{w}"] = "custom_door_double" }
      [600, 900, 1200, 1500, 1800].each { |w| map["window_#{w}"] = "custom_window" }
      %w[bed_single bed_twin_us bed_single_eu bed_king bed_double bed_cal_king bed_twin_xl].each { |id| map[id] = "bed_queen" }
    end.freeze

    # Openings that can be sized by clicking the two jambs of a gap in a
    # wall, and the custom generator each one is rebuilt with.
    DRAWN_OPENING_BASES = {
      "door" => "door", "door_double" => "door_double", "window" => "window", "sliding" => "sliding_door"
    }.freeze
    # Width-only cards drawn along a wall with their back on the line.
    DRAWN_RUN_BASES = %w[wardrobe closet_run bookcase pantry base_cabinet].freeze
    # Other blocks laid along a wall with their back on the line.
    DRAWN_RUNS = %w[shoe_rack console_table tv_unit lockers bar_counter_4 radiator hedge garden_bed_linear].freeze
    # Blocks laid with their front face (y = 0) on the line like a wall:
    # windows and openings whose frame is that face, and the scale bar.
    # Casement windows, pivot and French doors are left out: their swings
    # would turn elliptical when stretched to a drawn width.
    DRAWN_FACES = %w[window_fixed window_double_hung window_awning window_slider window_bay opening_cased
                     door_bifold door_barn scale_bar].freeze

    def self.drawable_opening?(block)
      return false unless block
      kind = opening_kind(block)
      return false unless kind && DRAWN_OPENING_BASES.key?(kind)
      kind != "sliding" || block["id"].to_s.include?("sliding_door")
    end

    # How a block is drawn from clicks: "opening" fills a gap between
    # jambs, "run" (closets, casework, linear kitchens) lays its back along
    # a wall, "face" lays its front face along the line, and "wall" is drawn
    # corner by corner as one mitred run. Every other block is "scaled": the
    # line sets its width, the whole symbol is scaled evenly to it (so
    # circles, arcs and swings stay true) and its back runs along the line.
    # nil only when there is no block.
    def self.draw_kind(block)
      return nil unless block
      return "opening" if drawable_opening?(block)
      family = smart_family(block)
      id = block["id"].to_s
      return "wall" if family == "wall"
      return "face" if DRAWN_FACES.include?(id)
      return "run" if DRAWN_RUNS.include?(id)
      if block["custom"]
        # A width-generated card (the pocket door) is rebuilt at the drawn
        # width rather than scaled: a wall's thickness does not scale with it.
        return DRAWN_RUN_BASES.include?(block["id"].to_s.sub(/\Acustom_/, "")) ? "run" : "face"
      end
      return "run" if family == "casework" || block["id"].to_s.start_with?("kitchen_linear")
      "scaled"
    end

    # Match the drawn envelope while keeping the sheet's proportions.
    # Regenerated families retain the physical sizes of their fittings.
    def self.scaled_drawn_block(source, length, configuration = nil)
      width = source["w"].to_f
      raise ArgumentError, "#{source['name']} has no width to draw." unless width > 0
      allowed = configuration_for(source).keys
      options = configuration.is_a?(Hash) ? configuration.select { |key, _| allowed.include?(key) } : {}
      base = edit_dimensions(source)
      factor = length / width
      if base.key?("bed_width") && !user_block?(source)
        bed = resized_block(source, {}, options)
        stands = bed["nightstand_count"] * (base["nightstand_width"] + base["gap"])
        return resized_block(source, { "bed_width"=>length - stands,
                                       "bed_length"=>length * base["bed_length"] / bed["w"].to_f }, options)
      end
      if %w[table desks].include?(smart_family(source))
        return drawn_furniture_set(source, length, options)
      end
      block = nil
      24.times do
        values = {}
        base.each { |key, value| values[key] = value.to_f * factor }
        block = resized_block(source, values, options)
        drawn = block["w"].to_f
        break if drawn <= 0 || (drawn - length).abs < 0.5
        factor *= length / drawn
      end
      block
    end

    # Resize the work surfaces to the target envelope. Chairs, peripherals
    # and the gaps set in Adjust have physical sizes of their own.
    def self.drawn_furniture_set(source, length, options)
      block = resized_block(source, {}, options)
      target_depth = block["d"] * length / block["w"].to_f
      columns = block["configuration"].fetch("columns", 1)
      rows = block["configuration"].fetch("rows", 1)
      # Angled chairs can change a round table's measured overhang as its
      # size changes. Re-measure that margin using the generated geometry.
      8.times do
        dw = length - block["w"]
        dd = target_depth - block["d"]
        return block if dw.abs < 0.01 && dd.abs < 0.01
        surface = { "width"=>block["layout_width"] + dw / columns,
                    "depth"=>block["layout_depth"] + dd / rows }
        block = resized_block(source, surface, options)
      end
      raise ArgumentError, "This size cannot fit the chosen seating layout."
    end

    # A width-generated card whose overall width is more than its typed width
    # (a pocket door's leaf slides into the wall beside the opening): the
    # opening width is solved so the whole symbol is `length` long.
    def self.fitted_custom_block(base, length, name)
      spec = CUSTOM_BASES[base]
      low = spec["min"].to_f
      high = spec["max"].to_f
      narrow = custom_block(base, low)["w"].to_f
      wide = custom_block(base, high)["w"].to_f
      if length < narrow - 0.5 || length > wide + 0.5
        raise ArgumentError, "#{name} drawn along a line must be #{narrow.round}–#{wide.round} mm long, not #{length.round} mm."
      end
      slope = (wide - narrow) / (high - low)
      opening = low + (length - narrow) / slope
      2.times do
        opening = [[opening + (length - custom_block(base, opening)["w"].to_f) / slope, low].max, high].min
      end
      custom_block(base, opening)
    end

    # True-scale resizing: a scaled block (no regenerated parts) typed with
    # one dimension takes the other from the symbol's own proportions.
    def self.proportional_resize?(block)
      return false if smart_family(block) || opening_kind(block)
      dimensions = edit_dimensions(block)
      dimensions.key?("width") && dimensions.key?("depth")
    end

    def self.proportional_dimensions(block, parsed, driver)
      original = edit_dimensions(block)
      key = %w[width depth].include?(driver) && parsed.key?(driver) ? driver : nil
      return parsed unless key
      factor = parsed[key] / original[key].to_f
      { "width" => original["width"].to_f * factor, "depth" => original["depth"].to_f * factor }
    end

    # The opening `source` rebuilt `width` mm wide with its options. A single
    # door wider than one leaf allows becomes a double door, and a double
    # door narrower than two leaves allow becomes a single one. A wall
    # thickness read from the jambs becomes the frame depth.
    def self.drawn_opening_block(source, width, configuration = nil, frame_depth = nil)
      base = DRAWN_OPENING_BASES[opening_kind(source)]
      raise ArgumentError, "#{source['name']} cannot be drawn from an opening." unless base
      base = "door_double" if base == "door" && width > CUSTOM_BASES["door"]["max"]
      base = "door" if base == "door_double" && width < CUSTOM_BASES["door_double"]["min"]
      spec = CUSTOM_BASES[base]
      if width < spec["min"] || width > spec["max"]
        raise ArgumentError, "A #{width.round} mm gap is outside the #{spec['label'].downcase} range of #{spec['min']}–#{spec['max']} mm."
      end
      options = configuration_for(source)
      options = options.merge(configuration) if configuration.is_a?(Hash)
      if frame_depth && frame_depth >= OPENING_FRAME_DEPTH_RANGE[0] && frame_depth <= OPENING_FRAME_DEPTH_RANGE[1]
        options["frame_depth"] = frame_depth.to_f
      end
      block = custom_block(base, width, options["frame"], options["frame_depth"])
      allowed = configuration_for(block).keys
      block = resized_block(block, {}, options.select { |key, _| allowed.include?(key) })
      block["drawn_base"] = base
      block
    end

    # The block `source` drawn `width` mm long for its draw kind; `depth`
    # carries a depth edited in the Adjust sheet.
    def self.drawn_block(source, width, configuration = nil, frame_depth = nil, depth = nil)
      kind = draw_kind(source)
      if kind == "opening"
        frame_depth ||= depth if %w[window sliding].include?(opening_kind(source))
        return drawn_opening_block(source, width, configuration, frame_depth)
      end
      raise ArgumentError, "#{source['name']} cannot be drawn along a line." unless kind
      return scaled_drawn_block(source, width, configuration) if kind == "scaled"
      options = configuration.is_a?(Hash) ? configuration : {}
      depth_change = depth && edit_dimensions(source).key?("depth") ? { "depth" => depth } : {}
      if opening_kind(source) == "pocket_door"
        frame = opening_frame(options["frame"] || source["frame"])
        clear = (width - 2 * frame) / 2.0
        spec = CUSTOM_BASES["pocket_door"]
        raise ArgumentError, "Pocket door overall width must be #{(2*spec["min"]+2*frame).round} to #{(2*spec["max"]+2*frame).round} mm." unless clear.between?(spec["min"],spec["max"])
        pocket = pocket_door_block(clear,frame,options["frame_depth"] || depth || source["frame_depth"])
        return resized_block(pocket,{},options)
      end
      if source["custom"] && kind == "face"
        return fitted_custom_block(source["id"].to_s.sub(/\Acustom_/, ""), width, source["name"])
      end
      if source["custom"]
        base = source["id"].to_s.sub(/\Acustom_/, "")
        spec = CUSTOM_BASES[base]
        if width < spec["min"] || width > spec["max"]
          raise ArgumentError, "A #{width.round} mm run is outside the #{spec['label'].downcase} range of #{spec['min']}–#{spec['max']} mm."
        end
        block = custom_block(base, width)
        allowed = configuration_for(block).keys
        block = resized_block(block, depth_change, options.select { |key, _| allowed.include?(key) })
        block["drawn_base"] = base
        return block
      end
      allowed = configuration_for(source).keys
      resized_block(source, { "width" => width }.merge(depth_change), options.select { |key, _| allowed.include?(key) })
    end

    # The separate straight walls of a run drawn corner by corner.
    def self.drawn_wall_segments(source, points, side, configuration = nil, closed = false, depth = nil)
      options = configuration_for(source)
      options = options.merge(configuration.select { |key, _| options.key?(key) }) if configuration.is_a?(Hash)
      wall_segment_blocks(source, points, side, options, closed, (depth || source["d"]).to_f)
    end

    # A wall drawn corner by corner as one outline, for the preview:
    # `points` are [x, y] mm offsets from the first click. Returns the block
    # and the offset of its corner.
    def self.drawn_wall_run(source, points, side, configuration = nil, closed = false, depth = nil)
      options = configuration_for(source)
      options = options.merge(configuration.select { |key, _| options.key?(key) }) if configuration.is_a?(Hash)
      wall_run_block(source, points, side, options, closed, (depth || source["d"]).to_f)
    end

    def self.draw_request(value)
      request = value.is_a?(Hash) ? value : callback_data(value)
      model = Sketchup.active_model
      unless model
        UI.messagebox("Open a model first.")
        return nil
      end
      block = request["personal"] ? @preset_block : catalog_block_by_id(request["id"].to_s)
      raise ArgumentError, "#{block ? block['name'] : 'This block'} cannot be drawn along a line." unless draw_kind(block)
      configuration = request["configuration"].is_a?(Hash) ? request["configuration"].dup : nil
      if configuration
        LENGTH_OPTION_KEYS.each do |length_key|
          configuration[length_key] = parse_display_length(configuration[length_key]) if configuration.key?(length_key)
        end
      end
      depth = nil
      dims = request["dimensions"]
      if draw_kind(block) == "scaled" && dims.is_a?(Hash) && !dims.empty?
        # The sheet's sizes set the symbol's proportions; the line sets its width.
        parsed = {}
        dims.each do |key, value|
          text = value.to_s.strip
          raise ArgumentError, "Enter a #{key.tr('_', ' ')}." if text.empty?
          parsed[key] = parse_display_length(text)
        end
        block = resized_block(block, parsed, configuration || {})
        dims = nil
      end
      if dims.is_a?(Hash) && dims.key?("depth") && !dims["depth"].to_s.strip.empty?
        depth = parse_display_length(dims["depth"].to_s)
        raise ArgumentError, "Enter a valid depth." unless depth.finite? && depth > 0
      end
      tool = DrawOpeningTool.new(block, configuration, depth)
      model.select_tool(tool)
      focus_model_window
      tool
    rescue StandardError => e
      log_error("draw callback", e)
      UI.messagebox("#{PRODUCT_NAME} error: #{e.message}")
      nil
    end

    class << self
      alias_method :draw_opening_request, :draw_request
    end

    # Click a start and an end: the line sizes the block, previewed on it.
    # Openings take the gap between two jambs (a jamb line across the wall
    # sets the frame depth and the wall side); runs lay their back along
    # the line; walls lay one face along it. Left/Right mirror (swap a
    # door's hinge), Up/Down swap a door's swing or move a run or wall to
    # the other side, Shift+Up/Down move a door's frame across the line. A
    # click or Enter places it; Esc steps back one click.
    class DrawOpeningTool
      attr_reader :stage, :hinge_right, :swing_near, :band_flipped, :width_mm, :error, :block, :frame_depth, :kind

      MIN_GAP_MM = 50.0
      DIRECTION_EPSILON = 1.0e-9
      DOUBLE_CLICK_TOLERANCE_PX = 4

      def initialize(source, configuration = nil, depth = nil)
        @drawing_model = Sketchup.active_model
        @source = source
        @depth = depth
        @points = []
        @closed = false
        @origin = nil
        @kind = CadDrawer.draw_kind(source) || "opening"
        @catalog_id = source["catalog_id"] || source["id"]
        @configuration = configuration.is_a?(Hash) ? configuration : nil
        @ip = Sketchup::InputPoint.new
        @first_ip = nil
        @first = nil
        @second = nil
        @cursor = nil
        @stage = :first
        @hinge_right = false
        @swing_near = false
        @band_flipped = false
        @detected_side = nil
        @frame_depth = nil
        @block = nil
        @built_key = nil
        @width_mm = nil
        @error = nil
        @segs = []
        @styles = []
        @repeat = CadDrawer.boolean_value(CadDrawer.preferences["repeat"])
      end

      def activate
        @deactivated = false
        CadDrawer.placement_tool_activated(self)
        Sketchup.vcb_label = @kind == "opening" ? "Width" : "Length"
        update_status_text
        CadDrawer.push_placement_status(status_payload)
      end

      def deactivate(view)
        @deactivated = true
        CadDrawer.placement_tool_deactivated(self) unless CadDrawer.placement_overlay_active?
        view.invalidate
      end

      def onCancel(_reason, view)
        # Esc steps back one click before it ends the tool.
        if @stage == :first
          finish
        elsif @kind == "wall" && @points.length > 1
          undo_corner
          CadDrawer.push_placement_status(status_payload)
          update_status_text
        else
          reset
          CadDrawer.push_placement_status(status_payload)
          update_status_text
        end
        view.invalidate
      end

      def enableVCB?
        true
      end

      # The pen marks every drawn line, doors and walls included.
      def onSetCursor
        id = CadDrawer.pen_cursor
        id ? UI.set_cursor(id) : false
      end

      def onMouseMove(flags, x, y, view)
        pick(view, x, y, flags)
        refresh_drawing_preview(view)
      end

      def onLButtonDown(flags, x, y, view)
        return if @finished
        pick(view, x, y, flags) unless @stage == :adjust
        if @kind == "wall"
          wall_click(view)
          @wall_click_screen = [x, y] if @cursor && @stage == :second
          return
        end
        case @stage
        when :first
          return unless @cursor
          @first = @cursor
          @first_ip = Sketchup::InputPoint.new
          @first_ip.copy!(@ip) if @first_ip.respond_to?(:copy!)
          @stage = :second
        when :second
          return unless @cursor
          set_second(@cursor)
        else
          place
          view.invalidate
          return
        end
        CadDrawer.push_placement_status(status_payload)
        update_status_text
        view.invalidate
      end

      def onLButtonDoubleClick(flags, x, y, view)
        return if @finished || @stage == :first
        if @kind == "wall"
          # The final mouse-down may have already added the corner. Comparing
          # screen positions also covers a corner projected away from the pick.
          last_x, last_y = @wall_click_screen
          already_clicked = last_x && (x - last_x).abs <= DOUBLE_CLICK_TOLERANCE_PX &&
                            (y - last_y).abs <= DOUBLE_CLICK_TOLERANCE_PX
          onLButtonDown(flags, x, y, view) unless already_clicked
          finish_wall
        else
          onLButtonDown(flags, x, y, view) if @stage == :second
          place if @stage == :adjust
        end
        view.invalidate
      end

      def onKeyDown(key, _repeat, flags, view)
        if key == CONSTRAIN_MODIFIER_KEY && @stage == :second
          @draw_direction ||= line_direction(segment_start, @cursor) if @cursor
          refresh_drawing_preview(view)
          return true
        end
        if @kind == "wall"
          action = case key
                   when 13, 3 then "finish"
                   when 8 then "undo"
                   when 84, 116 then "cycle_thickness"
                   when VK_UP, VK_DOWN then "side"
                   end
          return false unless action
          perform_action(action)
          view.invalidate
          return true
        end
        if key == 13 || key == 3 # Enter / keypad Enter places a finished preview.
          return false unless @stage == :adjust
          place
          view.invalidate
          return true
        end
        action = case key
                 when VK_LEFT, VK_RIGHT then "hinge"
                 when VK_UP, VK_DOWN then @kind == "opening" && !shift_down?(flags) ? "swing" : "side"
                 end
        return false unless action
        perform_action(action)
        view.invalidate
        true
      end

      def onKeyUp(key, _repeat, _flags, view)
        return false unless key == CONSTRAIN_MODIFIER_KEY && @draw_direction
        @draw_direction = nil
        @cursor = @ip.position if @ip.valid?
        refresh_drawing_preview(view)
        true
      end

      # SketchUp's own Enter hook; onKeyDown does not see Enter on every host.
      def onReturn(view)
        if @kind == "wall"
          finish_wall
          view.invalidate
          return
        end
        return unless @stage == :adjust
        place
        view.invalidate
      end

      # Typing a length fixes the end point along the current direction.
      def onUserText(text, view)
        mm = CadDrawer.parse_display_length(text)
        raise ArgumentError, "Enter a length." unless mm.finite? && mm > 0
        return unless @first && (@second || @cursor)
        start = segment_start
        along = line_direction(start, @second || @cursor) || @draw_direction
        return unless along
        stop = Geom::Point3d.new(start.x + along[0] * mm * MM, start.y + along[1] * mm * MM, @first.z)
        if @kind == "wall" && @points.length >= 3 && stop.distance(@points.first) <= CLOSE_TOLERANCE_MM * MM
          @closed = true
          finish_wall
          @closed = false if @error
        elsif @kind == "wall"
          add_corner(stop)
        else
          set_second(stop)
        end
        CadDrawer.push_placement_status(status_payload)
        update_status_text
        view.invalidate
      rescue StandardError => e
        CadDrawer.log_error("draw length", e)
        UI.beep if defined?(UI) && UI.respond_to?(:beep)
      end

      def draw(view)
        @ip.draw(view) if @ip.display? && (!@draw_direction || input_matches?(@cursor))
        draw_ghost(view) unless CadDrawer.placement_overlay_active?
      end

      # The drawn line and the block previewed on it. Each part is guarded,
      # so a failure in one never hides the others.
      def draw_ghost(view)
        return unless @first
        return draw_wall_ghost(view) if @kind == "wall"
        stop = @second || projected(@cursor)
        return unless stop
        color = @error ? Sketchup::Color.new(200, 50, 40) : Sketchup::Color.new(40, 110, 220)
        begin
          draw_block(view) if @block && !@error && far_enough?(stop)
        rescue StandardError => e
          CadDrawer.log_error("draw preview", e)
        end
        begin
          view.line_stipple = "" if view.respond_to?(:line_stipple=)
          view.line_width = 2
          view.drawing_color = color
          draw_on_screen(view, GL_LINES, [@first, stop])
          view.draw_points([@first, stop], 8, 2, color) if view.respond_to?(:draw_points)
          if @width_mm && view.respond_to?(:draw_text) && view.respond_to?(:screen_coords)
            mid = Geom::Point3d.new((@first.x + stop.x) / 2.0, (@first.y + stop.y) / 2.0, @first.z)
            view.draw_text(view.screen_coords(mid), @error ? @error : width_label)
          end
        rescue StandardError => e
          CadDrawer.log_error("draw line", e)
        end
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [@first, @second, projected(@cursor)].compact.each { |p| bb.add(p) }
        @points.each { |p| bb.add(p) }
        stop = @second || projected(@cursor)
        if @block && !@error && @first && stop && far_enough?(stop)
          tr = transformation
          @segs.each { |p| bb.add(p.transform(tr)) }
          clearance_points(tr).each { |point| bb.add(point) }
        end
        model = Sketchup.active_model
        bb.add(model.bounds) if bb.empty? && model
        bb
      end

      def status_payload
        name = @block ? @block["name"] : @source["name"]
        {
          "active" => true, "mode" => "draw", "drawKind" => @kind, "id" => @catalog_id, "name" => name,
          "stage" => @stage.to_s, "width" => @width_mm ? @width_mm.round : nil, "error" => @error,
          "hingeRight" => @hinge_right, "swingNear" => @swing_near, "bandFlipped" => @band_flipped,
          "frameDepth" => @frame_depth ? @frame_depth.round : nil, "corners" => @points.length,
          "thickness" => @kind == "wall" ? wall_thickness.round : nil,
          "thicknessChoices" => @kind == "wall" ? thickness_choices : nil,
          "repeat" => @repeat, "angle" => 0, "flip" => false, "anchors" => []
        }
      end

      def apply_preference(key, value)
        @repeat = CadDrawer.boolean_value(value) if key.to_s == "repeat"
        CadDrawer.push_placement_status(status_payload)
      end

      def perform_action(action, value = nil)
        case action.to_s
        when "escape" then onCancel(0, Sketchup.active_model.active_view)
        when "cancel", "done" then finish
        when "hinge" then @hinge_right = !@hinge_right
        when "swing" then @swing_near = !@swing_near
        when "side"
          @band_flipped = !@band_flipped
          measure_run(true) if @kind == "wall" && @points.any?
        when "undo" then undo_corner
        when "finish" then finish_wall
        when "cycle_thickness" then cycle_thickness
        when "thickness"
          @depth = CadDrawer.to_num(value) if value
          measure_run(true) if @points.any?
        when "repeat"
          @repeat = value.nil? ? !@repeat : CadDrawer.boolean_value(value)
          CadDrawer.set_preference("repeat", @repeat, false)
        end
        return if @finished
        update_status_text
        CadDrawer.push_placement_status(status_payload)
        refresh_view
      end

      # Block coordinates to the model along the drawn line: x runs from the
      # first click, +y is to the left of the line. An opening or wall keeps
      # its y = 0 face on the line with its depth on band_side; a run keeps
      # its back (y = d) on the line with its body on band_side. Mirrors
      # (hinge, swing) apply in block coordinates first.
      def transformation
        return Geom::Transformation.new(@origin) if @kind == "wall"
        stop = @second || projected(@cursor)
        angle = Math.atan2(stop.y - @first.y, stop.x - @first.x)
        tr = Geom::Transformation.new(@first) * Geom::Transformation.rotation(ORIGIN, Z_AXIS, angle)
        w = @block["w"].to_f * MM
        d = @block["d"].to_f * MM
        flip_y = Geom::Transformation.scaling(ORIGIN, 1, -1, 1)
        if @kind == "run" || @kind == "scaled"
          tr *= band_side > 0 ? Geom::Transformation.new(Geom::Point3d.new(0, d, 0)) * flip_y : Geom::Transformation.new(Geom::Point3d.new(0, -d, 0))
        else
          tr *= flip_y if band_side < 0
        end
        if @kind == "opening" && @swing_near
          j = @block["frame_depth"].to_f * MM
          tr *= Geom::Transformation.new(Geom::Point3d.new(0, j, 0)) * flip_y
        end
        tr *= Geom::Transformation.new(Geom::Point3d.new(w, 0, 0)) * Geom::Transformation.scaling(ORIGIN, -1, 1, 1) if @hinge_right
        tr
      end

      # Component definitions keep their origin at the block's insertion
      # point, so the instance is shifted back onto the block's own corner.
      def placement_transformation(model)
        insertion = CadDrawer.insertion_point_for(@block)
        tr = transformation * Geom::Transformation.new(CadDrawer.pt(insertion[0], insertion[1]))
        edit = model.respond_to?(:edit_transform) ? model.edit_transform : nil
        edit ? edit.inverse * tr : tr
      end

      def band_side
        side = @detected_side || 1
        @band_flipped ? -side : side
      end

      private

      def shift_down?(flags)
        mask = defined?(CONSTRAIN_MODIFIER_MASK) ? CONSTRAIN_MODIFIER_MASK : 4
        (flags.to_i & mask) != 0
      end

      def far_enough?(stop)
        Math.sqrt((stop.x - @first.x)**2 + (stop.y - @first.y)**2) / MM >= MIN_GAP_MM
      end

      def pick(view, x, y, flags)
        previous = @cursor
        if @first_ip && @stage == :second
          @ip.pick(view, x, y, @first_ip)
        else
          @ip.pick(view, x, y)
        end
        @cursor = @ip.valid? ? @ip.position : nil
        if @stage == :second && shift_down?(flags)
          start = segment_start
          @draw_direction ||= line_direction(start, previous) || line_direction(start, @cursor)
          if @draw_direction && @cursor
            dx, dy = @draw_direction
            distance = (@cursor.x - start.x) * dx + (@cursor.y - start.y) * dy
            @cursor = Geom::Point3d.new(start.x + dx * distance, start.y + dy * distance, start.z)
          end
        else
          @draw_direction = nil
        end
      rescue StandardError => e
        CadDrawer.log_error("draw pick", e)
        @cursor = nil
      end

      def refresh_drawing_preview(view)
        if @stage == :second && @cursor
          @kind == "wall" ? measure_run(true) : measure(@cursor)
          CadDrawer.push_placement_status(status_payload)
        end
        view.tooltip = @draw_direction ? "Direction locked" : (@cursor ? @ip.tooltip : "")
        update_status_text
        view.invalidate
      end

      def segment_start
        @kind == "wall" ? @points.last : @first
      end

      def input_matches?(point)
        point && @ip.valid? && @ip.position.distance(point) <= DIRECTION_EPSILON
      end

      # Plans are drawn flat: the end point is taken at the start's height.
      def projected(point)
        return nil unless point && @first
        Geom::Point3d.new(point.x, point.y, @first.z)
      end

      def set_second(point)
        stop = projected(point)
        return unless stop
        if @kind == "opening"
          along = line_direction(@first, stop)
          return unless along
          found = jamb_across(@first_ip, @first, along)
          found ||= jamb_across(@ip, stop, along) if input_matches?(stop)
          @frame_depth, @detected_side = found
        end
        return unless measure(stop)
        @second = stop
        @stage = :adjust
        @draw_direction = nil
      end

      def line_direction(start, stop)
        return nil unless stop
        dx = stop.x - start.x
        dy = stop.y - start.y
        len = Math.sqrt(dx * dx + dy * dy)
        len < DIRECTION_EPSILON ? nil : [dx / len, dy / len]
      end

      # Builds the block for the line from the first click to `point`.
      def measure(point)
        stop = projected(point)
        return false unless stop
        mm = Math.sqrt((stop.x - @first.x)**2 + (stop.y - @first.y)**2) / MM
        if mm < MIN_GAP_MM
          @built_key = nil
          @error = nil
          return false
        end
        @width_mm = mm
        key = [mm, @frame_depth]
        return @error.nil? if key == @built_key
        @built_key = key
        begin
          block = CadDrawer.drawn_block(@source, mm, @configuration, @frame_depth, @depth)
          coords, styles = CadDrawer.expanded_coords_and_styles(block)
          @segs = coords.each_with_object([]) { |c, pts| pts << CadDrawer.pt(c[0], c[1]) << CadDrawer.pt(c[2], c[3]) }
          @styles = styles
          @block = block
          @error = nil
        rescue ArgumentError => e
          @error = e.message
        rescue StandardError => e
          CadDrawer.log_error("draw build", e)
          @error = "#{@source['name']} could not be built at #{mm.round} mm."
        end
        @error.nil?
      end

      # The edge at a clicked jamb corner that runs across the wall (within
      # about 11° of square to the opening): its length and which side of
      # the line it lies on. Only a corner vertex is considered.
      def jamb_across(input, at, along)
        return nil unless input && input.respond_to?(:vertex)
        vertex = input.vertex
        return nil unless vertex && vertex.respond_to?(:edges)
        tr = input.respond_to?(:transformation) ? input.transformation : nil
        best = nil
        vertex.edges.each do |edge|
          a = edge.start.position
          b = edge.end.position
          a = a.transform(tr) if tr
          b = b.transform(tr) if tr
          next if [at.distance(a), at.distance(b)].min > DIRECTION_EPSILON
          next if (a.z - b.z).abs > DIRECTION_EPSILON
          far = at.distance(a) > at.distance(b) ? a : b
          vx = far.x - at.x
          vy = far.y - at.y
          len = Math.sqrt(vx * vx + vy * vy)
          next if len < 1.0e-9
          next if ((vx * along[0] + vy * along[1]) / len).abs > 0.2
          mm = (len / MM).round(6)
          next if mm < OPENING_FRAME_DEPTH_RANGE[0] || mm > OPENING_FRAME_DEPTH_RANGE[1]
          side = along[0] * vy - along[1] * vx > 0 ? 1 : -1
          best = [mm, side] if best.nil? || mm < best[0]
        end
        best
      rescue StandardError => e
        CadDrawer.log_error("jamb detection", e)
        nil
      end

      # ----- Walls drawn corner by corner --------------------------------

      def wall_click(view)
        return unless @cursor
        point = @stage == :first ? @cursor : projected(@cursor)
        if @stage == :first
          @first = point
          @stage = :second
          add_corner(point)
        elsif @points.length >= 3 && point.distance(@points.first) <= CLOSE_TOLERANCE_MM * MM
          @closed = true
          finish_wall
          @closed = false if @error
          return if @finished
        else
          add_corner(point)
        end
        CadDrawer.push_placement_status(status_payload)
        update_status_text
        view.invalidate
      end

      CLOSE_TOLERANCE_MM = 20.0

      def add_corner(point)
        return if @points.any? && point.distance(@points.last) / MM < CadDrawer::WALL_RUN_MIN
        @points << point
        @cursor = point
        update_wall_reference
        measure_run(true)
      end

      def update_wall_reference
        @first_ip = Sketchup::InputPoint.new(@points.last)
        @draw_direction = nil
        @wall_click_screen = nil
      end

      def undo_corner
        if @points.length > 1
          @points.pop
          update_wall_reference
          measure_run(true)
        else
          reset
        end
      end

      # Places the run drawn so far (from two corners) as one straight wall
      # per segment, in a single undo step; the cursor's pending segment is
      # left out.
      def finish_wall
        return unless Sketchup.active_model.equal?(@drawing_model)
        return if @finished || @points.length < 2
        measure_run(false)
        return if @error || @block.nil?
        model = Sketchup.active_model
        return unless model
        base = @points.first
        mm = @points.map { |q| [(q.x - base.x) / MM, (q.y - base.y) / MM] }
        pieces = CadDrawer.drawn_wall_segments(@source, mm, wall_side, @configuration, @closed, @depth)
        edit = model.respond_to?(:edit_transform) ? model.edit_transform : nil
        operation_open = false
        begin
          model.start_operation("Draw #{@source['name']}", true)
          operation_open = true
          pieces.each do |block, corner, angle, shift|
            defn = CadDrawer.definition_for(block)
            raise "No active model is available." unless defn
            insertion = CadDrawer.insertion_point_for(block)
            tr = Geom::Transformation.new(Geom::Point3d.new(base.x + corner[0] * MM, base.y + corner[1] * MM, base.z)) *
                 Geom::Transformation.rotation(ORIGIN, Z_AXIS, angle.degrees) *
                 Geom::Transformation.new(CadDrawer.pt(shift[0] + insertion[0], shift[1] + insertion[1]))
            inst = model.active_entities.add_instance(defn, edit ? edit.inverse * tr : tr)
            inst.layer = CadDrawer.tag_for(model)
          end
          model.commit_operation
          operation_open = false
        rescue StandardError => e
          if operation_open && model.respond_to?(:abort_operation)
            begin
              model.abort_operation
            rescue StandardError => abort_error
              CadDrawer.log_error("abort wall run", abort_error)
            end
          end
          CadDrawer.log_error("draw wall run", e)
          UI.messagebox("#{PRODUCT_NAME} could not place the walls:\n#{e.message}")
          return
        end
        begin
          CadDrawer.record_recent(@catalog_id)
          CadDrawer.execute_dialog_script("CD.notify(#{CadDrawer.json_for_script("Placed #{pieces.length} wall#{pieces.length == 1 ? '' : 's'}")})")
        rescue StandardError => e
          CadDrawer.log_error("wall follow-up", e)
        end
        if @repeat
          reset
          update_status_text
          CadDrawer.push_placement_status(status_payload)
        else
          finish
        end
      end

      # Thickness while drawing: the sheet's value, or 100 / 150 / 200 mm
      # from the chips or the T key.
      def wall_thickness
        (@depth || @source["d"]).to_f
      end

      def thickness_choices
        (@configuration || {})["construction"] == "cavity" ? [250, 300, 400] : CadDrawer::WALL_THICKNESSES
      end

      def cycle_thickness
        list = thickness_choices
        index = list.index { |t| (t - wall_thickness).abs < 0.5 }
        @depth = list[index ? (index + 1) % list.length : 0]
        measure_run(true) if @points.any?
      end

      def wall_side
        @band_flipped ? -1 : 1
      end

      # Builds the run through the clicked corners, and the cursor unless
      # `with_cursor` is false.
      def measure_run(with_cursor)
        pts = @points.dup
        cursor = projected(@cursor)
        pts << cursor if with_cursor && cursor && cursor.distance(pts.last) / MM >= CadDrawer::WALL_RUN_MIN
        @width_mm = pts.length >= 2 ? pts[-1].distance(pts[-2]) / MM : nil
        if pts.length < 2
          @block = nil
          return false
        end
        base = pts.first
        mm = pts.map { |q| [(q.x - base.x) / MM, (q.y - base.y) / MM] }
        block, offset = CadDrawer.drawn_wall_run(@source, mm, wall_side, @configuration, @closed && !with_cursor, @depth)
        coords, styles = CadDrawer.expanded_coords_and_styles(block)
        @segs = coords.each_with_object([]) { |c, out| out << CadDrawer.pt(c[0], c[1]) << CadDrawer.pt(c[2], c[3]) }
        @styles = styles
        @block = block
        @origin = Geom::Point3d.new(base.x + offset[0] * MM, base.y + offset[1] * MM, base.z)
        @error = nil
        true
      rescue ArgumentError => e
        @error = e.message
        false
      rescue StandardError => e
        CadDrawer.log_error("wall run", e)
        @error = "The wall could not be built."
        false
      end

      def draw_wall_ghost(view)
        path = @points.dup
        cursor = projected(@cursor)
        path << cursor if cursor && @stage == :second
        begin
          draw_block(view) if @block && !@error && @origin
        rescue StandardError => e
          CadDrawer.log_error("wall preview", e)
        end
        return if path.length < 2
        color = @error ? Sketchup::Color.new(200, 50, 40) : Sketchup::Color.new(40, 110, 220)
        view.line_stipple = "" if view.respond_to?(:line_stipple=)
        view.line_width = 2
        view.drawing_color = color
        draw_on_screen(view, GL_LINE_STRIP, path)
        view.draw_points(@points, 8, 2, color) if view.respond_to?(:draw_points)
        if @width_mm && view.respond_to?(:draw_text) && view.respond_to?(:screen_coords)
          a = path[-2]; b = path[-1]
          mid = Geom::Point3d.new((a.x + b.x) / 2.0, (a.y + b.y) / 2.0, a.z)
          view.draw_text(view.screen_coords(mid), @error ? @error : width_label)
        end
      rescue StandardError => e
        CadDrawer.log_error("wall line", e)
      end

      def clearance_points(transform)
        CadDrawer.clearance_coords(@block).flat_map do |segment|
          segment.each_slice(2).map { |x, y| CadDrawer.pt(x, y).transform(transform) }
        end
      end

      def draw_block(view)
        tr = transformation
        guides = clearance_points(tr)
        unless guides.empty?
          view.drawing_color = Sketchup::Color.new(40, 130, 175)
          view.line_width = 1
          view.line_stipple = "-" if view.respond_to?(:line_stipple=)
          draw_on_screen(view, GL_LINES, guides)
        end
        passes = [["thick", 3, Sketchup::Color.new(10, 10, 10)], ["normal", 1, Sketchup::Color.new(40, 40, 40)],
                  ["thin", 1, Sketchup::Color.new(110, 115, 122)], ["dashed", 1, Sketchup::Color.new(90, 95, 102)]]
        passes.each do |name, width, color|
          pts = []
          @styles.each_with_index { |style, i| pts << @segs[i * 2].transform(tr) << @segs[i * 2 + 1].transform(tr) if style == name }
          next if pts.empty?
          view.line_width = width
          view.drawing_color = color
          view.line_stipple = (name == "dashed" ? "-" : "") if view.respond_to?(:line_stipple=)
          draw_on_screen(view, GL_LINES, pts)
        end
        view.line_stipple = "" if view.respond_to?(:line_stipple=)
      end

      # The preview lies in the plan, often exactly on a floor face, where
      # SketchUp's depth test would hide lines drawn in the model. Drawing
      # them in screen space keeps the line and the block visible over any
      # face; the corner markers and the length label already are.
      def draw_on_screen(view, mode, points)
        if view.respond_to?(:draw2d) && view.respond_to?(:screen_coords)
          view.draw2d(mode, points.map { |p| view.screen_coords(p) })
        else
          view.draw(mode, points)
        end
      end

      def place
        return if @finished || @stage != :adjust || !@block || @error
        model = Sketchup.active_model
        return unless model && model.equal?(@drawing_model) && !@deactivated
        operation_open = false
        begin
          model.start_operation("Draw #{@block['name']}", true)
          operation_open = true
          defn = CadDrawer.definition_for(@block)
          raise "No active model is available." unless defn
          inst = model.active_entities.add_instance(defn, placement_transformation(model))
          inst.layer = CadDrawer.tag_for(model)
          model.commit_operation
          operation_open = false
        rescue StandardError => e
          if operation_open && model.respond_to?(:abort_operation)
            begin
              model.abort_operation
            rescue StandardError => abort_error
              CadDrawer.log_error("abort draw #{@block['id']}", abort_error)
            end
          end
          CadDrawer.log_error("draw #{@block['id']}", e)
          UI.messagebox("#{PRODUCT_NAME} could not place the block:\n#{e.message}")
          return
        end
        # After the commit only the log hears about failures, so a problem
        # here never invites a second, duplicate placement.
        begin
          CadDrawer.record_recent(@catalog_id)
          Sketchup.write_default(PREF_KEY, "custom_#{@block['drawn_base']}", @block["w"]) if @block["drawn_base"]
          CadDrawer.execute_dialog_script("CD.notify(#{CadDrawer.json_for_script('Placed ' + @block['name'] + ' along the drawn line')})")
        rescue StandardError => e
          CadDrawer.log_error("draw follow-up #{@block['id']}", e)
        end
        if @repeat
          reset
          update_status_text
          CadDrawer.push_placement_status(status_payload)
        else
          finish
        end
      end

      def reset
        @points = []
        @closed = false
        @origin = nil
        @first = @second = nil
        @first_ip = nil
        @cursor = @draw_direction = nil
        @wall_click_screen = nil
        @stage = :first
        @block = nil
        @built_key = nil
        @width_mm = nil
        @error = nil
        @frame_depth = nil
        @detected_side = nil
      end

      def finish
        @finished = true
        model = Sketchup.active_model
        model.select_tool(nil) if model && model.equal?(@drawing_model) && !@deactivated
        CadDrawer.placement_tool_deactivated(self)
      end

      def refresh_view
        model = Sketchup.active_model
        view = model && model.respond_to?(:active_view) ? model.active_view : nil
        view.invalidate if view
      rescue StandardError => e
        CadDrawer.log_error("view refresh", e)
      end

      def width_label
        label, mm_per, dp = CadDrawer.unit_info
        "#{(@width_mm / mm_per).round(dp)} #{label}"
      end

      def update_status_text
        name = @block ? @block["name"] : @source["name"]
        Sketchup.vcb_value = width_label if @width_mm
        opening = @kind == "opening"
        if @kind == "wall"
          Sketchup.status_text = if @stage == :first
                                   "Draw #{name} (#{wall_thickness.round} mm): click the first corner. T changes the thickness."
                                 else
                                   "#{@error ? @error + ' ' : ''}Click the next corner or type a length. Hold Shift to lock direction. Enter or double-click finishes, click the start point to close a box, Backspace removes a corner, Up/Down swap the side, T changes the thickness."
                                 end
          return
        end
        Sketchup.status_text = case @stage
                               when :first then opening ? "Draw #{name}: click the first jamb of the opening." : "Draw #{name}: click the start point."
                               when :second
                                 prompt = opening ? "Click the second jamb or type a width." : "Click the end point or type a length."
                                 prompt += " Hold Shift to lock direction. Double-click to place."
                                 @error ? "#{@error} #{prompt}" : prompt
                               else
                                 keys = opening ? "Left/Right swap the hinge, Up/Down swap the swing, Shift+Up/Down move the frame across the line." :
                                                  "Left/Right mirror it, Up/Down move it to the other side of the line."
                                 "#{keys} Click or Enter places; Esc redraws."
                               end
      end
    end

    def self.placement_tool_activated(tool)
      @placement_tool = tool
      attach_placement_overlay(tool)
    end

    def self.placement_tool_deactivated(tool)
      return if @placement_tool && !@placement_tool.equal?(tool)
      detach_placement_overlay
      @placement_tool = nil
      # id, name and anchor are omitted rather than nulled: the dialog only
      # falls back to the stored preferences when a key is absent, so an
      # explicit null would shadow the user's anchor preference for the rest of
      # the session.
      push_placement_status({
        "active" => false,
        "angle" => 0,
        "flip" => false,
        "anchors" => [],
        "repeat" => preferences["repeat"]
      })
    end

    def self.execute_dialog_script(script)
      return false unless @dialog && @dialog.respond_to?(:execute_script)
      @dialog.execute_script(script)
      true
    rescue StandardError => e
      log_error("dialog script", e)
      false
    end

    # JSON is embedded directly in execute_script calls. Chromium 52 treats
    # these two otherwise-valid JSON characters as JavaScript line breaks.
    def self.json_for_script(value)
      JSON.generate(value).gsub("\u2028", "\\u2028").gsub("\u2029", "\\u2029")
    end

    def self.push_placement_status(payload = nil)
      state = payload || if @placement_tool
                           @placement_tool.status_payload
                         else
                           { "active" => false }
                         end
      state = state.merge("preferences" => preferences) unless state["active"]
      serialized = json_for_script(state)
      unless @placement_status_dialog.equal?(@dialog) && @last_placement_status == serialized
        if execute_dialog_script("CD.updatePlacement(#{serialized})")
          @placement_status_dialog = @dialog
          @last_placement_status = serialized
        else
          # Do not mark a failed bridge call as delivered. A transiently
          # unavailable HtmlDialog must get another chance on the next state
          # update (or when a new dialog instance is shown).
          @placement_status_dialog = nil
          @last_placement_status = nil
        end
      end
      state
    end

    def self.library_state
      label, mm_per, dp = unit_info
      {
        "preferences" => preferences,
        "currentModel" => current_model_blocks.map { |b| dialog_block(b) },
        "favorites" => favorites,
        "recents" => recents,
        "sources" => library_sources,
        "activeSource" => active_source,
        "myBlocks" => my_blocks.map { |block| dialog_block(block) },
        # Model units live outside the dialog and used to travel with a full
        # refresh, so they ride along here to stay current.
        "unit" => { "label" => label, "mm_per" => mm_per, "dp" => dp }
      }
    end

    def self.push_library_state
      state = library_state
      return nil unless execute_dialog_script("CD.updateLibrary(#{json_for_script(state)})")
      state
    end

    # The dialog re-syncs when the user comes back to it after placing a
    # block. A full dialog_payload carries every drawing in the library (megabytes
    # of JSON), so the panel froze and the card that had just been clicked was
    # rebuilt mid-gesture and never selected. Only the pieces that can drift
    # while the panel sits idle are pushed again; the catalog itself only
    # changes through actions that already ask for a full refresh.
    def self.sync_dialog_state
      return false unless @dialog
      push_library_state
      push_selection_summary
      push_placement_status
      true
    end

    # All dimension edits use the same edge plan for dialog, ghost and model.
    def self.edit_dimensions(block)
      return {'width'=>block['wall_piece']['length'],'depth'=>block['d']} if block['wall_piece']
      family=smart_family(block)
      if %w[table desks].include?(family) && !block['layout_width']
        return family=='desks' ? {'width'=>1400,'depth'=>700} : {'width'=>[block['id'].include?('round') ? block['w']-800 : block['w'],configuration_for(block)['seats']*250,1200].max,'depth'=>[block['d']-800,800].max}
      end
      # A regenerated bed records bed_x, so it keeps its bed fields even
      # after its nightstands are switched off.
      if block["sleep_w"] && (block["nightstand_count"].to_i == 2 || block.key?("bed_x") || family == "bed")
        { "bed_width" => block["sleep_w"], "bed_length" => block["sleep_d"],
          "nightstand_width" => block["nightstand_width"] || NIGHTSTAND_WIDTH,
          "nightstand_depth" => block["nightstand_depth"] || NIGHTSTAND_DEPTH,
          "gap" => block["nightstand_gap"] || NIGHTSTAND_GAP }
      else
        { "width" => block["layout_width"] || block["w"], "depth" => block["layout_depth"] || block["d"] }
      end
    end

    def self.resized_block(block, dimensions, changes = {})
      raise ArgumentError, "Dimensions must be an object." unless dimensions.is_a?(Hash)
      original = edit_dimensions(block)
      values = original.merge(dimensions)
      raise ArgumentError, "Unknown dimension." unless (values.keys - original.keys).empty?
      values.each do |key, value|
        number = Float(value)
        minimum = key == "gap" ? 0.0 : [original[key].to_f, 1.0].min
        unless number.finite? && number >= minimum && number <= MAX_BLOCK_DIMENSION_MM
          raise ArgumentError, "Enter a valid #{key.tr('_', ' ')}."
        end
        values[key] = number
      end
      options = valid_configuration(block, changes)
      generated = regenerate_block(block, values, options)
      if generated
        generated['configuration'] = options
        generated['name'] = sized_name(generated['name'], original, values) if generated['name'] == block['name']
        generated = apply_drawing_detail(generated, options['detail'])
        validate_block!(generated)
        return generated
      end
      block = block.merge('prims'=>block['detail_primitives']) if block['detail_primitives']
      result = block.dup
      if values.key?("bed_width")
        bw = values["bed_width"]; bd = values["bed_length"]
        nw = values["nightstand_width"]; nd = values["nightstand_depth"]; gap = values["gap"]
        old_nw = original["nightstand_width"]; old_nd = original["nightstand_depth"]
        old_x = old_nw + original["gap"]
        old_right = old_x + original["bed_width"] + original["gap"]
        result["w"] = bw + 2 * (nw + gap)
        result["d"] = [bd, nd].max
        result["sleep_w"] = bw; result["sleep_d"] = bd
        result["nightstand_width"] = nw; result["nightstand_depth"] = nd
        result["nightstand_gap"] = gap
        # Transform whole primitives. A nightstand outline retains its own
        # center even when its inside edge touches the mattress.
        if values != original
          result["prims"] = block["prims"].flat_map do |primitive|
            xs = sample_points([primitive]).map(&:first)
            left, right = xs.minmax
            center = (left + right) / 2.0
            if center < old_x || center > old_x + original["bed_width"]
              right_stand = center > old_x
              ox = right_stand ? old_right : 0.0
              tx = right_stand ? nw + 2 * gap + bw : 0.0
              oy = block["d"] - old_nd
              ty = result["d"] - nd
              sx = nw / old_nw
              sy = nd / old_nd
            else
              ox = old_x
              tx = nw + gap
              oy = block["d"] - original["bed_length"]
              ty = result["d"] - bd
              sx = bw / original["bed_width"]
              sy = bd / original["bed_length"]
            end
            local = translate_primitive(primitive, -ox, -oy)
            scale_primitives([local], sx, sy, block).map { |part| translate_primitive(part, tx, ty) }
          end
        end
      else
        result["w"] = values["width"]; result["d"] = values["depth"]
        sx = result["w"] / block["w"].to_f; sy = result["d"] / block["d"].to_f
        result["insert"] = [block["insert"][0]*sx, block["insert"][1]*sy] if block["insert"].is_a?(Array)
        result["prims"] = scale_primitives(block["prims"], sx, sy, block)
      end
      result["hinge"] = block["hinge"] || (block["cat"] == "openings" && block["prims"].any? { |p| p[0] == "a" })
      result.delete("custom")
      result.delete('detail_primitives')
      result['configuration'] = options
      result['name'] = sized_name(result['name'], original, values)
      result = apply_drawing_detail(result,options['detail'])
      validate_block!(result)
      result
    end

    def self.dimension_request(request)
      block = request["personal"] ? @preset_block : catalog_block_by_id(request["id"].to_s)
      if request["selected"]
        target = @edit_target
        model = Sketchup.active_model
        unless target && target.valid? && !target.locked? && model == @edit_model &&
               model.active_entities.include?(target) &&
               model.selection.to_a.sort_by { |item| item.entityID } == (@edit_targets || [target]).sort_by { |item| item.entityID }
          raise ArgumentError, "Select and load the block again before updating."
        end
        unless target.definition.entities.all? { |entity| entity.respond_to?(:start) && entity.respond_to?(:end) } &&
               definition_geometry_matches?(target.definition, @edit_block)
          raise ArgumentError, "The block geometry changed. Load the selection again."
        end
        (@edit_targets || [target]).each do |item|
          unless item.valid? && !item.locked? && model.active_entities.include?(item) &&
              definition_geometry_matches?(item.definition,(@edit_blocks || {})[item.entityID] || @edit_block)
            raise ArgumentError,'A selected block changed or is locked. Load the selection again.'
          end
        end
        block = @edit_block
      end
      raise ArgumentError, "Block is unavailable." unless block
      if block["custom"] && request.key?("customWidth")
        sized = custom_block_for_width(block, request["customWidth"])
        return custom_block_options(sized, request["configuration"])
      end
      if block["custom"]
        base = block["id"].sub("custom_", "")
        width_spec = CUSTOM_BASES.fetch(base)
        block = custom_block(base, width_spec["default"])
      end
      dimensions = request["dimensions"] || {}
      parsed = {}
      dimensions.each do |key, value|
        text = value.to_s.strip
        raise ArgumentError, "Enter a #{key.tr('_', ' ')}." if text.empty?
        parsed[key] = parse_display_length(text)
      end
      # True scale: with the lock on, the typed width or depth scales the whole
      # symbol, so the other side follows and circles and arcs stay true.
      if request["proportional"] == true && proportional_resize?(block)
        parsed = proportional_dimensions(block, parsed, request["driver"].to_s)
      end
      if width_spec && parsed.key?("width") && base != "pocket_door"
        unless parsed["width"].between?(width_spec["min"], width_spec["max"])
          raise ArgumentError, "#{width_spec['label']} width must be #{width_spec['min']}–#{width_spec['max']} mm."
        end
      end
      options = request['configuration'] || {}
      options = options.dup
      LENGTH_OPTION_KEYS.each do |length_key|
        next unless options.key?(length_key)
        options[length_key] = parse_display_length(options[length_key])
      end
      resized_block(block, parsed, options)
    end

    def self.dimension_callback(raw, action)
      request = callback_data(raw)
      raise ArgumentError, "Load the selection before updating." if action == "update" && request["selected"] != true
      if action == 'export'
        export_drawing(request)
        return
      end
      raise ArgumentError, "Unknown dimension action." unless %w[preview place update replace].include?(action)
      block = dimension_request(request)
      if action == "replace"
        count = replace_selection(block)
        execute_dialog_script("CD.dimensionStatus(#{json_for_script(replace_message(count, block))})")
      elsif action == "preview"
        # A width-only card (Wardrobe…, Bookcase…) is rebuilt under its
        # generated id; the card id tells the dialog which sheet it answers.
        execute_dialog_script("CD.dimensionsReady(#{json_for_script({ 'sequence' => request['sequence'], 'id' => request['id'].to_s, 'block' => dialog_block(block) })})")
      elsif action == "update"
        model = Sketchup.active_model
        operation_open = false
        model.start_operation("Resize #{PRODUCT_NAME} Block", true)
        operation_open = true
        begin
          definition=definition_for(block)
          (@edit_targets || [@edit_target]).each { |item| item.definition=definition }
          @edit_block = block
          @edit_blocks={}
          (@edit_targets || [@edit_target]).each { |item| @edit_blocks[item.entityID]=block }
          model.commit_operation
          operation_open = false
        rescue StandardError
          # Aborting once the transaction is closed would either be a no-op or
          # unwind an unrelated operation, and the resize would still be reported
          # as failed after it landed in the model.
          model.abort_operation if operation_open && model.respond_to?(:abort_operation)
          raise
        end
        execute_dialog_script("CD.dimensionStatus('Selected blocks updated in one Undo.')")
        @last_selection_summary = nil
        push_selection_summary(model)
      else
        model = Sketchup.active_model
        block["catalog_id"] = request["id"] unless request["selected"] || request["personal"]
        model.select_tool(PlaceTool.new(block))
        focus_model_window
        # The dialog blocked both actions while this request was in flight, so a
        # successful handover to the tool has to release them again.
        execute_dialog_script("CD.dimensionStatus('Click in the model to place the block.')")
      end
    rescue StandardError => e
      log_error("dimensions", e)
      # A failed preview means the draft itself is unusable, so the actions stay
      # blocked until it is corrected. A failed placement, update or export
      # leaves a valid draft behind and must not grey both buttons out.
      execute_dialog_script("CD.dimensionStatus(#{json_for_script(e.message)}, true, #{json_for_script(request && request["sequence"])}, #{action == 'preview'})")
    end

    def self.load_edit_selection
      model = Sketchup.active_model
      selection = model.selection.to_a
      raise ArgumentError,'Select one or more unlocked Plan Crafter components of the same block type.' if selection.empty?
      snapshots={}
      selection.each do |item|
        unless item.respond_to?(:definition=) && owned_definition?(item.definition) && !item.locked? && model.active_entities.include?(item)
          raise ArgumentError,'Select only unlocked Plan Crafter components in the current editing context.'
        end
        candidate=JSON.parse(item.definition.get_attribute(PREF_KEY,'block_json'))
        validate_block!(candidate)
        unless item.definition.entities.all? { |e| e.respond_to?(:start) && e.respond_to?(:end) } && definition_geometry_matches?(item.definition,candidate)
          raise ArgumentError,'A selected block has manual edits. Save it with Add selection before resizing.'
        end
        snapshots[item.entityID]=candidate
      end
      unless snapshots.values.map { |b| [b['id'],b['source']] }.uniq.length==1
        raise ArgumentError,'Batch editing requires matching block types. Select matching blocks and try again.'
      end
      target=selection.first; block=snapshots[target.entityID]
      @edit_target=target; @edit_targets=selection.dup; @edit_blocks=snapshots
      @edit_model=model; @edit_block=block
      execute_dialog_script("CD.editSelection(#{json_for_script(dialog_block(block))})")
    rescue StandardError => e
      log_error("load selection", e)
      UI.messagebox(e.message)
    end

    # ------------------------------------------------------------------
    # Replace: swap the selected components for a library block in place.
    # Symbols keep their back (headboard, cistern, wall side) at y = d, so
    # the new block's back-centre lands where the old one's was and it stays
    # against the same wall. Rotation and mirroring carry over; any scale on
    # the old instance does not, because the new block has its own true size.
    # ------------------------------------------------------------------

    def self.in_active_context?(item, model = Sketchup.active_model)
      return false unless model
      entities = model.active_entities
      # Comparing owners is constant time; scanning the context is the
      # fallback for objects without a parent.
      if item.respond_to?(:parent) && entities.respond_to?(:parent)
        item.parent == entities.parent
      else
        entities.include?(item)
      end
    end

    def self.replaceable_instance?(item)
      item.respond_to?(:definition) && item.respond_to?(:definition=) &&
        item.respond_to?(:transformation=) && !(item.respond_to?(:locked?) && item.locked?)
    end

    # Back-centre of a definition in its own coordinates. Plan Crafter
    # definitions know their declared outline; other components fall back to
    # their bounds, whose +Y side is the back by the same drafting convention.
    def self.back_anchor(definition)
      if owned_definition?(definition)
        raw = definition.get_attribute(PREF_KEY, "block_json").to_s
        begin
          block = raw.empty? ? nil : JSON.parse(raw)
        rescue JSON::ParserError => e
          log_error("replace anchor", e)
          block = nil
        end
        if block.is_a?(Hash)
          insertion = insertion_point_for(block)
          return pt(block["w"].to_f / 2.0 - insertion[0], block["d"].to_f - insertion[1])
        end
      end
      box = definition.bounds
      Geom::Point3d.new((box.min.x + box.max.x) / 2.0, box.max.y, box.min.z)
    end

    def self.replacement_transformation(old_transformation, old_back, new_back)
      rotation = Geom::Transformation.axes(ORIGIN, old_transformation.xaxis.normalize,
                                           old_transformation.yaxis.normalize,
                                           old_transformation.zaxis.normalize)
      offset = old_back.transform(old_transformation) - new_back.transform(rotation)
      Geom::Transformation.translation(offset) * rotation
    end

    def self.replace_selection(block, model = Sketchup.active_model)
      raise ArgumentError, "Open a model first." unless model
      items = model.selection.to_a
      raise ArgumentError, "Select the components to replace in the model." if items.empty?
      unless items.all? { |item| replaceable_instance?(item) && in_active_context?(item, model) }
        raise ArgumentError, "Select only unlocked components in the current editing context."
      end
      operation_open = false
      model.start_operation("Replace with #{PRODUCT_NAME} Block", true)
      operation_open = true
      begin
        definition = definition_for(block)
        new_back = back_anchor(definition)
        items.each do |item|
          parent = model.edit_transform
          world = replacement_transformation(parent * item.transformation, back_anchor(item.definition), new_back)
          transformation = parent.inverse * world
          item.definition = definition
          item.transformation = transformation
        end
        model.commit_operation
        operation_open = false
      rescue StandardError
        # Same rule as the resize: never abort once the transaction closed.
        model.abort_operation if operation_open && model.respond_to?(:abort_operation)
        raise
      end
      # A loaded edit session now points at geometry that is gone.
      clear_edit_selection
      begin
        record_recent(block["catalog_id"] || block["id"])
      rescue StandardError => e
        log_error("recent replacement", e)
      end
      @last_selection_summary = nil
      push_selection_summary(model)
      items.length
    end

    def self.replace_message(count, block)
      "Replaced #{count == 1 ? 'the selection' : "#{count} components"} with #{block['name']} in one Undo."
    end

    def self.replace_request(raw)
      request = callback_data(raw)
      id = request["id"].to_s
      block = catalog_block_by_id(id)
      raise ArgumentError, "Unknown #{PRODUCT_NAME} block: #{id}." unless block
      if block["custom"]
        base = id.sub(/\Acustom_/, "")
        width = request["width"] || Sketchup.read_default(PREF_KEY, id, CUSTOM_BASES.fetch(base)["default"])
        block = custom_block_with_width(block, width)
        raise ArgumentError, "Enter a valid width." unless block
        block = custom_block_options(block, request["configuration"]) if request["configuration"]
        block = block.dup
        block["catalog_id"] = id
      end
      count = replace_selection(block)
      execute_dialog_script("CD.dimensionStatus(#{json_for_script(replace_message(count, block))})")
      count
    rescue StandardError => e
      log_error("replace", e)
      execute_dialog_script("CD.dimensionStatus(#{json_for_script(e.message)}, true)")
      nil
    end

    def self.normalized_custom_width(card, width)
      return nil unless card && card["custom"]
      base = card["id"].to_s.sub("custom_", "")
      spec = CUSTOM_BASES[base]
      return nil unless spec
      # The dialog sends millimetres. Text that is not a number is refused
      # rather than read as 0 and quietly clamped to the smallest size.
      value = begin
        width.is_a?(Numeric) ? width.to_f : Float(width.to_s.strip)
      rescue ArgumentError, TypeError
        nil
      end
      raise ArgumentError, "Enter a valid width." unless value && value.finite? && value > 0
      value = [[value, spec["min"]].max, spec["max"]].min
      normalize_dimension(value)
    end

    def self.custom_block_for_width(card, width)
      base = card && card["id"].to_s.sub("custom_", "")
      value = normalized_custom_width(card, width)
      return nil unless base && value
      custom_block(base, value)
    end

    def self.custom_block_with_width(card, width)
      return nil unless card && card["custom"]
      base = card["id"].to_s.sub("custom_", "")
      value = normalized_custom_width(card, width)
      return nil unless base && value
      block = custom_block_for_width(card, value)
      return nil unless block
      Sketchup.write_default(PREF_KEY, "custom_#{base}", value)
      block
    end

    # The dialog disables Place until the exact generated geometry arrives, so
    # a preview that cannot be built must say so. Staying silent used to leave
    # the button stuck on "Updating..." with no way to place the block.
    def self.push_custom_preview_failure(id, width, configuration = nil)
      payload = { "id" => id.to_s, "width" => to_num(width), "requestConfig" => configuration }
      execute_dialog_script("CD.customPreviewFailed(#{json_for_script(payload)})")
      nil
    end

    # Drawing detail, paper scale and clearance guides apply to a generated
    # opening exactly as they do to any other block.
    # Explicit units use SketchUp's native parser; bare values follow the
    # model display unit, including decimal feet in architectural models.
    def self.parse_display_length(value)
      text = value.to_s.strip
      # Where "." is the decimal mark, "1,400" is a thousands-grouped 1400,
      # not 1.4; where "," is, it stays a decimal as before.
      if decimal_separator != "," && text =~ /\A[+-]?\d{1,3}(?:,\d{3})+(?:\.\d*)?\z/
        (Float(text.delete(',')) * unit_info[1]).round(9)
      elsif text =~ /\A[+-]?(?:\d+(?:[.,]\d*)?|[.,]\d+)\z/
        (Float(text.tr(',', '.')) * unit_info[1]).round(9)
      else
        text.to_l.to_f / MM
      end
    end

    # Option fields typed as lengths arrive in the model's display unit.
    LENGTH_OPTION_KEYS = %w[door_width spacing clearance_size frame frame_depth].freeze

    def self.custom_block_options(block, configuration)
      options = configuration.is_a?(Hash) ? configuration : callback_data(configuration)
      return block if block.nil? || options.nil? || options.empty?
      options = options.dup
      LENGTH_OPTION_KEYS.each do |length_key|
        next unless options.key?(length_key)
        options[length_key] = parse_display_length(options[length_key])
      end
      resized_block(block, {}, options)
    end

    def self.push_custom_preview(id, width, configuration = nil)
      card = block_by_id(id.to_s)
      normalized_width = normalized_custom_width(card, width)
      block = custom_block_options(custom_block_for_width(card, width), configuration)
      return push_custom_preview_failure(id, width, configuration) unless block
      payload = {
        "id" => id.to_s,
        # Report the same clamped/normalized width used to generate the
        # preview. Otherwise a defensive out-of-range callback can return
        # 1500 mm geometry labelled as 9999 mm, which the dialog will reject
        # as a stale response.
        "width" => normalized_width,
        "requestConfig" => configuration,
        "block" => dialog_block(block)
      }
      unless execute_dialog_script("CD.updateCustomPreview(#{json_for_script(payload)})")
        return push_custom_preview_failure(id, normalized_width, configuration)
      end
      payload
    rescue StandardError => e
      log_error("custom preview", e)
      push_custom_preview_failure(id, width, configuration)
    end

    def self.place_request(value, explicit_width = nil)
      request = value.is_a?(Hash) ? value : callback_data(value)
      id = request["id"] || request["value"]
      id = id.to_s
      width = explicit_width.nil? ? (request["widthMm"] || request["width"]) : explicit_width
      model = Sketchup.active_model
      unless model
        UI.messagebox("Open a model first.")
        return nil
      end

      block = catalog_block_by_id(id)
      if block && block["custom"]
        block = width.nil? ? prompt_custom(block) : custom_block_with_width(block, width)
        return nil if width.nil? && !block
        if block
          block = custom_block_options(block, request["configuration"]) if request["configuration"]
          block = block.dup
          block["catalog_id"] = id
        end
      end
      raise ArgumentError, "Unknown #{PRODUCT_NAME} block: #{id}." unless block

      options = {}
      %w[repeat anchor angle flip smartAlign].each do |key|
        next unless request.key?(key)
        options[key] = request[key]
        # Persist requested settings without sending them to the old tool;
        # PlaceTool receives the same options when it is created below.
        set_preference(key, request[key], false)
      end
      tool = PlaceTool.new(block, options)
      model.select_tool(tool)
      focus_model_window
      tool
    rescue StandardError => e
      log_error("place callback", e)
      UI.messagebox("#{PRODUCT_NAME} error: #{e.message}")
      nil
    end

    def self.rename_my_block(id, payload)
      options = callback_data(payload)
      requested = options["name"] || options["value"]
      # Only a real string names the block; an empty Hash/Object payload must
      # fall through to the inputbox, not become "{}".
      name = requested.is_a?(String) ? requested : nil
      values = my_blocks
      block = values.find { |item| item["id"] == id.to_s }
      return nil unless block
      if name.nil? || name.strip.empty? || name == id.to_s
        result = UI.inputbox(["Name"], [block["name"]], "Rename #{PRODUCT_NAME} Block")
        return nil unless result
        name = result[0]
      end
      clean_name = name.to_s.strip[0, 100]
      raise ArgumentError, "Name cannot be empty." if clean_name.empty?
      block["name"] = clean_name
      block["cat"] = catalog_category(options["category"] || options["cat"], block["cat"]) if
        options.key?("category") || options.key?("cat")
      block["tags"] = clean_tags(options["tags"]) if options.key?("tags")
      save_my_blocks(values)
      refresh_dialog
      block
    rescue StandardError => e
      log_error("rename block", e)
      UI.messagebox("#{PRODUCT_NAME} could not rename the block:\n#{e.message}")
      nil
    end

    def self.duplicate_my_block(id, payload = nil)
      values = my_blocks
      original = values.find { |item| item["id"] == id.to_s }
      return nil unless original
      if values.length >= MAX_MY_BLOCKS
        raise ArgumentError, "My Blocks is full (maximum #{MAX_MY_BLOCKS})."
      end
      duplicate = JSON.parse(JSON.generate(original))
      options = callback_data(payload)
      requested_name = options["name"] || options["value"]
      duplicate["name"] = requested_name.is_a?(String) ? requested_name.strip : ""
      if duplicate["name"].empty? || duplicate["name"] == id.to_s
        duplicate["name"] = "#{original['name']} Copy"
      end
      stamp = Time.now.to_f
      digest = Digest::SHA256.hexdigest(JSON.generate([original["id"], stamp]))[0, 12]
      duplicate["id"] = "my_#{digest}"
      duplicate["createdAt"] = stamp
      duplicate = sanitize_user_block(duplicate, "my_blocks")
      values.unshift(duplicate)
      save_my_blocks(values)
      refresh_dialog
      duplicate
    rescue StandardError => e
      log_error("duplicate block", e)
      UI.messagebox("#{PRODUCT_NAME} could not duplicate the block:\n#{e.message}")
      nil
    end

    def self.prune_saved_ids(ids)
      block_ids = ids.map { |id| id.to_s }
      favs = favorites
      recent_values = recents
      old_favorites = favs.length
      old_recents = recent_values.length
      favs.delete_if { |id| block_ids.include?(id) }
      recent_values.delete_if { |id| block_ids.include?(id) }
      changed_favorites = favs.length != old_favorites
      changed_recents = recent_values.length != old_recents
      write_json_default("favorites", favs) if changed_favorites
      write_json_default("recents", recent_values) if changed_recents
    end

    def self.prune_saved_id(id)
      prune_saved_ids([id])
    end

    def self.handle_library_action(action, argument = nil, detail = nil)
      name = action.to_s
      data = callback_data(argument)
      id = data["id"] || data["value"] || argument
      case name
      when "import_pack"
        import_pack(data["path"] || (argument unless argument.is_a?(Hash)))
      when "export_my_blocks"
        export_pack("my_blocks", data["path"])
      when "export_pack"
        export_pack(data["source"] || id, data["path"] || detail)
      when "rename"
        rename_my_block(id, detail || data)
      when "duplicate"
        duplicate_my_block(id, detail || data)
      when "delete", "delete_my_block"
        remove_my_block(id)
      when "delete_pack", "remove_pack"
        remove_pack(id)
      end
    end

    # ------------------------------------------------------------------
    # Catalog dialog
    # ------------------------------------------------------------------

    def self.normalized_category(value)
      id = value.to_s
      return "all" if id == "all"
      id = CATEGORY_MIGRATIONS[id] || id
      CATEGORIES.any? { |category| category[0] == id } ? id : "all"
    end

    def self.dialog_block(block, source = nil)
      geometry = block
      if block["custom"]
        base = block["id"].to_s.sub("custom_", "")
        spec = CUSTOM_BASES[base]
        if spec
          width = Sketchup.read_default(PREF_KEY, "custom_#{base}", spec["default"]).to_f
          width = [[width, spec["min"]].max, spec["max"]].min
          generated = custom_block(base, width)
          geometry = generated if generated
        end
      end
      payload = {
        "id" => block["id"],
        "name" => block["name"],
        "cat" => block["cat"],
        "w" => geometry["w"],
        "d" => geometry["d"],
        "source" => source || block["source"] || "built_in"
      }
      begin
        coords, styles = expanded_coords_and_styles(geometry)
        payload["segments"] = coords
        payload["lineStyles"] = styles
      rescue StandardError => e
        log_error("line styles", e)
        payload["segments"] = []
        payload["lineStyles"] = []
      end
      # Custom openings are generated from one width, so the dialog keeps their
      # size panel for them; the dimension editor is only for blocks with real
      # editable construction. Sending dimensions for both would win, because
      # the dialog gates the size panel on the key being absent.
      payload["dimensions"] = edit_dimensions(geometry) unless block["custom"] && smart_family(geometry).nil?
      payload['configuration'] = configuration_for(geometry)
      payload['clearanceSegments'] = clearance_coords(geometry)
      payload['dimensionContext'] = smart_family(geometry)
      payload['selectionCount'] = (@edit_targets || []).length
      payload['optionFields'] = configuration_schema(geometry)
      payload['componentDimensions'] = geometry['component_dimensions'] || []
      payload['resizeMode'] = (smart_family(geometry) || opening_kind(geometry)) ? 'parametric' : 'scaled'
      payload['standardSizes'] = standard_sizes(geometry, block)
      if payload["source"] == "built_in"
        window = face_window_type(block)
        payload["faceWindow"] = window if %w[slider corner].include?(window)
        door = face_door_kind(block)
        payload["faceDoor"] = door if door
      end
      payload["custom"] = true if block["custom"]
      payload["drawable"] = true if draw_kind(block)
      variant = VARIANT_CARDS[block["id"].to_s]
      payload["variantOf"] = variant if variant
      payload["family"] = true if VARIANT_CARDS.value?(block["id"].to_s)
      %w[tags aliases keywords insert insertion sleep_w sleep_d nightstand_count
         preset set_items clear_w bed_x].each do |key|
        payload[key] = block[key] if block.key?(key)
      end
      payload
    end

    def self.dialog_payload
      label, mm_per, dp = unit_info
      last_category = Sketchup.read_default(PREF_KEY, "last_cat", "all")
      libraries = library_map
      selected_source = active_source
      dialog_libraries = {}
      libraries.each do |source, blocks|
        # Keep core sources instantly switchable, but only serialize the
        # selected imported pack. This prevents large pack collections from
        # turning every dialog refresh into a multi-megabyte script.
        next if source.index("pack:") == 0 && selected_source != "all" && source != selected_source
        dialog_libraries[source] = blocks.map { |block| dialog_block(block, source) }
      end
      specs = {}
      CUSTOM_BASES.each do |base, spec|
        last = Sketchup.read_default(PREF_KEY, "custom_#{base}", spec["default"]).to_f
        last = [[last, spec["min"]].max, spec["max"]].min
        specs[base] = {
          "label" => spec["label"],
          "min" => spec["min"],
          "max" => spec["max"],
          "default" => spec["default"],
          "last" => last
        }
      end
      placement = @placement_tool ? @placement_tool.status_payload : { "active" => false }
      {
        "personalPresets" => personal_presets.map { |p| {"id"=>p["id"],"name"=>p["name"]} },
        "categories" => CATEGORIES.map { |c| { "id" => c[0], "name" => c[1] } },
        "blocks" => dialog_libraries[selected_source] || dialog_libraries["built_in"],
        "libraries" => dialog_libraries,
        "sources" => library_sources,
        "activeSource" => selected_source,
        "favorites" => favorites,
        "recents" => recents,
        "preferences" => preferences,
        "placement" => placement,
        "customSpecs" => specs,
        "capabilities" => {
          "add_selection" => true,
          "import_pack" => true,
          "export_my_blocks" => true,
          "myBlocks" => true,
          "currentModel" => true,
          "packImport" => true,
          "packExport" => true,
          "smartPlacement" => true
        },
        "version" => VERSION,
        "build" => BUILD,
        "productName" => PRODUCT_NAME,
        "unit" => { "label" => label, "mm_per" => mm_per, "dp" => dp },
        "lastCat" => normalized_category(last_category),
        "modelSelection" => selection_summary
      }
    end

    def self.reset_dialog_reference
      dialog = @dialog
      @dialog = nil
      @placement_status_dialog = nil
      @last_placement_status = nil
      stop_selection_watch
      begin
        # A dropped instance still owns its window. Leaving it open keeps the
        # orphan's callbacks firing alongside the next dialog's.
        dialog.close if dialog && dialog.respond_to?(:close)
      rescue StandardError => e
        log_error("dialog close", e)
      end
    end

    # "Load selected" state belongs to the document it came from. There are no
    # model observers here, so without this the dialog keeps reporting a
    # selection from a document the user already closed.
    def self.clear_edit_selection
      @edit_target = nil
      @edit_targets = nil
      @edit_blocks = nil
      @edit_block = nil
      @edit_model = nil
    end

    # ------------------------------------------------------------------
    # Model selection awareness. While the panel is open, a selection of
    # Plan Crafter components is summarised for the "In model" banner so
    # resizing never needs a separate "Load selected" step. The observers
    # are attached only while the dialog exists and removed when it closes.
    # ------------------------------------------------------------------

    MAX_SUMMARY_SELECTION = 200

    # SketchUp dispatches observer callbacks by name; the API base classes
    # are used where the host defines them.
    class SelectionWatcher < (defined?(Sketchup::SelectionObserver) ? Sketchup::SelectionObserver : Object)
      def onSelectionBulkChange(_selection); CadDrawer.selection_changed; end
      def onSelectionCleared(_selection); CadDrawer.selection_changed; end
      def onSelectionAdded(_selection, _entity); CadDrawer.selection_changed; end
      def onSelectedRemoved(_selection, _entity); CadDrawer.selection_changed; end
      def onSelectionRemoved(_selection, _entity); CadDrawer.selection_changed; end
    end

    class ModelWatcher < (defined?(Sketchup::AppObserver) ? Sketchup::AppObserver : Object)
      def onNewModel(model); CadDrawer.watch_selection(model); end
      def onOpenModel(model); CadDrawer.watch_selection(model); end
      def onActivateModel(model); CadDrawer.watch_selection(model); end
    end

    def self.selection_summary(model = Sketchup.active_model)
      selection = model && model.respond_to?(:selection) ? model.selection : nil
      items = selection ? selection.to_a : []
      return { "count" => 0 } if items.empty?
      summary = { "count" => items.length, "editable" => false }
      return summary.merge("faces" => items.length) if items.all? { |item| draft_face?(item) }
      return summary if items.length > MAX_SUMMARY_SELECTION
      # Any unlocked component can be swapped for a library block, including
      # CAD imports that Plan Crafter did not create.
      if items.all? { |item| replaceable_instance?(item) && in_active_context?(item) }
        summary["replaceable"] = true
        names = items.map { |item| item.definition.name.to_s }.uniq
        summary["name"] = names.first if names.length == 1
      end
      ids = items.map do |item|
        definition = item.respond_to?(:definition) ? item.definition : nil
        return summary unless definition && definition.respond_to?(:get_attribute) && owned_definition?(definition)
        definition.get_attribute(PREF_KEY, "block_id").to_s
      end
      return summary.merge("mixed" => true) unless ids.uniq.length == 1
      block = JSON.parse(items.first.definition.get_attribute(PREF_KEY, "block_json").to_s)
      summary.merge("editable" => true, "id" => block["id"], "name" => block["name"].to_s,
                    "w" => block["w"], "d" => block["d"],
                    "locked" => items.any? { |item| item.respond_to?(:locked?) && item.locked? })
    rescue StandardError => e
      log_error("selection summary", e)
      { "count" => items ? items.length : 0, "editable" => false }
    end

    def self.push_selection_summary(model = Sketchup.active_model)
      return false unless @dialog
      serialized = json_for_script(selection_summary(model))
      return true if @last_selection_summary == serialized
      @last_selection_summary = serialized if execute_dialog_script("CD.modelSelection(#{serialized})")
      true
    end

    # Rubber-band selections raise one event per entity; coalesce them.
    def self.selection_changed
      return unless @dialog
      return if @selection_timer
      @selection_timer = UI.start_timer(0.12, false) do
        @selection_timer = nil
        push_selection_summary
      end
    rescue StandardError => e
      @selection_timer = nil
      log_error("selection observer", e)
    end

    def self.watch_selection(model)
      unwatch_selection
      return unless @dialog && model && model.respond_to?(:selection)
      selection = model.selection
      return unless selection.respond_to?(:add_observer)
      @selection_watcher ||= SelectionWatcher.new
      selection.add_observer(@selection_watcher)
      @watched_selection = selection
      @last_selection_summary = nil
      push_selection_summary(model)
    rescue StandardError => e
      log_error("watch selection", e)
    end

    def self.unwatch_selection
      if @watched_selection && @selection_watcher && @watched_selection.respond_to?(:remove_observer)
        @watched_selection.remove_observer(@selection_watcher)
      end
    rescue StandardError => e
      log_error("unwatch selection", e)
    ensure
      @watched_selection = nil
    end

    def self.start_selection_watch
      if Sketchup.respond_to?(:add_observer) && !@model_watcher
        @model_watcher = ModelWatcher.new
        Sketchup.add_observer(@model_watcher)
      end
      watch_selection(Sketchup.active_model)
    rescue StandardError => e
      log_error("start selection watch", e)
    end

    def self.stop_selection_watch
      unwatch_selection
      if @model_watcher && Sketchup.respond_to?(:remove_observer)
        Sketchup.remove_observer(@model_watcher)
      end
      @model_watcher = nil
      @last_selection_summary = nil
    rescue StandardError => e
      @model_watcher = nil
      log_error("stop selection watch", e)
    end

    def self.refresh_dialog
      return false unless @dialog
      model = Sketchup.active_model
      placement_tool_deactivated(@placement_tool) if @overlay_model && @overlay_model != model
      clear_edit_selection if @edit_model && !@edit_model.equal?(model)
      payload = dialog_payload
      payload.delete("blocks") if payload["libraries"].key?(payload["activeSource"]) || payload["activeSource"] == "all"
      script = "CD.init(#{json_for_script(payload)})"
      return true if execute_dialog_script(script)

      # HtmlDialog can outlive its browser page after a close or reload. Do
      # not keep sending callbacks to that dead instance; show_dialog will
      # create a fresh one on the next request.
      reset_dialog_reference
      false
    rescue StandardError => e
      reset_dialog_reference
      log_error("dialog refresh", e)
      false
    end

    def self.show_dialog
      if @dialog
        begin
          if @dialog.visible?
            @dialog.bring_to_front
            return if refresh_dialog
          else
            reset_dialog_reference
          end
        rescue StandardError => e
          log_error("dialog refresh", e)
          reset_dialog_reference
        end
      end

      @dialog = UI::HtmlDialog.new(
        :dialog_title => PRODUCT_NAME,
        :preferences_key => "Demchenko_CadDrawer",
        :style => (defined?(UI::HtmlDialog::STYLE_UTILITY) ? UI::HtmlDialog::STYLE_UTILITY : UI::HtmlDialog::STYLE_DIALOG),
        :width => 380,
        :min_width => 380,
        :max_width => 380,
        :use_content_size => Sketchup.version.to_s !~ /\A21\.1(?:\.|$)/,
        :height => 680,
        :resizable => true
      )
      @dialog.set_file(File.join(DIR, "html", "dialog.html"))

      @dialog.add_action_callback("ready") do |_ctx|
        begin
          refresh_dialog
        rescue StandardError => e
          log_error("dialog ready", e)
        end
      end

      @dialog.add_action_callback("refresh") do |_ctx|
        begin
          refresh_dialog
        rescue StandardError => e
          log_error("dialog refresh", e)
        end
      end

      @dialog.add_action_callback("sync") do |_ctx|
        begin
          sync_dialog_state
        rescue StandardError => e
          log_error("dialog sync", e)
        end
      end

      @dialog.add_action_callback("cat") do |_ctx, cat_id|
        begin
          Sketchup.write_default(PREF_KEY, "last_cat", normalized_category(cat_id))
        rescue StandardError => e
          log_error("cat callback", e)
        end
      end

      @dialog.add_action_callback("favorite") do |_ctx, id, enabled|
        begin
          set_favorite(id, enabled)
        rescue StandardError => e
          log_error("favorite callback", e)
          UI.messagebox("#{PRODUCT_NAME} error: #{e.message}")
        end
      end

      @dialog.add_action_callback("preference") do |_ctx, key, value|
        begin
          set_preference(key, value)
        rescue StandardError => e
          log_error("preference callback", e)
        end
      end

      @dialog.add_action_callback("place") do |_ctx, request|
        place_request(request)
      end

      @dialog.add_action_callback("face_draft") { |_ctx, raw| face_draft_request(raw) }
      @dialog.add_action_callback("replace") { |_ctx, request| replace_request(request) }
      @dialog.add_action_callback("draw_opening") { |_ctx, request| draw_request(request) }
      @dialog.add_action_callback("dimensions") { |_ctx, raw, action| dimension_callback(raw, action) }
      @dialog.add_action_callback("preset") { |_ctx, action, raw| preset_action(action,raw) }
      @dialog.add_action_callback("load_edit_selection") { |_ctx| load_edit_selection }

      @dialog.add_action_callback("custom_preview") do |_ctx, id, width, configuration|
        push_custom_preview(id, width, configuration)
      end

      @dialog.add_action_callback("placement_action") do |_ctx, action, value|
        unless @placement_tool
          # A repeat-mode tool the user switched away from leaves the bar
          # offering actions nothing can answer. Publish the real state so the
          # dialog cannot claim a placement that is no longer running.
          push_placement_status
          next
        end
        begin
          @placement_tool.perform_action(action, value)
        rescue StandardError => e
          log_error("placement action", e)
        end
      end

      @dialog.add_action_callback("source") do |_ctx, source|
        begin
          set_active_source(source)
          refresh_dialog
        rescue StandardError => e
          log_error("source callback", e)
        end
      end

      @dialog.add_action_callback("add_selection") do |_ctx, payload|
        add_selection(payload)
      end

      library_callback = proc do |_ctx, action, argument, detail|
        begin
          handle_library_action(action, argument, detail)
        rescue StandardError => e
          log_error("library action", e)
        end
      end
      @dialog.add_action_callback("library_action", &library_callback)
      @dialog.add_action_callback("libraryAction", &library_callback)

      # Otherwise the reference outlives the window and every later push targets
      # a destroyed page until the next visible? probe happens to run.
      dialog = @dialog
      dialog.set_on_closed do
        if @dialog.equal?(dialog)
          @dialog = nil
          reset_dialog_reference
        end
      end

      @dialog.show
      start_selection_watch
    end

    # ------------------------------------------------------------------
    # UI registration
    # ------------------------------------------------------------------

    unless file_loaded?(__FILE__)
      cmd = UI::Command.new(PRODUCT_NAME) { show_dialog }
      cmd.tooltip = PRODUCT_NAME
      cmd.status_bar_text = "Open the #{PRODUCT_NAME} 2D block catalog."
      # Vector icons stay crisp on retina: PDF on Mac, SVG on Windows
      # (per SketchUp's toolbar icon rules). PNG as a last-resort fallback.
      vector_name = Sketchup.platform == :platform_win ? "cad_drawer.svg" : "cad_drawer.pdf"
      vector = File.join(DIR, "icons", vector_name)
      if Sketchup.version.to_i >= 16 && File.exist?(vector)
        cmd.small_icon = vector
        cmd.large_icon = vector
      else
        small = File.join(DIR, "icons", "cad_drawer_24.png")
        large = File.join(DIR, "icons", "cad_drawer_48.png")
        if File.exist?(small) && File.exist?(large)
          cmd.small_icon = small
          cmd.large_icon = large
        end
      end

      UI.menu("Extensions").add_item(cmd)
      toolbar = UI::Toolbar.new(PRODUCT_NAME)
      toolbar.add_item(cmd)
      toolbar.restore

      if UI.respond_to?(:add_context_menu_handler)
        UI.add_context_menu_handler do |context_menu|
          model = Sketchup.active_model
          selection = model && model.respond_to?(:selection) ? model.selection : nil
          next unless selection && selection.respond_to?(:empty?) && !selection.empty?
          context_menu.add_item("Add Selection to #{PRODUCT_NAME}") { add_selection }
        end
      end

      file_loaded(__FILE__)
    end
  end
end
