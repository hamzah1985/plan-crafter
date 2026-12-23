# blocks.rb — the Plan Crafter block library.
#
# Every block is pure 2D linework defined in millimetres, origin at the
# bottom-left of its bounding box, Y up. The SAME data draws the SketchUp
# geometry (main.rb) and the catalog SVG thumbnails (dialog JS), so the
# thumbnail can never drift from what gets placed.
#
# Primitives:
#   ["l", x1, y1, x2, y2]          line
#   ["r", x, y, w, h]              rectangle (4 lines)
#   ["c", cx, cy, r]               circle
#   ["a", cx, cy, r, a1, a2]       arc, degrees CCW from +X

Sketchup.require File.join(File.dirname(__FILE__.dup.force_encoding("UTF-8")), "symbol_design")
Sketchup.require File.join(File.dirname(__FILE__.dup.force_encoding("UTF-8")), "parametric")
# The catalog's dining sets and desk cluster are drawn by the generators here.
Sketchup.require File.join(File.dirname(__FILE__.dup.force_encoding("UTF-8")), "workflow")

module Demchenko
  module CadDrawer
    CATEGORIES = [
      ["bedroom",  "Bedroom"],
      ["living",   "Living"],
      ["dining",   "Dining"],
      ["office",   "Office"],
      ["kitchen",  "Kitchen & Laundry"],
      ["bathroom", "Bathroom"],
      ["openings", "Openings"],
      ["site",     "Site / Other"],
      ["annotation", "Annotation"]
    ].freeze

    # --- Parametric generators --------------------------------------------
    # Used both to pre-generate standard-size catalog entries and to build
    # custom-width blocks from the "Custom…" cards (main.rb).

    DIMENSION_PRECISION = 3 # mm; keeps cache/id values stable across unit conversions

    # Hanger marks follow a fixed 95 mm pitch, so a long run asks for many of
    # them. The callers' ceiling and the helper's own clamp must agree: the
    # smaller limit the helper used to apply silently spread the requested
    # hangers over a wider pitch instead of drawing them.
    RAIL_HANGER_MAXIMUM = 46

    def self.normalize_dimension(value)
      number = value.to_f
      unless number.finite? && number > 0
        raise ArgumentError, "dimension must be a positive finite number"
      end
      rounded = number.round(DIMENSION_PRECISION)
      rounded == rounded.to_i ? rounded.to_i : rounded
    end

    def self.dimension_label(value)
      number = normalize_dimension(value)
      return number.to_s if number.is_a?(Integer)
      format("%.#{DIMENSION_PRECISION}f", number).sub(/\.?0+\z/, "")
    end

    def self.dimension_id(value)
      dimension_label(value).tr(".", "_")
    end

    # Closed stadium/oval outlines built from the same line/arc primitives as
    # every other block. These read more like real plan-view sanitaryware than
    # circles, without introducing a preview-only geometry type.
    def self.vertical_capsule(cx, bottom, top, radius)
      [
        ["l", cx - radius, bottom + radius, cx - radius, top - radius],
        ["a", cx, bottom + radius, radius, 180, 360],
        ["l", cx + radius, bottom + radius, cx + radius, top - radius],
        ["a", cx, top - radius, radius, 0, 180]
      ]
    end

    def self.horizontal_capsule(left, right, cy, radius)
      [
        ["l", left + radius, cy - radius, right - radius, cy - radius],
        ["a", left + radius, cy, radius, 90, 270],
        ["l", left + radius, cy + radius, right - radius, cy + radius],
        ["a", right - radius, cy, radius, -90, 90]
      ]
    end

    # Opening generators take the frame width along the wall and the frame
    # depth across it (mm) that the opening's options set; the block records
    # both so a redraw keeps them.
    def self.door_block(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      width = normalize_dimension(w)
      label = dimension_label(width)
      frame = opening_frame(frame)
      frame_depth = opening_frame_depth(frame_depth)
      { "id" => "door_#{dimension_id(width)}", "name" => "Door #{label}", "cat" => "openings",
        "w" => width, "d" => hinged_door_depth(width, 1, frame, frame_depth),
        "frame" => frame, "frame_depth" => frame_depth, "prims" => draft_door(width, frame, frame_depth),
        "tags" => ["door", "hinged", "swing", "opening"] }
    end

    def self.double_door_block(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      width = normalize_dimension(w)
      label = dimension_label(width)
      frame = opening_frame(frame)
      frame_depth = opening_frame_depth(frame_depth)
      { "id" => "door_double_#{dimension_id(width)}", "name" => "Double Door #{label}",
        "cat" => "openings", "w" => width, "d" => hinged_door_depth(width, 2, frame, frame_depth),
        "frame" => frame, "frame_depth" => frame_depth, "prims" => draft_double_door(width, frame, frame_depth),
        "tags" => ["door", "double", "hinged", "swing", "opening"] }
    end

    def self.window_block(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      width = normalize_dimension(w)
      label = dimension_label(width)
      frame = opening_frame(frame)
      frame_depth = opening_frame_depth(frame_depth)
      { "id" => "window_#{dimension_id(width)}", "name" => "Window #{label}",
        "cat" => "openings", "w" => width, "d" => frame_depth, "frame" => frame, "frame_depth" => frame_depth,
        "prims" => draft_window(width, frame_depth, 2, frame),
        "tags" => ["window", "glazing", "opening"] }
    end

    def self.wardrobe_block(w)
      width = normalize_dimension(w)
      label = dimension_label(width)
      { "id" => "wardrobe_#{dimension_id(width)}", "name" => "Sliding Wardrobe #{label}",
        "cat" => "bedroom", "w" => width, "d" => 600, "prims" => draft_wardrobe(width, 600),
        "tags" => ["wardrobe", "closet", "sliding wardrobe", "storage", "clothes", "bedroom"] }
    end

    def self.base_cabinet_block(w)
      width = normalize_dimension(w)
      label = dimension_label(width)
      { "id" => "base_cabinet_#{dimension_id(width)}",
        "name" => "Base Cabinet Run #{label}", "cat" => "kitchen",
        "w" => width, "d" => 600, "prims" => draft_base_run(width, 600),
        "tags" => ["base cabinet", "counter", "countertop", "casework", "kitchen"] }
    end

    def self.sliding_door_block(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      width = normalize_dimension(w)
      label = dimension_label(width)
      frame = opening_frame(frame)
      frame_depth = opening_frame_depth(frame_depth)
      { "id" => "sliding_door_#{dimension_id(width)}", "name" => "Sliding Door #{label}",
        "cat" => "openings", "w" => width, "d" => frame_depth, "frame" => frame, "frame_depth" => frame_depth,
        "prims" => draft_sliding(width, frame_depth, 2, frame),
        "tags" => ["door", "sliding", "patio", "glazed", "opening"] }
    end

    # Named and bounded by its clear opening; the assembly adds the pocket
    # and both frames.
    def self.pocket_door_block(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      clear_width = normalize_dimension(w)
      label = dimension_label(clear_width)
      frame = opening_frame(frame)
      frame_depth = opening_frame_depth(frame_depth)
      { "id" => "pocket_door_#{dimension_id(clear_width)}", "name" => "Pocket Door #{label}",
        "cat" => "openings", "w" => pocket_door_width(clear_width, frame), "d" => frame_depth,
        "frame" => frame, "frame_depth" => frame_depth,
        "clear_w" => clear_width, "prims" => draft_pocket(clear_width, frame_depth, frame),
        "tags" => ["door", "pocket", "sliding", "recessed", "clear opening", "opening"] }
    end

    def self.bookcase_block(w)
      width = normalize_dimension(w)
      label = dimension_label(width)
      { "id" => "bookcase_#{dimension_id(width)}", "name" => "Bookcase / Shelving #{label}",
        "cat" => "living", "w" => width, "d" => 350, "prims" => draft_bookcase(width, 350),
        "tags" => ["bookcase", "bookshelf", "shelving", "shelves", "storage", "living"] }
    end

    def self.pantry_block(w)
      width = normalize_dimension(w)
      label = dimension_label(width)
      { "id" => "pantry_#{dimension_id(width)}", "name" => "Tall Pantry #{label}",
        "cat" => "kitchen", "w" => width, "d" => 600, "prims" => draft_pantry(width, 600),
        "tags" => ["pantry", "tall cabinet", "larder", "food storage", "kitchen"] }
    end

    def self.closet_run_block(w)
      width = normalize_dimension(w)
      label = dimension_label(width)
      { "id" => "closet_run_#{dimension_id(width)}", "name" => "Reach-In Closet #{label}",
        "cat" => "bedroom", "w" => width, "d" => 650, "prims" => draft_closet_run(width, 650),
        "tags" => ["closet", "reach-in closet", "wardrobe", "clothes rod", "shelf", "sliding doors", "storage"] }
    end

    # Custom-width limits per generator (mm).
    CUSTOM_BASES = {
      "door"        => { "label" => "Door",        "min" => 400,  "max" => 1500, "default" => 900 },
      "door_double" => { "label" => "Double Door", "min" => 800,  "max" => 3000, "default" => 1500 },
      "window"      => { "label" => "Window",      "min" => 300,  "max" => 4000, "default" => 1200 },
      "wardrobe"    => { "label" => "Wardrobe",    "min" => 600,  "max" => 4000, "default" => 1800 },
      "base_cabinet" => { "label" => "Base Cabinet Run", "min" => 300, "max" => 6000,
                           "default" => 2400 },
      "sliding_door" => { "label" => "Sliding Door", "min" => 900, "max" => 6000,
                           "default" => 2400 },
      "pocket_door" => { "label" => "Pocket Door", "min" => 600, "max" => 1800,
                          "default" => 900 },
      "bookcase"    => { "label" => "Bookcase / Shelving", "min" => 400, "max" => 4000,
                          "default" => 1200 },
      "pantry"      => { "label" => "Tall Pantry", "min" => 300, "max" => 2400,
                          "default" => 900 },
      "closet_run"  => { "label" => "Reach-In Closet", "min" => 600, "max" => 5000,
                          "default" => 1800 }
    }.freeze

    def self.custom_block(base, w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      spec = CUSTOM_BASES[base]
      return nil unless spec
      value = w.to_s.to_f
      value = spec["min"] unless value.finite? && value >= spec["min"]
      value = spec["max"] if value > spec["max"]
      value = normalize_dimension(value)
      block = case base
      when "door"        then door_block(value, frame, frame_depth)
      when "door_double" then double_door_block(value, frame, frame_depth)
      when "window"      then window_block(value, frame, frame_depth)
      when "wardrobe"    then wardrobe_block(value)
      when "base_cabinet" then base_cabinet_block(value)
      when "sliding_door" then sliding_door_block(value, frame, frame_depth)
      when "pocket_door" then pocket_door_block(value, frame, frame_depth)
      when "bookcase"    then bookcase_block(value)
      when "pantry"      then pantry_block(value)
      when "closet_run"  then closet_run_block(value)
      end
      draft_linework(draft_symbol(block))
    end

    # Doors, double doors and windows are one card each: the sizes that
    # used to be separate cards are chips in the card's sheet, found by the
    # same searches. Other width cards keep the "…" that marks them.
    FAMILY_CARD_BASES = %w[door door_double window].freeze

    def self.custom_card(base)
      spec = CUSTOM_BASES[base]
      return nil unless spec
      block = custom_block(base, spec["default"])
      return nil unless block
      block["id"] = "custom_#{base}"
      block["custom"] = true
      if FAMILY_CARD_BASES.include?(base)
        block["name"] = spec["label"]
        widths = OPENING_STANDARD_WIDTHS[base] || []
        block["tags"] = (block["tags"] + widths.map { |w| "#{spec['label'].downcase} #{w}" }).uniq
      else
        block["name"] = "#{spec['label']}…"
      end
      block
    end

    DOOR_VARIANTS = (
      [600, 700, 800, 900, 1000].map { |w| door_block(w) } +
      [1200, 1500, 1800].map { |w| double_door_block(w) } +
      [600, 900, 1200, 1500, 1800].map { |w| window_block(w) } +
      ["door", "door_double", "window"].map { |b| custom_card(b) }
    ).freeze

    NIGHTSTAND_BED_IDS = %w[
      bed_single bed_twin_us bed_single_eu bed_queen bed_king bed_bunk
      bed_double bed_cal_king bed_twin_xl bed_toddler bed_loft crib daybed
      murphy_bed trundle_bed sofa_bed
    ].freeze
    BED_SET_ITEMS = {
      "bed_single" => { "bed" => 1, "nightstand" => 2 },
      "bed_twin_us" => { "bed" => 1, "nightstand" => 2 },
      "bed_single_eu" => { "bed" => 1, "nightstand" => 2 },
      "bed_queen" => { "bed" => 1, "nightstand" => 2 },
      "bed_king" => { "bed" => 1, "nightstand" => 2 },
      "bed_bunk" => { "bunk_bed" => 1, "nightstand" => 2, "sleeping_places" => 2 },
      "bed_double" => { "bed" => 1, "nightstand" => 2 },
      "bed_cal_king" => { "bed" => 1, "nightstand" => 2 },
      "bed_twin_xl" => { "bed" => 1, "nightstand" => 2 },
      "bed_toddler" => { "toddler_bed" => 1, "nightstand" => 2 },
      "bed_loft" => { "loft_bed" => 1, "desk" => 1, "nightstand" => 2 },
      "crib" => { "crib" => 1, "nightstand" => 2 },
      "daybed" => { "daybed" => 1, "nightstand" => 2 },
      "murphy_bed" => { "murphy_bed" => 1, "nightstand" => 2 },
      "trundle_bed" => { "trundle_bed" => 1, "nightstand" => 2, "sleeping_places" => 2 },
      "sofa_bed" => { "sofa_bed" => 1, "nightstand" => 2 }
    }.freeze
    NIGHTSTAND_WIDTH = 450
    NIGHTSTAND_DEPTH = 400
    NIGHTSTAND_GAP = 100

    def self.translate_primitive(primitive, dx, dy)
      # Preserve an optional trailing line-style flag ("thick"/"thin"/"dashed").
      # Valid geometry values are always Numeric, so a trailing String can
      # only be a style flag. No arity lookup here: this file loads before
      # main.rb defines PRIMITIVE_ARITY, and BLOCKS construction below calls
      # this method during that load.
      style = primitive[-1].is_a?(String) && primitive.length > 1 &&
              primitive[0].is_a?(String) &&
              primitive[1].is_a?(Numeric) ? primitive[-1] : nil
      shifted = case primitive[0]
      when "l"
        ["l", primitive[1] + dx, primitive[2] + dy,
              primitive[3] + dx, primitive[4] + dy]
      when "r"
        ["r", primitive[1] + dx, primitive[2] + dy, primitive[3], primitive[4]]
      when "c"
        ["c", primitive[1] + dx, primitive[2] + dy, primitive[3]]
      when "a"
        ["a", primitive[1] + dx, primitive[2] + dy, primitive[3],
              primitive[4], primitive[5]]
      when "e"
        ["e", primitive[1] + dx, primitive[2] + dy, primitive[3], primitive[4]]
      when "rr"
        ["rr", primitive[1] + dx, primitive[2] + dy,
               primitive[3], primitive[4], primitive[5]]
      when "b"
        ["b", primitive[1] + dx, primitive[2] + dy,
              primitive[3] + dx, primitive[4] + dy,
              primitive[5] + dx, primitive[6] + dy,
              primitive[7] + dx, primitive[8] + dy]
      else
        raise ArgumentError, "unknown primitive type: #{primitive[0]}"
      end
      shifted << style if style
      shifted
    end

    # --- Realistic plan-symbol helpers (rounded, detailed linework) -------

    # Shared restrained bedding, upholstery and seating primitives. Their
    # detailed construction is kept with the other families in symbol_design.
    def self.bed_prims(w, d, pillow_count)
      draft_bed(w, d, pillow_count)
    end

    def self.sofa_prims(w, d, seats, x = 0, y = 0)
      draft_sofa(w, d, seats, x, y)
    end

    def self.set_chair_prims(x, y, facing)
      draft_chair(x, y, facing)
    end

    def self.mirror_prims_x(prims, w)
      prims.map do |p|
        q = case p[0]
        when "l"  then ["l", w - p[1], p[2], w - p[3], p[4]]
        when "r"  then ["r", w - p[1] - p[3], p[2], p[3], p[4]]
        when "c"  then ["c", w - p[1], p[2], p[3]]
        when "e"  then ["e", w - p[1], p[2], p[3], p[4]]
        when "rr" then ["rr", w - p[1] - p[3], p[2], p[3], p[4], p[5]]
        when "b"  then ["b", w - p[1], p[2], w - p[3], p[4], w - p[5], p[6], w - p[7], p[8]]
        when "a"  then ["a", w - p[1], p[2], p[3], 180.0 - p[5], 180.0 - p[4]]
        else p.dup
        end
        q << p[-1] if p[-1].is_a?(String) && !q[-1].is_a?(String)
        q
      end
    end


    # --- Drafting-hand helpers (per the pro-library conventions) ----------

    # A soft quad: a pillow-like four-sided shape, rotated by angle_deg and
    # with each edge bowed outward — the "thrown on, not machined" look
    # real blocks use for pillows and cushions.
    def self.soft_quad(cx, cy, w, h, angle_deg, bow)
      rad = angle_deg * Math::PI / 180.0
      cos = Math.cos(rad)
      sin = Math.sin(rad)
      rot = lambda do |px, py|
        [cx + px * cos - py * sin, cy + px * sin + py * cos]
      end
      hw = w / 2.0
      hh = h / 2.0
      corners = [rot.call(-hw, -hh), rot.call(hw, -hh),
                 rot.call(hw, hh), rot.call(-hw, hh)]
      prims = []
      4.times do |i|
        a = corners[i]
        b = corners[(i + 1) % 4]
        mx = (a[0] + b[0]) / 2.0
        my = (a[1] + b[1]) / 2.0
        # outward normal = edge direction rotated -90 (corners are CCW)
        ex = b[0] - a[0]
        ey = b[1] - a[1]
        len = Math.sqrt(ex * ex + ey * ey)
        nx = ey / len * bow
        ny = -ex / len * bow
        prims << ["b", a[0], a[1], mx + nx, my + ny, mx + nx, my + ny, b[0], b[1]]
      end
      prims
    end

    # Egg-shaped bowl (toilet/bidet): widest at the top (cistern side),
    # tapering to a rounded nose. Returns the closed outline as beziers.
    def self.egg_prims(cx, y_top, y_nose, r_top, r_nose, close_top = true)
      h = y_top - y_nose
      prims = [
        # left flank down to the nose (horizontal tangent at the nose)
        ["b", cx - r_top, y_top, cx - r_top, y_top - h * 0.62,
         cx - r_nose, y_nose, cx, y_nose],
        # nose up the right flank
        ["b", cx, y_nose, cx + r_nose, y_nose,
         cx + r_top, y_top - h * 0.62, cx + r_top, y_top]
      ]
      if close_top
        prims << ["b", cx - r_top, y_top, cx - r_top * 0.55, y_top + h * 0.055,
                  cx + r_top * 0.55, y_top + h * 0.055, cx + r_top, y_top]
      end
      prims
    end

    # Organic tree canopy: a ring of outward-bulging lobes with deliberately
    # uneven radii (fixed pseudo-random factors — deterministic for tests).
    CANOPY_JITTER = [1.0, 0.86, 1.05, 0.92, 1.08, 0.84, 1.0, 0.95,
                     1.07, 0.88, 1.02, 0.9].freeze

    def self.canopy_prims(cx, cy, r, lobes)
      prims = []
      pts = []
      lobes.times do |i|
        ang = 2.0 * Math::PI * i / lobes
        rad = r * CANOPY_JITTER[i % CANOPY_JITTER.length] * 0.82
        pts << [cx + rad * Math.cos(ang), cy + rad * Math.sin(ang)]
      end
      lobes.times do |i|
        a = pts[i]
        b = pts[(i + 1) % lobes]
        mid_ang = 2.0 * Math::PI * (i + 0.5) / lobes
        bulge = r * CANOPY_JITTER[(i + 5) % CANOPY_JITTER.length]
        mx = cx + bulge * Math.cos(mid_ang)
        my = cy + bulge * Math.sin(mid_ang)
        prims << ["b", a[0], a[1], mx, my, mx, my, b[0], b[1]]
      end
      prims
    end


    # Radial-branch tree symbol: forked spokes inside a light canopy circle.
    def self.radial_tree_prims(cx, cy, r)
      prims = [["c", cx, cy, r], ["c", cx, cy, r * 0.055]]
      8.times do |i|
        ang = (i * 45.0 + 11.0) * Math::PI / 180.0
        reach = r * (0.9 + 0.06 * CANOPY_JITTER[i % CANOPY_JITTER.length] - 0.06)
        tip_x = cx + reach * Math.cos(ang)
        tip_y = cy + reach * Math.sin(ang)
        prims << ["l", cx + r * 0.08 * Math.cos(ang), cy + r * 0.08 * Math.sin(ang), tip_x, tip_y]
        # forked twig tips: short branches splitting off partway out,
        # angled forward (not swept back, which reads as arrowheads)
        [-0.5, 0.5].each do |spread|
          base_x = cx + reach * 0.7 * Math.cos(ang)
          base_y = cy + reach * 0.7 * Math.sin(ang)
          out = ang + spread
          prims << ["l", base_x, base_y,
                    base_x + r * 0.24 * Math.cos(out), base_y + r * 0.24 * Math.sin(out)]
        end
      end
      prims
    end

    # Segmented (umbrella) tree: canopy circle with curved ribs to the rim.
    def self.segmented_tree_prims(cx, cy, r)
      prims = [["c", cx, cy, r], ["c", cx, cy, r * 0.06]]
      8.times do |i|
        ang = (i * 45.0 + 22.0) * Math::PI / 180.0
        mid_ang = ang + 0.22
        prims << ["b", cx, cy,
                  cx + r * 0.55 * Math.cos(mid_ang), cy + r * 0.55 * Math.sin(mid_ang),
                  cx + r * 0.55 * Math.cos(mid_ang), cy + r * 0.55 * Math.sin(mid_ang),
                  cx + r * 0.985 * Math.cos(ang), cy + r * 0.985 * Math.sin(ang)]
      end
      prims
    end

    # Palm in plan: a whorl of lens-shaped fronds radiating from the trunk.
    def self.palm_prims(cx, cy, r, fronds)
      prims = [["c", cx, cy, r * 0.07]]
      fronds.times do |i|
        ang = 2.0 * Math::PI * i / fronds + 0.17
        reach = r * (0.86 + 0.13 * (CANOPY_JITTER[i % CANOPY_JITTER.length] - 0.84))
        tip_x = cx + reach * Math.cos(ang)
        tip_y = cy + reach * Math.sin(ang)
        mid_x = cx + reach * 0.5 * Math.cos(ang)
        mid_y = cy + reach * 0.5 * Math.sin(ang)
        off = reach * 0.13
        nx = -Math.sin(ang) * off
        ny = Math.cos(ang) * off
        prims << ["b", cx, cy, mid_x + nx, mid_y + ny, mid_x + nx, mid_y + ny, tip_x, tip_y]
        prims << ["b", tip_x, tip_y, mid_x - nx, mid_y - ny, mid_x - nx, mid_y - ny, cx, cy]
      end
      prims
    end

    # Car body shell: continuous bezier outline — bowed flanks, round nose
    # (drawn at the top, cars face +Y), squarer tail. w x d footprint.
    # Cars in plan are rounded rectangles, not tapered hulls: near-parallel
    # sides, tight filleted tail corners, a wide flat-domed nose.
    def self.car_shell_prims(w, d)
      tail = d * 0.045
      [
        ["l", w * 0.10, 0, w * 0.90, 0],
        ["b", w * 0.90, 0, w * 0.985, 0, w, d * 0.015, w, tail],
        ["l", w, tail, w, d * 0.79],
        ["b", w, d * 0.79, w, d * 0.965, w * 0.80, d, w * 0.58, d],
        ["l", w * 0.58, d, w * 0.42, d],
        ["b", w * 0.42, d, w * 0.20, d, 0, d * 0.965, 0, d * 0.79],
        ["l", 0, d * 0.79, 0, tail],
        ["b", 0, tail, 0, d * 0.015, w * 0.015, 0, w * 0.10, 0]
      ]
    end

    # Wing mirrors as small stubs straddling the body edge at the A-pillar.
    def self.car_mirrors_prims(w, y)
      [
        ["e", w * 0.034, y, w * 0.030, w * 0.015],
        ["e", w * 0.966, y, w * 0.030, w * 0.015]
      ]
    end

    # Shared plan-view car detailing: tail light bar, hood/roof spine and
    # side handle ticks. All coordinates stay inside the w x d footprint.
    def self.car_detail_prims(w, d)
      cx = w / 2.0
      [
        ["l", w * 0.15, d * 0.04, w * 0.85, d * 0.04],
        ["l", cx, d * 0.70, cx, d * 0.96],
        ["l", w * 0.02, d * 0.55, w * 0.06, d * 0.55],
        ["l", w * 0.94, d * 0.55, w * 0.98, d * 0.55]
      ]
    end

    # Gas-burner grate: concentric rings plus four finger lines at 45 deg.
    def self.burner_prims(cx, cy, r)
      f_in = r * 0.5
      f_out = r * 1.12
      diag = 0.7071
      prims = [["c", cx, cy, r], ["c", cx, cy, r * 0.42]]
      [[diag, diag], [-diag, diag], [-diag, -diag], [diag, -diag]].each do |dx, dy|
        prims << ["l", cx + dx * f_in, cy + dy * f_in,
                  cx + dx * f_out, cy + dy * f_out]
      end
      prims
    end

    def self.nightstand_primitives(x, y)
      draft_nightstand(x, y)
    end

    def self.with_nightstands(block)
      sleep_w = block["w"]
      sleep_d = block["d"]
      bed_x = NIGHTSTAND_WIDTH + NIGHTSTAND_GAP
      stand_y = sleep_d - NIGHTSTAND_DEPTH
      right_x = bed_x + sleep_w + NIGHTSTAND_GAP
      shifted = block["prims"].map { |primitive| translate_primitive(primitive, bed_x, 0) }
      tags = (block["tags"] + ["nightstand", "bedside table", "bedroom set", "complete set", "room preset"]).uniq

      block.merge(
        "name" => "#{block['name']} + Nightstands",
        "w" => sleep_w + (NIGHTSTAND_WIDTH + NIGHTSTAND_GAP) * 2,
        "sleep_w" => sleep_w,
        "sleep_d" => sleep_d,
        "nightstand_count" => 2,
        "preset" => true,
        "set_items" => BED_SET_ITEMS.fetch(block["id"]),
        "prims" => nightstand_primitives(0, stand_y) + shifted +
                   nightstand_primitives(right_x, stand_y),
        "tags" => tags
      )
    end

    BUNDLED_SET_ITEMS = {
      "dining_2" => { "dining_table" => 1, "dining_chair" => 2, "seats" => 2 },
      "dining_4" => { "dining_table" => 1, "dining_chair" => 4, "seats" => 4 },
      "dining_6" => { "dining_table" => 1, "dining_chair" => 6, "seats" => 6 },
      "dining_8" => { "dining_table" => 1, "dining_chair" => 8, "seats" => 8 },
      "dining_round" => { "dining_table" => 1, "dining_chair" => 4, "seats" => 4 },
      "dining_round_6" => { "dining_table" => 1, "dining_chair" => 6, "seats" => 6 },
      "conference_6" => { "conference_table" => 1, "chair" => 6, "seats" => 6 },
      "workstation_pair" => { "desk" => 4, "task_chair" => 4, "monitor" => 4, "seats" => 4 },
      "piano_upright" => { "piano" => 1, "piano_bench" => 1 },
      "piano_grand" => { "piano" => 1, "piano_bench" => 1 },
      "dressing_table" => { "dressing_table" => 1, "stool" => 1 },
      "sun_lounger_pair" => { "sun_lounger" => 2, "side_table" => 1 },
      "banquet_round_8" => { "banquet_table" => 1, "chair" => 8, "seats" => 8 },
      "banquet_round_10" => { "banquet_table" => 1, "chair" => 10, "seats" => 10 },
      "banquet_rect_6" => { "banquet_table" => 1, "chair" => 6, "seats" => 6 },
      "banquet_rect_8" => { "banquet_table" => 1, "chair" => 8, "seats" => 8 },
      "kitchen_linear_2400" => { "worktop_run" => 1, "sink" => 1, "fridge" => 1, "hob" => 1, "dishwasher" => 1 },
      "kitchen_linear_3000" => { "worktop_run" => 1, "sink" => 1, "fridge" => 1, "hob" => 1, "dishwasher" => 1 },
      "kitchen_linear_4200" => { "worktop_run" => 1, "sink" => 1, "fridge" => 1, "hob" => 1, "dishwasher" => 1, "tall_unit" => 1 },
      "kitchen_l_3000" => { "worktop_run" => 2, "sink" => 1, "fridge" => 1, "hob" => 1, "dishwasher" => 1, "tall_unit" => 1 },
      "kitchen_u_3000" => { "worktop_run" => 3, "sink" => 1, "fridge" => 1, "hob" => 1, "dishwasher" => 1, "tall_unit" => 1 },
      "kitchen_galley_3000" => { "worktop_run" => 2, "sink" => 1, "fridge" => 1, "hob" => 1, "dishwasher" => 1, "tall_unit" => 1 },
      "outdoor_dining_6" => { "outdoor_table" => 1, "chair" => 6, "seats" => 6 },
      "meeting_round_4" => { "meeting_table" => 1, "chair" => 4, "seats" => 4 },
      "booth_4" => { "table" => 1, "booth_bench" => 2, "seats" => 4 },
      "dining_bench_6" => { "dining_table" => 1, "bench" => 2, "seats" => 6 },
      "dining_bench_chairs_6" => { "dining_table" => 1, "bench" => 1, "dining_chair" => 3, "seats" => 6 },
      "bar_counter_4" => { "bar_counter" => 1, "bar_stool" => 4, "seats" => 4 },
      "bath_linear_3000" => { "basin" => 1, "toilet" => 1, "shower" => 1, "door" => 1 },
      "bath_square_2000" => { "basin" => 1, "toilet" => 1, "shower" => 1, "door" => 1 },
      "pool_equipment_pad" => { "pool_pump" => 1, "filter" => 1, "heater" => 1, "chlorinator" => 1 }
    }.freeze

    def self.with_preset_metadata(block, set_items)
      tags = (block["tags"] + ["complete set", "room preset"]).uniq
      block.merge("preset" => true, "set_items" => set_items, "tags" => tags)
    end

    def self.living_rug_primitives(x, y, w, d)
      [["r", x, y, w, d, "thin"], ["r", x + 70, y + 70, w - 140, d - 140, "thin"]]
    end

    def self.living_sofa_primitives(x, y, w, d, seats, back_at_top = true)
      prims = draft_sofa(w, d, seats)
      prims = draft_turn(prims, w, d, 2) unless back_at_top
      prims.map { |p| translate_primitive(p, x, y) }
    end

    def self.living_sofa_vertical_primitives(x, y, w, d, seats, back_at_right = true)
      prims = draft_turn(draft_sofa(d, w, seats), d, w, back_at_right ? 3 : 1)
      prims.map { |p| translate_primitive(p, x, y) }
    end

    # An armchair in a w x d box. Turned chairs keep the box centre, so a
    # chair beside the coffee table faces into the conversation.
    def self.living_chair_primitives(x, y, w = 800, d = 850, facing = "down")
      turns = { "down" => 0, "right" => 1, "up" => 2, "left" => 3 }.fetch(facing)
      prims = draft_turn(draft_sofa(w, d, 1), w, d, turns)
      return moved(prims, x, y) if turns.even?
      moved(prims, x + w / 2.0 - d / 2.0, y + d / 2.0 - w / 2.0)
    end

    def self.living_coffee_table_primitives(x, y, w, d)
      draft_table(x, y, w, d, 40)
    end

    def self.living_throw_pillow(cx, cy, w, d, angle)
      soft_quad(cx, cy, w, d, angle, 35).map { |curve| curve + ["normal"] }
    end

    def self.living_lounge_sofa_primitives(x, y, w, d, seats, vertical = false)
      length, depth = vertical ? [d, w] : [w, d]
      style = { "back" => "tight", "cushions" => seats == 2 ? "bench" : "split" }
      prims = draft_sofa(length, depth, seats, 0, 0, style)
      prims.concat(living_throw_pillow(395, 350, 230, 255, -20))
      prims.concat(living_throw_pillow(700, 460, 220, 250, 24))
      prims.concat(living_throw_pillow(length - 430, 400, 300, 340, 28)) if vertical
      prims = draft_turn(prims, length, depth, 1) if vertical
      moved(prims, x, y)
    end

    def self.living_tub_chair_primitives(x, y, w, d)
      shell = soft_box(0, 0, w, d, w / 2.0, %w[bl br])
      seat = soft_box(85, 100, w - 170, d - 140, (w - 170) / 2.0, %w[bl br])
      moved(shell + seat + living_throw_pillow(w * 0.37, d * 0.47, 240, 280, 26), x, y)
    end

    def self.living_lamp_table_primitives(x, y, w, d)
      moved(draft_nightstand_sized(w, d), x, y)
    end

    def self.living_side_table_primitives(cx, cy, radius = 200)
      [["c", cx, cy, radius, "normal"], ["c", cx, cy, radius * 0.35, "thin"]]
    end

    def self.living_ottoman_primitives(x, y, w, d)
      moved(draft_ottoman(w, d), x, y)
    end

    def self.living_tv_primitives(x, y, w, d, diagonal = DEFAULT_TV_DIAGONAL)
      screen = tv_screen_width(diagonal, w)
      inset = (w - screen) / 2.0
      p = [pen_rect(x, y, w, d)]
      p << pen_rect(x + 25, y + 25, w - 50, d - 50, "thin") if inset > 25
      p << pen_rect(x + inset, y + d * 0.35, screen, 45)
    end

    def self.living_fireplace_primitives(x, y, w, d)
      fx1 = x + w * 0.25
      fx2 = x + w * 0.75
      fy = y + d * 0.55
      [["l", x, y, fx1, y, "normal"], ["l", fx2, y, x + w, y, "normal"],
       ["l", x, y, x, y + d, "normal"], ["l", x, y + d, x + w, y + d, "normal"],
       ["l", x + w, y + d, x + w, y, "normal"],
       ["l", fx1, y, fx1, fy, "normal"], ["l", fx1, fy, fx2, fy, "normal"], ["l", fx2, fy, fx2, y, "normal"],
       ["r", x + 100, y - 250, w - 200, 250, "normal"]]
    end

    def self.living_sectional_primitives(x, y, w, d)
      sectional_chaise_left_prims(w, d).map { |p| translate_primitive(p, x, y) }
    end

    def self.living_corner_sofa_primitives(x, y, w, d, top_seats = 3, left_seats = 2)
      draft_corner_sofa(w, d, top_seats, left_seats).map { |p| translate_primitive(p, x, y) }
    end

    def self.living_set_block(id, label, w, d, set_items, prims = [])
      {
        "id" => id,
        "name" => "Living Room Set — #{label}",
        "cat" => "living",
        "w" => w,
        "d" => d,
        "preset" => true,
        "set_items" => set_items,
        "prims" => prims,
        "tags" => ["living room set", "complete set", "room preset", "furniture layout", "living"]
      }
    end

    LIVING_SET_VARIANTS = [
      living_set_block(
        "living_set_compact_loveseat", "Compact Loveseat", 2600, 3000,
        { "sofa" => 1, "seats" => 2, "coffee_table" => 1, "rug" => 1, "side_table" => 2 },
        living_rug_primitives(350, 650, 1900, 1300) +
          living_sofa_primitives(550, 2100, 1500, 800, 2) +
          living_coffee_table_primitives(750, 1100, 1100, 550) +
          living_side_table_primitives(300, 2450, 200) +
          living_side_table_primitives(2300, 2450, 200)
      ),
      living_set_block(
        "living_set_family", "Family Sofa + Two Chairs", 4400, 3600,
        { "sofa" => 1, "chair" => 2, "seats" => 5, "coffee_table" => 1, "rug" => 1, "side_table" => 2 },
        living_rug_primitives(700, 650, 3000, 2000) +
          living_sofa_primitives(1000, 2650, 2400, 850, 3) +
          living_chair_primitives(150, 700) + living_chair_primitives(3450, 700) +
          living_coffee_table_primitives(1550, 1350, 1300, 650) +
          living_side_table_primitives(650, 3000, 200) +
          living_side_table_primitives(3750, 3000, 200)
      ),
      living_set_block(
        "living_set_two_sofas", "Two-Sofa Conversation", 4000, 4000,
        { "sofa" => 2, "seats" => 6, "coffee_table" => 1, "rug" => 1, "side_table" => 2 },
        living_rug_primitives(700, 950, 2600, 2100) +
          living_sofa_primitives(800, 3050, 2400, 850, 3) +
          living_sofa_primitives(800, 100, 2400, 850, 3, false) +
          living_coffee_table_primitives(1250, 1650, 1500, 700) +
          living_side_table_primitives(450, 2000, 200) +
          living_side_table_primitives(3550, 2000, 200)
      ),
      living_set_block(
        "living_set_sectional", "Sectional + Ottoman", 4200, 3600,
        { "sofa" => 1, "seats" => 5, "coffee_table" => 1, "rug" => 1, "ottoman" => 1, "side_table" => 1 },
        living_rug_primitives(900, 300, 2800, 1850) +
          living_sectional_primitives(250, 1550, 3000, 1850) +
          living_coffee_table_primitives(1500, 1150, 1400, 700) +
          living_ottoman_primitives(3150, 3050, 650, 500) +
          living_side_table_primitives(800, 250, 200)
      ),
      living_set_block(
        "living_set_tv_lounge", "TV Lounge", 4200, 3700,
        { "sofa" => 1, "chair" => 2, "seats" => 5, "coffee_table" => 1, "rug" => 1, "tv_unit" => 1 },
        living_tv_primitives(1000, 100, 2200, 220) +
          living_rug_primitives(700, 700, 2800, 2100) +
          living_sofa_primitives(900, 2750, 2400, 850, 3) +
          living_chair_primitives(100, 1300) + living_chair_primitives(3300, 1300) +
          living_coffee_table_primitives(1450, 1450, 1300, 650)
      ),
      living_set_block(
        "living_set_fireplace", "Fireplace Lounge", 4400, 4400,
        { "sofa" => 1, "chair" => 2, "seats" => 5, "coffee_table" => 1, "rug" => 1, "fireplace" => 1 },
        living_fireplace_primitives(1300, 4100, 1800, 300) +
          living_rug_primitives(700, 600, 3000, 2500) +
          living_sofa_primitives(1000, 2700, 2400, 850, 3) +
          living_chair_primitives(150, 750) + living_chair_primitives(3450, 750) +
          living_coffee_table_primitives(1550, 1450, 1300, 650)
      ),
      living_set_block(
        "living_set_formal", "Formal Conversation", 4800, 4400,
        { "sofa" => 2, "chair" => 2, "seats" => 8, "coffee_table" => 1, "rug" => 1, "side_table" => 4 },
        living_rug_primitives(700, 700, 3400, 3000) +
          living_sofa_primitives(1200, 3450, 2400, 850, 3) +
          living_sofa_primitives(1200, 150, 2400, 850, 3, false) +
          living_chair_primitives(100, 1800) + living_chair_primitives(3900, 1800) +
          living_coffee_table_primitives(1650, 1850, 1500, 700) +
          living_side_table_primitives(800, 800, 180) + living_side_table_primitives(4000, 800, 180) +
          living_side_table_primitives(800, 3600, 180) + living_side_table_primitives(4000, 3600, 180)
      ),
      living_set_block(
        "living_set_u_shaped", "U-Shaped Grand Lounge", 5400, 4600,
        { "sofa" => 3, "seats" => 9, "coffee_table" => 1, "rug" => 1, "ottoman" => 2 },
        living_rug_primitives(1000, 700, 3400, 3000) +
          living_sofa_primitives(1500, 3650, 2400, 850, 3) +
          living_sofa_vertical_primitives(300, 1100, 850, 2500, 3, false) +
          living_sofa_vertical_primitives(4250, 1100, 850, 2500, 3) +
          living_coffee_table_primitives(1950, 1850, 1500, 800) +
          living_ottoman_primitives(1500, 500, 700, 500) +
          living_ottoman_primitives(3200, 500, 700, 500)
      ),
      living_set_block(
        "living_set_corner_280", "280 Corner Sofa + Table", 2800, 2800,
        { "sofa" => 1, "seats" => 5, "coffee_table" => 1, "rug" => 1 },
        living_rug_primitives(750, 150, 1900, 1550) +
          living_corner_sofa_primitives(0, 0, 2800, 2800) +
          living_coffee_table_primitives(1250, 650, 1200, 600)
      ),
      living_set_block(
        "living_set_sofa_loveseat", "Sofa, Loveseat + Two Armchairs", 3000, 4250,
        { "sofa" => 2, "chair" => 2, "seats" => 7, "coffee_table" => 1, "side_table" => 2 }
      )
    ].freeze

    BLOCK_TAGS = {
      "bed_single" => ["bed", "uk single", "metric single", "900 x 1900", "mattress footprint", "sleeping", "bedroom"],
      "bed_twin_us" => ["bed", "us twin", "965 x 1905", "mattress footprint", "sleeping", "bedroom"],
      "bed_single_eu" => ["bed", "eu single", "european single", "900 x 2000", "mattress footprint", "sleeping", "bedroom"],
      "bed_queen" => ["bed", "queen", "king", "super king", "cal king", "california king", "double", "full", "single", "twin", "twin xl", "uk single", "eu single", "us queen", "us king", "mattress footprint", "sleeping", "bedroom"],
      "bed_king" => ["bed", "king", "us king", "eastern king", "mattress footprint", "sleeping", "bedroom"],
      "bed_bunk" => ["bed", "bunk", "loft", "nominal sleeping footprint", "sleeping", "bedroom"],
      "sofa_2" => ["sofa", "couch", "loveseat", "seating", "living"],
      "sofa_3" => ["sofa", "couch", "seating", "living"],
      "sofa_l" => ["sectional", "sofa", "couch", "left chaise", "corner", "living"],
      "armchair" => ["armchair", "lounge chair", "seating", "living"],
      "chair" => ["chair", "seat", "seating", "living"],
      "dining_4" => ["dining set", "dining table", "table", "four chairs", "dining"],
      "dining_6" => ["dining set", "dining table", "table", "six chairs", "dining"],
      "dining_round" => ["dining set", "dining table", "round table", "four chairs", "dining"],
      "dining_chair" => ["dining chair", "chair", "seat", "standalone", "dining"],
      "dining_table_oval" => ["dining table", "oval table", "table only", "standalone", "dining"],
      "toilet" => ["toilet", "wc", "water closet", "close-coupled", "tank", "bathroom"],
      "shower" => ["shower", "square", "bathroom"],
      "bathtub" => ["bathtub", "bath", "tub", "built-in", "alcove", "bathroom"],
      "vanity" => ["vanity", "basin", "sink", "cabinet", "bathroom"],
      "sink_double" => ["kitchen sink", "sink", "basin", "double", "kitchen"],
      "cooktop" => ["cooktop", "hob", "stove", "appliance", "kitchen"],
      "fridge" => ["fridge", "refrigerator", "appliance", "kitchen"],
      "washer" => ["washer", "washing machine", "front-load washer", "laundry", "appliance"],
      "plant" => ["plant", "greenery", "landscape", "decor"],
      "tv_unit" => ["tv", "television", "media console", "entertainment", "living"],
      "nightstand" => ["nightstand", "bedside table", "storage", "bedroom"],
      "car" => ["car", "sedan", "passenger car", "family car", "automobile", "vehicle", "parking"],
      "desk" => ["desk", "work table", "workstation", "office"],
      "task_chair" => ["task chair", "office chair", "desk chair", "workstation"],
      "conference_6" => ["conference table", "meeting table", "six chairs", "office"],
      "coffee_table" => ["coffee table", "cocktail table", "living"],
      "kitchen_island" => ["kitchen island", "island", "counter", "cabinet"],
      "range_oven" => ["range", "oven", "stove", "cooker", "appliance", "kitchen"],
      "dishwasher" => ["dishwasher", "appliance", "kitchen"],
      "shower_rect" => ["shower", "rectangular", "bathroom"],
      "bed_double" => ["bed", "double", "full", "mattress footprint", "sleeping", "bedroom"],
      "bed_cal_king" => ["bed", "california king", "cal king", "mattress footprint", "sleeping", "bedroom"],
      "crib" => ["crib", "full-size crib", "711 x 1330 interior", "cot", "baby bed", "nursery", "kids"],
      "daybed" => ["daybed", "bed", "sofa bed", "guest bed", "bedroom"],
      "murphy_bed" => ["murphy bed", "wall bed", "fold-down bed", "bedroom"],
      "trundle_bed" => ["trundle bed", "pull-out bed", "guest bed", "kids", "bedroom"],
      "closet_walk_in_l" => ["closet", "walk-in closet", "wardrobe", "shelving", "l-shape"],
      "closet_walk_in_u" => ["closet", "walk-in closet", "wardrobe", "shelving", "u-shape"],
      "closet_linen" => ["closet", "linen closet", "storage closet", "shelving", "wardrobe"],
      "changing_table" => ["changing table", "baby", "nursery", "kids", "bedroom"],
      "table_lamp" => ["table lamp", "bedside lamp", "lighting", "light", "bedroom"],
      "sofa_4" => ["sofa", "couch", "four seat", "seating", "living"],
      "sectional_right" => ["sectional", "sofa", "couch", "right chaise", "corner", "living"],
      "sectional_u" => ["sectional", "sofa", "couch", "u-shape", "living"],
      "chaise" => ["chaise", "chaise lounge", "day lounge", "seating", "living"],
      "sofa_bed" => ["sofa bed", "sleeper sofa", "pull-out couch", "guest bed", "living"],
      "recliner" => ["recliner", "lounge chair", "armchair", "seating", "living"],
      "ottoman" => ["ottoman", "footstool", "pouf", "seating", "living"],
      "bench" => ["bench", "seat", "entry bench", "living"],
      "coffee_table_round" => ["coffee table", "round table", "cocktail table", "living"],
      "side_table" => ["side table", "end table", "occasional table", "living"],
      "console_table" => ["console table", "hall table", "entry table", "living"],
      "floor_lamp" => ["floor lamp", "standing lamp", "lighting", "light", "living"],
      "rug_rect" => ["rug", "area rug", "carpet", "rectangular", "living"],
      "fireplace" => ["fireplace", "hearth", "chimney", "living"],
      "dining_2" => ["dining set", "dining table", "table", "two chairs", "dining"],
      "dining_8" => ["dining set", "dining table", "table", "eight chairs", "dining"],
      "dining_round_6" => ["dining set", "dining table", "round table", "six chairs", "dining"],
      "bar_stool" => ["bar stool", "counter stool", "round stool", "dining"],
      "counter_stool" => ["counter stool", "bar stool", "stool with back", "dining"],
      "desk_l" => ["desk", "l-shape desk", "corner desk", "workstation", "office"],
      "workstation_pair" => ["workstation", "workstation cluster", "four seats", "paired desks", "office desk", "benching", "office"],
      "filing_cabinet" => ["filing cabinet", "file cabinet", "office storage", "drawers"],
      "reception_desk" => ["reception desk", "front desk", "counter", "office"],
      "office_printer" => ["printer", "copier", "photocopier", "office equipment"],
      "toilet_wall" => ["toilet", "wc", "wall-hung", "wall mounted", "bathroom"],
      "toilet_squat" => ["toilet", "wc", "squat toilet", "floor toilet", "bathroom"],
      "bidet" => ["bidet", "bathroom fixture", "washlet", "bathroom"],
      "urinal" => ["urinal", "wc", "bathroom fixture", "bathroom"],
      "shower_quadrant" => ["shower", "quadrant", "corner shower", "curved", "bathroom"],
      "shower_walk_in" => ["shower", "walk-in shower", "open shower", "glass screen", "bathroom"],
      "tub_shower_combo" => ["bathtub", "shower", "tub shower", "combo", "bathroom"],
      "bathtub_freestanding" => ["bathtub", "bath", "freestanding tub", "oval tub", "bathroom"],
      "bathtub_corner" => ["bathtub", "bath", "corner tub", "bathroom"],
      "bathtub_drop_in" => ["bathtub", "bath", "drop-in tub", "deck tub", "bathroom"],
      "bathtub_spa" => ["bathtub", "spa tub", "whirlpool", "jacuzzi", "jets", "bathroom"],
      "vanity_double" => ["vanity", "double vanity", "two sinks", "cabinet", "bathroom"],
      "basin_pedestal" => ["basin", "sink", "pedestal basin", "lavatory", "bathroom"],
      "basin_wall" => ["basin", "sink", "wall-mounted basin", "lavatory", "bathroom"],
      "basin_double" => ["basin", "double basin", "two sinks", "wall basin", "bathroom"],
      "sink_single" => ["kitchen sink", "single sink", "basin", "kitchen"],
      "dryer" => ["dryer", "tumble dryer", "laundry", "appliance"],
      "washer_dryer_stack" => ["stacked washer dryer", "laundry tower", "washer", "dryer", "appliance"],
      "microwave" => ["microwave", "microwave oven", "appliance", "kitchen"],
      "cabinet_corner" => ["corner cabinet", "base cabinet", "counter", "casework", "kitchen"],
      "freezer" => ["freezer", "chest freezer", "appliance", "kitchen"],
      "sink_utility" => ["utility sink", "laundry sink", "wash tub", "laundry"],
      "bed_twin_xl" => ["bed", "us twin xl", "twin xl", "965 x 2030", "mattress footprint", "single bed", "bedroom"],
      "bed_toddler" => ["bed", "toddler bed", "child bed", "nominal sleeping footprint", "kids", "nursery"],
      "bed_loft" => ["loft bed", "high sleeper", "bunk", "desk bed", "kids", "bedroom"],
      "dresser" => ["dresser", "chest of drawers", "bureau", "storage", "bedroom"],
      "closet_open_deep_500" => ["closet", "wardrobe", "open module", "500 wide", "580 deep", "clothes rail", "storage"],
      "closet_hinged_deep_1000" => ["closet", "wardrobe", "hinged doors", "1000 wide", "580 deep", "door swing", "storage"],
      "closet_shallow_750" => ["closet", "wardrobe", "shallow module", "750 wide", "350 deep", "storage"],
      "wardrobe_shallow_2000" => ["wardrobe", "shallow wardrobe", "slim wardrobe", "35 cm wardrobe", "44 cm deep", "ikea pax 35", "pax 35 sliding doors", "sliding doors", "closet", "storage", "bedroom"],
      "closet_drawer_module_750" => ["closet", "wardrobe", "drawer module", "750 wide", "580 deep", "storage"],
      "closet_walk_in_parallel" => ["closet", "parallel walk-in closet", "dressing bench", "wardrobe", "580 deep", "storage"],
      "closet_island" => ["closet island", "wardrobe island", "drawers", "walk-in closet", "storage"],
      "shoe_rack" => ["shoe rack", "shoe storage", "closet", "shelving", "wardrobe"],
      "toilet_round" => ["toilet", "wc", "round-front", "compact toilet", "bathroom"],
      "toilet_accessible" => ["accessible wc", "ada toilet", "1525 x 1420 clearance", "430 centerline", "wheelchair", "grab bars"],
      "accessible_clear_floor" => ["accessible", "clear floor space", "760 x 1220", "wheelchair", "ada"],
      "accessible_turning_circle" => ["accessible", "turning circle", "1525 diameter", "wheelchair", "ada"],
      "shower_accessible_transfer" => ["accessible shower", "transfer shower", "915 x 915", "wheelchair", "ada"],
      "shower_accessible_roll_in" => ["accessible shower", "standard roll-in shower", "1525 x 760", "wheelchair", "ada"],
      "bathtub_accessible_clearance" => ["accessible bathtub", "tub clearance", "wheelchair", "ada", "bathroom"],
      "lavatory_accessible" => ["accessible lavatory", "accessible sink", "clear floor space", "wheelchair", "ada"],
      "shower_neo_angle" => ["shower", "neo-angle shower", "corner shower", "glass enclosure", "bathroom"],
      "bathtub_clawfoot" => ["bathtub", "clawfoot tub", "freestanding tub", "bath", "bathroom"],
      "bathtub_soaking" => ["bathtub", "soaking tub", "round tub", "deep bath", "bathroom"],
      "fridge_side_by_side" => ["fridge", "refrigerator", "side-by-side", "double door", "kitchen"],
      "wall_oven" => ["wall oven", "built-in oven", "appliance", "kitchen"],
      "cabinet_wall_600" => ["wall cabinet", "upper cabinet", "overhead cabinet", "600 wide", "kitchen"],
      "cabinet_drawer_base_600" => ["drawer base", "base cabinet", "600 wide", "casework", "kitchen"],
      "cabinet_sink_base_600" => ["sink base", "base cabinet", "600 wide", "casework", "kitchen"],
      "cabinet_tall_appliance_600" => ["tall appliance cabinet", "oven cabinet", "600 wide", "casework", "kitchen"],
      "dishwasher_compact_457" => ["dishwasher", "compact dishwasher", "18 inch dishwasher", "457 wide", "appliance", "kitchen"],
      "beverage_cooler_600" => ["beverage cooler", "wine fridge", "undercounter refrigerator", "appliance", "kitchen"],
      "kitchen_peninsula" => ["kitchen peninsula", "peninsula", "counter", "base cabinet", "seating overhang", "kitchen"],
      "range_hood" => ["range hood", "extractor hood", "vent hood", "kitchen"],
      "washer_top_load" => ["washer", "top-load washer", "washing machine", "laundry", "appliance"],
      "ironing_board" => ["ironing board", "laundry", "utility", "folding board"],
      "door_bifold" => ["door", "bifold door", "folding door", "closet door", "opening"],
      "door_barn" => ["door", "barn door", "sliding door", "surface sliding", "opening"],
      "window_casement" => ["window", "casement window", "swing window", "opening", "glazing"],
      "window_slider" => ["window", "sliding window", "slider window", "opening", "glazing"],
      "window_fixed" => ["window", "fixed window", "picture window", "non-operable", "opening", "glazing"],
      "window_double_hung" => ["window", "double-hung window", "sash window", "opening", "glazing"],
      "window_awning" => ["window", "awning window", "projecting window", "operating envelope", "opening", "glazing"],
      "door_pivot" => ["door", "pivot door", "offset pivot", "swing", "opening"],
      "door_french_glazed" => ["door", "french door", "double door", "glazed", "swing", "opening"],
      "dressing_table" => ["dressing table", "vanity table", "makeup table", "mirror", "stool", "bedroom"],
      "piano_upright" => ["piano", "upright piano", "keyboard", "piano bench", "music", "living"],
      "piano_grand" => ["piano", "grand piano", "baby grand", "piano bench", "music", "living"],
      "rug_round" => ["rug", "round rug", "circular rug", "carpet", "living"],
      "sideboard" => ["sideboard", "buffet", "credenza", "server", "storage", "casework", "dining"],
      "water_heater" => ["water heater", "hot water cylinder", "boiler", "tank", "utility", "laundry"],
      "wall" => ["wall", "draw wall", "100 mm wall", "150 mm wall", "200 mm wall", "partition", "masonry wall", "cavity wall", "stud wall", "room outline"],
      "stair_straight" => ["stair", "stairs", "staircase", "straight stair", "flight", "circulation", "opening"],
      "stair_l" => ["stair", "stairs", "staircase", "l-shaped stair", "quarter landing", "landing", "circulation", "opening"],
      "stair_u" => ["stair", "stairs", "staircase", "u-shaped stair", "dog-leg stair", "switchback stair", "half landing", "landing", "circulation", "opening"],
      "stair_spiral" => ["stair", "stairs", "staircase", "spiral stair", "helical stair", "circulation", "opening"],
      "garage_door_2400" => ["door", "garage door", "overhead door", "sectional door", "single garage", "opening"],
      "garage_door_4800" => ["door", "garage door", "overhead door", "sectional door", "double garage", "opening"],
      "ac_condenser" => ["ac condenser", "air conditioner", "condensing unit", "heat pump", "hvac", "outdoor unit", "site"],
      "ac_wall_split" => ["air conditioner", "ac", "split ac", "wall split", "wall-mounted ac", "indoor unit", "hvac", "site"],
      "ac_cassette_4way" => ["air conditioner", "ac", "cassette", "4-way cassette", "ceiling cassette", "indoor unit", "hvac", "site"],
      "ac_cassette_4way_mini" => ["air conditioner", "ac", "cassette", "mini 4-way cassette", "ceiling cassette", "indoor unit", "hvac", "site"],
      "ac_cassette_1way" => ["air conditioner", "ac", "cassette", "1-way cassette", "one-way cassette", "ceiling cassette", "indoor unit", "hvac", "site"],
      "hot_tub" => ["hot tub", "spa", "jacuzzi", "whirlpool", "outdoor", "site"],
      "patio_umbrella" => ["patio umbrella", "parasol", "sunshade", "outdoor", "garden", "site"],
      "wheelie_bin" => ["wheelie bin", "trash can", "garbage bin", "recycling bin", "refuse", "outdoor", "site"],
      "pool_table" => ["pool table", "billiards", "snooker", "games room", "recreation", "living"],
      "table_tennis" => ["table tennis", "ping pong", "games room", "recreation", "living"],
      "treadmill" => ["treadmill", "gym", "home gym", "fitness", "exercise", "recreation", "living"],
      "sun_lounger" => ["sun lounger", "pool lounger", "lounge chair", "pool chair", "chaise", "sunbed", "outdoor", "pool", "site"],
      "sun_lounger_pair" => ["sun lounger", "pool lounger", "lounge chair", "pool chair", "sunbed", "side table", "outdoor", "pool", "site"],
      "banquet_round_8" => ["banquet", "banquet table", "event", "wedding", "round table", "60 inch", "eight chairs", "dining"],
      "banquet_round_10" => ["banquet", "banquet table", "event", "wedding", "round table", "72 inch", "ten chairs", "dining"],
      "banquet_rect_6" => ["banquet", "banquet table", "event", "trestle table", "6 ft", "six chairs", "dining"],
      "banquet_rect_8" => ["banquet", "banquet table", "event", "trestle table", "8 ft", "eight chairs", "dining"],
      "cocktail_table" => ["cocktail table", "highboy", "high top", "standing table", "bar table", "event", "dining"],
      "pool_rect" => ["swimming pool", "pool", "rectangular pool", "outdoor", "site"],
      "pool_lap" => ["swimming pool", "pool", "lap pool", "outdoor", "site"],
      "pool_plunge" => ["swimming pool", "pool", "plunge pool", "outdoor", "site"],
      "pool_kidney" => ["swimming pool", "pool", "kidney pool", "freeform pool", "outdoor", "site"],
      "garden_bed_linear" => ["garden", "garden bed", "linear garden", "planting bed", "planter", "raised bed", "flower bed", "border", "hedge", "shrubs", "grasses", "landscaping", "vegetation", "outdoor", "site"],
      "kitchen_linear_2400" => ["kitchen", "linear kitchen", "single wall kitchen", "kitchen set", "compact kitchen", "sink", "hob", "fridge"],
      "kitchen_linear_3000" => ["kitchen", "linear kitchen", "single wall kitchen", "kitchen set", "sink", "hob", "fridge", "dishwasher"],
      "kitchen_linear_4200" => ["kitchen", "linear kitchen", "single wall kitchen", "kitchen set", "oven tower", "sink", "hob", "fridge"],
      "kitchen_l_3000" => ["kitchen", "l-shaped kitchen", "corner kitchen", "kitchen set", "sink", "hob", "fridge", "dishwasher"],
      "kitchen_u_3000" => ["kitchen", "u-shaped kitchen", "horseshoe kitchen", "kitchen set", "sink", "hob", "fridge", "pantry"],
      "kitchen_galley_3000" => ["kitchen", "galley kitchen", "parallel kitchen", "corridor kitchen", "kitchen set", "sink", "hob", "fridge"],
      "boiler" => ["boiler", "combi boiler", "heating", "utility", "services"],
      "furnace" => ["furnace", "air handler", "hvac", "heating", "utility", "services"],
      "towel_radiator" => ["towel radiator", "towel rail", "heated towel rail", "radiator", "heating", "bathroom"],
      "lift" => ["lift", "elevator", "passenger lift", "lift shaft", "accessible", "circulation"],
      "ramp" => ["ramp", "accessible ramp", "wheelchair ramp", "1:12", "landing", "accessible", "circulation"],
      "stair_winder" => ["stair", "stairs", "staircase", "winder stair", "winders", "l-shaped stair", "circulation", "opening"],
      "window_bay" => ["window", "bay window", "angled bay", "projecting window", "opening", "glazing"],
      "window_corner" => ["window", "corner window", "wraparound window", "opening", "glazing"],
      "opening_cased" => ["opening", "cased opening", "archway", "arch", "doorway", "no door"],
      "radiator" => ["radiator", "panel radiator", "heating", "services", "wall"],
      "garden_bench" => ["garden bench", "bench", "outdoor seating", "park bench", "outdoor", "site"],
      "outdoor_dining_6" => ["outdoor dining", "patio set", "garden table", "table", "six chairs", "outdoor", "site"],
      "bbq_grill" => ["bbq", "barbecue", "grill", "outdoor kitchen", "outdoor", "site"],
      "fire_pit" => ["fire pit", "firepit", "fire bowl", "outdoor", "garden", "site"],
      "shrub" => ["shrub", "bush", "plant", "landscaping", "garden", "vegetation", "site"],
      "hedge" => ["hedge", "clipped hedge", "hedgerow", "boundary planting", "landscaping", "garden", "vegetation", "site"],
      "parking_bay" => ["parking", "parking bay", "parking space", "car park", "site"],
      "parking_accessible" => ["parking", "accessible parking", "disabled parking", "blue badge", "parking bay", "accessible", "site"],
      "ev_charger" => ["ev charger", "electric vehicle", "charging point", "wall box", "car charger", "site"],
      "garden_shed" => ["shed", "garden shed", "outbuilding", "storage", "outdoor", "site"],
      "trampoline" => ["trampoline", "play", "garden", "outdoor", "kids", "site"],
      "meeting_round_4" => ["meeting table", "round table", "four chairs", "huddle", "office"],
      "lockers" => ["lockers", "locker bank", "staff lockers", "storage", "office"],
      "storage_cabinet" => ["storage cabinet", "cupboard", "office storage", "cabinet", "office"],
      "phone_booth" => ["phone booth", "focus pod", "office pod", "acoustic booth", "office"],
      "server_rack" => ["server rack", "network rack", "it cabinet", "comms", "office"],
      "booth_4" => ["booth", "banquette", "diner booth", "restaurant seating", "four seats", "dining"],
      "dining_bench_6" => ["dining set", "bench dining", "dining benches", "farmhouse table", "six seats", "dining"],
      "dining_bench_chairs_6" => ["dining set", "bench dining", "banquette", "three chairs", "six seats", "dining"],
      "bar_counter_4" => ["bar counter", "breakfast bar", "counter with stools", "bar stools", "kitchen bar", "dining"],
      "exercise_bike" => ["exercise bike", "spin bike", "stationary bike", "fitness", "gym", "living"],
      "rowing_machine" => ["rowing machine", "rower", "fitness", "gym", "living"],
      "weight_bench" => ["weight bench", "barbell", "home gym", "fitness", "gym", "living"],
      "north_arrow" => ["north arrow", "north point", "orientation", "annotation", "symbol"],
      "scale_bar" => ["scale bar", "graphic scale", "scale", "annotation", "symbol"],
      "section_marker" => ["section marker", "section", "cut", "callout", "annotation", "symbol"],
      "bath_linear_3000" => ["bathroom set", "linear bathroom", "shower room", "basin", "wc", "toilet", "shower", "door", "room preset"],
      "bath_square_2000" => ["bathroom set", "2 x 2 bathroom", "square bathroom", "shower room", "corner shower", "basin", "wc", "toilet", "door", "room preset"],
      "pool_equipment_pad" => ["pool equipment", "pool pump", "pump station", "pool plant", "filter", "heat pump", "salt chlorinator", "equipment pad", "pool", "site"],
      "pool_pump" => ["pool pump", "pump", "circulation pump", "pool equipment", "pool", "site"],
      "pool_filter_sand" => ["sand filter", "pool filter", "multiport valve", "pool equipment", "pool", "site"],
      "pool_filter_cartridge" => ["cartridge filter", "pool filter", "pool equipment", "pool", "site"],
      "pool_heat_pump" => ["pool heat pump", "heat pump", "pool heater", "pool equipment", "pool", "site"],
      "pool_heater_gas" => ["gas heater", "pool heater", "pool equipment", "pool", "site"]
    }.freeze

    BLOCKS = [
      # ----- Bedroom ------------------------------------------------------
      { "id" => "bed_single", "name" => "UK / Metric Single Bed 900 x 1900", "cat" => "bedroom",
        "w" => 900, "d" => 1900, "prims" => bed_prims(900, 1900, 1) },
      { "id" => "bed_twin_us", "name" => "US Twin Bed 965 x 1905", "cat" => "bedroom",
        "w" => 965, "d" => 1905, "prims" => bed_prims(965, 1905, 1) },
      { "id" => "bed_single_eu", "name" => "EU Single Bed 900 x 2000", "cat" => "bedroom",
        "w" => 900, "d" => 2000, "prims" => bed_prims(900, 2000, 1) },
      { "id" => "bed_queen", "name" => "Bed", "cat" => "bedroom",
        "w" => 1530, "d" => 2030, "prims" => bed_prims(1530, 2030, 2) },
      { "id" => "bed_king", "name" => "King Bed", "cat" => "bedroom",
        "w" => 1930, "d" => 2030, "prims" => bed_prims(1930, 2030, 2) },
      { "id" => "bed_bunk", "name" => "Bunk Bed", "cat" => "bedroom",
        "w" => 900, "d" => 1900, "prims" => [
          ["r", 0, 0, 900, 1900],
          ["rr", 75, 75, 750, 1750, 70],
          ["rr", 100, 1450, 700, 330, 130],
          ["l", 75, 1350, 825, 1350],
          ["r", 690, 150, 160, 650],
          ["l", 690, 300, 850, 300],
          ["l", 690, 450, 850, 450],
          ["l", 690, 600, 850, 600]
        ] },
      { "id" => "bed_double", "name" => "Double / Full Bed", "cat" => "bedroom",
        "w" => 1370, "d" => 1900, "prims" => bed_prims(1370, 1900, 2) },
      { "id" => "bed_cal_king", "name" => "California King Bed", "cat" => "bedroom",
        "w" => 1830, "d" => 2130, "prims" => bed_prims(1830, 2130, 2) },
      { "id" => "bed_twin_xl", "name" => "US Twin XL Bed 965 x 2030", "cat" => "bedroom",
        "w" => 965, "d" => 2030, "prims" => bed_prims(965, 2030, 1) },
      { "id" => "bed_toddler", "name" => "Toddler Bed", "cat" => "bedroom",
        "w" => 750, "d" => 1450, "prims" => [
          ["r", 0, 0, 750, 1450],
          ["r", 65, 65, 620, 1320],
          ["r", 100, 1080, 550, 240],
          ["l", 50, 350, 50, 1050], ["l", 700, 350, 700, 1050],
          ["l", 65, 1000, 685, 1000]
        ] },
      { "id" => "bed_loft", "name" => "Loft Bed + Desk", "cat" => "bedroom",
        "w" => 1500, "d" => 2000, "prims" => [
          ["r", 0, 0, 970, 2000],
          ["r", 75, 75, 820, 1750],
          ["l", 75, 75, 895, 1825], ["l", 75, 1825, 895, 75],
          ["r", 970, 850, 350, 1050],
          ["r", 1040, 985, 210, 780],
          ["l", 1040, 1150, 1250, 1150], ["l", 1040, 1310, 1250, 1310],
          ["l", 1040, 1470, 1250, 1470], ["l", 1040, 1620, 1250, 1620],
          ["r", 970, 0, 350, 700],
          ["l", 970, 175, 1320, 175], ["l", 970, 350, 1320, 350],
          ["l", 970, 525, 1320, 525]
        ] },
      { "id" => "crib", "name" => "Full-Size Crib - 711 x 1330 Interior", "cat" => "bedroom",
        "w" => 800, "d" => 1400, "interior_w" => 711, "interior_d" => 1330,
        "prims" => [
          ["r", 0, 0, 800, 1400],
          ["r", 44.5, 35, 711, 1330],
          ["l", 44.5, 90, 755.5, 90], ["l", 44.5, 1310, 755.5, 1310],
          ["l", 0, 200, 44.5, 200], ["l", 755.5, 200, 800, 200],
          ["l", 0, 400, 44.5, 400], ["l", 755.5, 400, 800, 400],
          ["l", 0, 600, 44.5, 600], ["l", 755.5, 600, 800, 600],
          ["l", 0, 800, 44.5, 800], ["l", 755.5, 800, 800, 800],
          ["l", 0, 1000, 44.5, 1000], ["l", 755.5, 1000, 800, 1000],
          ["l", 0, 1200, 44.5, 1200], ["l", 755.5, 1200, 800, 1200]
        ] },
      { "id" => "daybed", "name" => "Daybed", "cat" => "bedroom",
        "w" => 1000, "d" => 2000, "prims" => [
          ["r", 0, 0, 1000, 2000],
          ["rr", 120, 80, 760, 1840, 90],
          ["rr", 190, 1600, 620, 240, 110],
          ["l", 120, 1450, 880, 1450],
          ["b", 120, 1390, 400, 1330, 700, 1450, 880, 1390],
          ["l", 120, 480, 480, 80],
          ["b", 120, 700, 300, 480, 480, 380, 620, 80]
        ] },
      { "id" => "murphy_bed", "name" => "Murphy Bed — Open", "cat" => "bedroom",
        "w" => 1600, "d" => 2200, "prims" => [
          ["r", 0, 1900, 1600, 300],
          ["rr", 100, 0, 1400, 1900, 80],
          ["rr", 180, 1450, 580, 330, 130],
          ["rr", 840, 1450, 580, 330, 130],
          ["l", 130, 1350, 1470, 1350],
          ["b", 130, 1290, 560, 1230, 1040, 1350, 1470, 1290]
        ] },
      { "id" => "trundle_bed", "name" => "Trundle Bed — Open", "cat" => "bedroom",
        "w" => 1600, "d" => 2000, "prims" => [
          ["r", 0, 100, 900, 1900],
          ["rr", 30, 130, 840, 1840, 80],
          ["rr", 110, 1560, 680, 320, 130],
          ["l", 30, 1440, 870, 1440],
          ["r", 900, 0, 700, 1800],
          ["rr", 925, 25, 650, 1750, 70],
          ["rr", 990, 1380, 520, 290, 120],
          ["l", 925, 1270, 1575, 1270]
        ] },
      custom_card("wardrobe"),
      custom_card("closet_run"),
      { "id" => "closet_walk_in_l", "name" => "Walk-In Closet — L", "cat" => "bedroom",
        "w" => 2200, "d" => 2200, "prims" => [
          ["l", 0, 0, 0, 2200], ["l", 0, 2200, 2200, 2200],
          ["l", 2200, 2200, 2200, 0],
          ["l", 0, 0, 500, 0], ["l", 1700, 0, 2200, 0],
          ["l", 600, 0, 600, 1600], ["l", 600, 1600, 2200, 1600],
          *rail_hangers_vertical_prims(350, 100, 1800, 300, 12),
          *rail_hangers_prims(700, 2100, 1850, 300, 10),
          ["l", 0, 600, 600, 600], ["l", 0, 1200, 600, 1200],
          ["l", 1200, 1600, 1200, 2200], ["l", 1800, 1600, 1800, 2200]
        ] },
      { "id" => "closet_walk_in_u", "name" => "Walk-In Closet — U", "cat" => "bedroom",
        "w" => 2600, "d" => 2200, "prims" => [
          ["l", 0, 0, 0, 2200], ["l", 0, 2200, 2600, 2200],
          ["l", 2600, 2200, 2600, 0],
          ["l", 0, 0, 500, 0], ["l", 2100, 0, 2600, 0],
          ["l", 600, 0, 600, 1600], ["l", 600, 1600, 2000, 1600],
          ["l", 2000, 1600, 2000, 0],
          *rail_hangers_vertical_prims(350, 100, 1900, 300, 12),
          *rail_hangers_prims(700, 1900, 1850, 300, 8),
          *rail_hangers_vertical_prims(2250, 100, 1900, 300, 12),
          ["l", 0, 600, 600, 600], ["l", 0, 1200, 600, 1200],
          ["l", 1000, 1600, 1000, 2200], ["l", 1600, 1600, 1600, 2200],
          ["l", 2000, 600, 2600, 600], ["l", 2000, 1200, 2600, 1200]
        ] },
      { "id" => "closet_linen", "name" => "Linen / Storage Closet", "cat" => "bedroom",
        "w" => 900, "d" => 650, "prims" => [
          ["r", 0, 0, 900, 650],
          ["r", 35, 35, 830, 580],
          ["l", 0, 70, 900, 70],
          ["l", 450, 35, 450, 615],
          ["r", 90, 140, 290, 170], ["r", 110, 350, 250, 150],
          ["r", 510, 160, 300, 160], ["r", 530, 370, 260, 150],
          ["l", 90, 225, 380, 225], ["l", 510, 240, 810, 240]
        ] },
      { "id" => "closet_island", "name" => "Closet Island", "cat" => "bedroom",
        "w" => 1500, "d" => 800, "prims" => [
          ["r", 0, 0, 1500, 800],
          ["r", 50, 50, 1400, 700],
          ["l", 750, 50, 750, 750],
          ["l", 0, 70, 1500, 70]
        ] },
      { "id" => "shoe_rack", "name" => "Shoe Rack", "cat" => "bedroom",
        "w" => 1200, "d" => 400, "prims" => [
          ["r", 0, 0, 1200, 400],
          ["l", 0, 330, 1200, 330],
          ["l", 300, 0, 300, 330], ["l", 600, 0, 600, 330],
          ["l", 900, 0, 900, 330],
          ["c", 150, 170, 55], ["c", 450, 170, 55],
          ["c", 750, 170, 55], ["c", 1050, 170, 55]
        ] },
      { "id" => "closet_open_deep_500", "name" => "Open Wardrobe Module 500 x 580", "cat" => "bedroom",
        "w" => 500, "d" => 580, "prims" => [
          ["r", 0, 0, 500, 580],
          ["l", 0, 500, 500, 500],
          *rail_hangers_prims(50, 450, 320, 300, 4)
        ] },
      { "id" => "closet_hinged_deep_1000", "name" => "Hinged Wardrobe 1000 x 580 + Door Swing", "cat" => "bedroom",
        "w" => 1000, "d" => 1080, "body_d" => 580, "prims" => [
          ["r", 0, 500, 1000, 580],
          ["l", 0, 1000, 1000, 1000],
          *rail_hangers_prims(50, 950, 790, 300, 9),
          ["l", 0, 500, 0, 0], ["a", 0, 500, 500, -90, 0],
          ["l", 1000, 500, 1000, 0], ["a", 1000, 500, 500, 180, 270]
        ] },
      { "id" => "closet_shallow_750", "name" => "Shallow Wardrobe Module 750 x 350", "cat" => "bedroom",
        "w" => 750, "d" => 350, "prims" => [
          ["r", 0, 0, 750, 350],
          ["l", 0, 300, 750, 300],
          *rail_hangers_prims(50, 700, 160, 200, 7)
        ] },
      { "id" => "wardrobe_shallow_2000", "name" => "Shallow Wardrobe 2000 x 440 — Sliding Doors", "cat" => "bedroom",
        "w" => 2000, "d" => 440, "prims" => [["r", 0, 0, 2000, 440]] },
      { "id" => "closet_drawer_module_750", "name" => "Closet Drawer Module 750 x 580", "cat" => "bedroom",
        "w" => 750, "d" => 580, "prims" => [
          ["r", 0, 0, 750, 580],
          ["r", 35, 35, 680, 510],
          ["l", 0, 70, 750, 70]
        ] },
      { "id" => "closet_walk_in_parallel", "name" => "Parallel Walk-In Closet + Dressing Bench", "cat" => "bedroom",
        "w" => 2600, "d" => 2400, "prims" => [
          ["l", 0, 0, 0, 2400], ["l", 0, 2400, 2600, 2400],
          ["l", 2600, 2400, 2600, 0],
          ["l", 0, 0, 500, 0], ["l", 2100, 0, 2600, 0],
          ["r", 0, 300, 580, 2100], ["r", 2020, 300, 580, 2100],
          *rail_hangers_vertical_prims(350, 350, 2300, 300, 13),
          *rail_hangers_vertical_prims(2250, 350, 2300, 300, 13),
          ["l", 0, 1050, 580, 1050], ["l", 0, 1800, 580, 1800],
          ["l", 2020, 1050, 2600, 1050], ["l", 2020, 1800, 2600, 1800],
          ["r", 925, 1750, 750, 500], ["r", 975, 1800, 650, 400]
        ] },
      { "id" => "dresser", "name" => "Dresser / Chest", "cat" => "bedroom",
        "w" => 1200, "d" => 500, "prims" => [
          ["rr", 0, 0, 1200, 500, 25],
          ["r", 35, 35, 1130, 430],
          ["l", 600, 35, 600, 465],
          ["l", 0, 70, 1200, 70],
          ["l", 260, 240, 400, 240], ["l", 800, 240, 940, 240],
          ["l", 0, 395, 1200, 395]
        ] },
      { "id" => "changing_table", "name" => "Changing Table", "cat" => "bedroom",
        "w" => 1000, "d" => 600, "prims" => [
          ["r", 0, 0, 1000, 600],
          ["r", 80, 80, 840, 440],
          ["l", 80, 170, 920, 170],
          *horizontal_capsule(270, 730, 320, 110),
          ["l", 0, 560, 1000, 560]
        ] },
      { "id" => "table_lamp", "name" => "Table Lamp", "cat" => "bedroom",
        "w" => 500, "d" => 500, "prims" => [
          ["c", 250, 250, 230],
          ["c", 250, 250, 70],
          ["l", 314, 314, 405, 405], ["l", 186, 314, 95, 405],
          ["l", 186, 186, 95, 95],   ["l", 314, 186, 405, 95]
        ] },
      { "id" => "nightstand", "name" => "Nightstand", "cat" => "bedroom",
        "w" => 450, "d" => 400, "prims" => [
          ["rr", 0, 0, 450, 400, 30],
          ["rr", 35, 35, 380, 330, 22],
          ["l", 0, 90, 450, 90],
          ["l", 0, 300, 450, 300],
          ["l", 165, 178, 285, 178]
        ] },

      # ----- Living -------------------------------------------------------
      *LIVING_SET_VARIANTS,
      { "id" => "sofa_2", "name" => "Sofa 2-Seat", "cat" => "living",
        "w" => 1500, "d" => 900,
        "prims" => sofa_prims(1500, 900, 2) + soft_quad(390, 655, 300, 300, 35, 16) },
      { "id" => "sofa_3", "name" => "Sofa 3-Seat", "cat" => "living",
        "w" => 2100, "d" => 900,
        "prims" => sofa_prims(2100, 900, 3) + soft_quad(480, 655, 300, 300, 35, 16) +
                   soft_quad(1640, 655, 300, 300, -24, 16) },
      { "id" => "sofa_4", "name" => "Sofa 4-Seat", "cat" => "living",
        "w" => 2700, "d" => 900,
        "prims" => sofa_prims(2700, 900, 4) + soft_quad(520, 655, 300, 300, 35, 16) +
                   soft_quad(2200, 655, 300, 300, -28, 16) },
      { "id" => "sofa_l", "name" => "Sectional — Left Chaise", "cat" => "living",
        "w" => 2400, "d" => 2400,
        "prims" => sectional_chaise_left_prims(2400, 2400) },
      { "id" => "sectional_right", "name" => "Sectional — Right Chaise", "cat" => "living",
        "w" => 2400, "d" => 2400,
        "prims" => mirror_prims_x(sectional_chaise_left_prims(2400, 2400), 2400) },
      { "id" => "sectional_u", "name" => "Sectional — U-Shape", "cat" => "living",
        "w" => 3000, "d" => 2400, "prims" => sectional_u_prims(3000, 2400) },
      { "id" => "chaise", "name" => "Chaise Lounge", "cat" => "living",
        "w" => 800, "d" => 1700, "prims" => [
          ["rr", 0, 0, 800, 1700, 120],
          ["rr", 95, 95, 610, 1510, 90],
          ["l", 95, 1230, 705, 1230],
          ["rr", 175, 1330, 450, 230, 105]
        ] },
      { "id" => "sofa_bed", "name" => "Sofa Bed — Open", "cat" => "living",
        "w" => 2100, "d" => 1500, "prims" => [
          ["rr", 0, 1160, 2100, 340, 80],
          ["rr", 45, 1205, 2010, 250, 55],
          ["rr", 110, 40, 1880, 1160, 60],
          ["l", 150, 620, 1960, 620],
          ["l", 150, 660, 1960, 660],
          ["b", 300, 1120, 700, 1060, 1400, 1140, 1810, 1090]
        ] },
      { "id" => "recliner", "name" => "Recliner — Open", "cat" => "living",
        "w" => 900, "d" => 1200, "prims" => [
          ["rr", 0, 260, 900, 940, 90],
          ["rr", 35, 300, 115, 800, 48],
          ["rr", 750, 300, 115, 800, 48],
          ["rr", 175, 320, 550, 560, 65],
          ["l", 150, 900, 750, 900],
          ["rr", 200, 10, 500, 300, 55],
          ["l", 250, 260, 250, 310], ["l", 650, 260, 650, 310]
        ] },
      { "id" => "ottoman", "name" => "Ottoman", "cat" => "living",
        "w" => 700, "d" => 700, "prims" => [
          ["rr", 0, 0, 700, 700, 120],
          ["rr", 80, 80, 540, 540, 90],
          ["l", 150, 330, 330, 150], ["l", 150, 470, 470, 150],
          ["l", 230, 550, 550, 230], ["l", 370, 550, 550, 370]
        ] },
      { "id" => "bench", "name" => "Bench", "cat" => "living",
        "w" => 1400, "d" => 500, "prims" => [
          ["rr", 0, 0, 1400, 500, 70],
          ["rr", 90, 70, 1220, 360, 60],
          ["l", 700, 70, 700, 430]
        ] },
      { "id" => "armchair", "name" => "Armchair", "cat" => "living",
        "w" => 900, "d" => 850, "prims" => sofa_prims(900, 850, 1) },
      { "id" => "chair", "name" => "Chair", "cat" => "living",
        "w" => 450, "d" => 450, "prims" => [
          ["rr", 0, 370, 450, 80, 35],
          ["rr", 0, 0, 450, 350, 60],
          ["l", 70, 0, 70, 60], ["l", 380, 0, 380, 60]
        ] },
      { "id" => "coffee_table", "name" => "Coffee Table", "cat" => "living",
        "w" => 1200, "d" => 600, "prims" => [
          ["rr", 0, 0, 1200, 600, 60],
          ["rr", 70, 70, 1060, 460, 40]
        ] },
      { "id" => "coffee_table_round", "name" => "Round Coffee Table", "cat" => "living",
        "w" => 900, "d" => 900, "prims" => [
          ["c", 450, 450, 430],
          ["c", 450, 450, 300]
        ] },
      { "id" => "side_table", "name" => "Side Table", "cat" => "living",
        "w" => 550, "d" => 550, "prims" => [
          ["r", 0, 0, 550, 550],
          ["c", 275, 275, 150]
        ] },
      { "id" => "console_table", "name" => "Console Table", "cat" => "living",
        "w" => 1600, "d" => 400, "prims" => [
          ["r", 0, 0, 1600, 400],
          ["r", 35, 35, 1530, 330],
          ["c", 80, 80, 25], ["c", 1520, 80, 25],
          ["c", 80, 320, 25], ["c", 1520, 320, 25]
        ] },
      custom_card("bookcase"),
      { "id" => "floor_lamp", "name" => "Floor Lamp", "cat" => "living",
        "w" => 700, "d" => 700, "prims" => [
          ["c", 350, 350, 330],
          ["c", 350, 350, 65],
          ["l", 440, 440, 570, 570], ["l", 260, 440, 130, 570],
          ["l", 260, 260, 130, 130], ["l", 440, 260, 570, 130]
        ] },
      { "id" => "rug_rect", "name" => "Rectangular Rug", "cat" => "living",
        "w" => 2400, "d" => 1600, "prims" => [
          ["r", 0, 0, 2400, 1600],
          ["r", 100, 100, 2200, 1400],
          *(0..10).map { |i| ["l", 18, 105 + i * 139, 82, 105 + i * 139] },
          *(0..10).map { |i| ["l", 2318, 105 + i * 139, 2382, 105 + i * 139] }
        ] },
      { "id" => "fireplace", "name" => "Fireplace + Hearth", "cat" => "living",
        "w" => 1600, "d" => 600, "prims" => [
          ["r", 0, 350, 1600, 250],
          ["r", 100, 0, 1400, 350],
          ["l", 400, 350, 400, 600], ["l", 1200, 350, 1200, 600],
          ["a", 800, 350, 250, 180, 360]
        ] },
      { "id" => "tv_unit", "name" => "TV + Unit", "cat" => "living",
        "w" => 1400, "d" => 350, "prims" => draft_tv_unit(1400, 350) },

      # ----- Dining -------------------------------------------------------
      { "id" => "dining_4", "name" => "Dining Set - 4 Seats", "cat" => "dining",
        "w" => 1200, "d" => 1600, "prims" => [
          ["rr", 0, 400, 1200, 800, 40],
          ["rr", 35, 435, 1130, 730, 30],
          *set_chair_prims(75, 1130, "down"),
          *set_chair_prims(675, 1130, "down"),
          *set_chair_prims(75, 70, "up"),
          *set_chair_prims(675, 70, "up")
        ] },
      { "id" => "dining_6", "name" => "Dining Set - 6 Seats", "cat" => "dining",
        "w" => 1800, "d" => 1700, "prims" => [
          ["rr", 0, 400, 1800, 900, 40],
          ["rr", 35, 435, 1730, 830, 30],
          *set_chair_prims(75, 1230, "down"),
          *set_chair_prims(675, 1230, "down"),
          *set_chair_prims(1275, 1230, "down"),
          *set_chair_prims(75, 70, "up"),
          *set_chair_prims(675, 70, "up"),
          *set_chair_prims(1275, 70, "up")
        ] },
      { "id" => "dining_round", "name" => "Dining Set - Round, 4 Seats", "cat" => "dining",
        "w" => 2000, "d" => 2000, "prims" => [
          ["c", 1000, 1000, 600],
          ["c", 1000, 1000, 552],
          *set_chair_prims(775, 1510, "down"),
          *set_chair_prims(775, 90, "up"),
          *set_chair_prims(1510, 775, "left"),
          *set_chair_prims(90, 775, "right")
        ] },
      { "id" => "dining_2", "name" => "Dining Set - 2 Seats", "cat" => "dining",
        "w" => 700, "d" => 1400, "prims" => [
          ["rr", 250, 400, 700, 600, 40],
          ["rr", 285, 435, 630, 530, 30],
          *set_chair_prims(375, 70, "up"),
          *set_chair_prims(375, 930, "down")
        ] },
      { "id" => "dining_8", "name" => "Dining Set - 8 Seats", "cat" => "dining",
        "w" => 2400, "d" => 1900, "prims" => [
          ["rr", 0, 400, 2400, 1100, 40],
          ["rr", 35, 435, 2330, 1030, 30],
          *set_chair_prims(75, 70, "up"),
          *set_chair_prims(675, 70, "up"),
          *set_chair_prims(1275, 70, "up"),
          *set_chair_prims(1875, 70, "up"),
          *set_chair_prims(75, 1430, "down"),
          *set_chair_prims(675, 1430, "down"),
          *set_chair_prims(1275, 1430, "down"),
          *set_chair_prims(1875, 1430, "down")
        ] },
      { "id" => "dining_round_6", "name" => "Dining Set - Round, 6 Seats", "cat" => "dining",
        "w" => 2200, "d" => 2200, "prims" => [
          ["c", 1300, 1300, 700],
          ["c", 1300, 1300, 650],
          *set_chair_prims(1075, 2110, "down"),
          *set_chair_prims(1075, 90, "up"),
          *set_chair_prims(90, 800, "right"),
          *set_chair_prims(90, 1350, "right"),
          *set_chair_prims(2110, 800, "left"),
          *set_chair_prims(2110, 1350, "left")
        ] },
      { "id" => "dining_chair", "name" => "Dining Chair - Standalone", "cat" => "dining",
        "w" => 500, "d" => 550, "prims" => [
          ["rr", 25, 445, 450, 80, 35],
          ["rr", 43, 60, 414, 360, 70],
          ["b", 85, 430, 185, 395, 315, 395, 415, 430]
        ] },
      { "id" => "dining_table_oval", "name" => "Oval Dining Table - Table Only", "cat" => "dining",
        "w" => 1800, "d" => 900, "prims" => [
          *horizontal_capsule(50, 1750, 450, 400),
          *horizontal_capsule(140, 1660, 450, 310)
        ] },
      { "id" => "bar_stool", "name" => "Bar Stool", "cat" => "dining",
        "w" => 500, "d" => 500, "prims" => [
          ["c", 250, 250, 225],
          ["c", 250, 250, 120],
          ["l", 250, 370, 250, 475], ["l", 130, 250, 25, 250],
          ["l", 370, 250, 475, 250]
        ] },
      { "id" => "counter_stool", "name" => "Counter Stool + Back", "cat" => "dining",
        "w" => 500, "d" => 550, "prims" => [
          ["rr", 85, 460, 330, 70, 32],
          ["c", 250, 250, 190],
          ["c", 250, 250, 120],
          ["l", 250, 440, 250, 460]
        ] },

      # ----- Office -------------------------------------------------------
      { "id" => "desk", "name" => "Desk", "cat" => "office",
        "w" => 1400, "d" => 700, "prims" => [
          ["rr", 0, 0, 1400, 700, 40],
          ["r", 1050, 60, 280, 580],
          ["l", 1090, 255, 1290, 255], ["l", 1090, 450, 1290, 450],
          ["l", 0, 90, 1050, 90],
          # Full-size keyboard (~430 x 150) and mouse at true plan scale.
          ["rr", 455, 245, 430, 150, 35],
          # Ellipse values are radii: 60 x 95 mm overall footprint.
          ["e", 985, 320, 30, 47.5]
        ] },
      { "id" => "task_chair", "name" => "Task Chair", "cat" => "office",
        "w" => 650, "d" => 650, "prims" => [
          ["rr", 145, 80, 360, 360, 90],
          ["b", 115, 430, 130, 590, 520, 590, 535, 430],
          ["b", 165, 430, 178, 545, 472, 545, 485, 430],
          ["l", 115, 430, 165, 430], ["l", 485, 430, 535, 430],
          ["rr", 75, 200, 60, 240, 26],
          ["rr", 515, 200, 60, 240, 26]
        ] },
      { "id" => "conference_6", "name" => "Conference Set - 6 Seats", "cat" => "office",
        "w" => 2400, "d" => 1800, "prims" => [
          ["rr", 300, 600, 2400, 1000, 60],
          ["rr", 335, 635, 2330, 930, 45],
          *set_chair_prims(375, 250, "up"),
          *set_chair_prims(1275, 250, "up"),
          *set_chair_prims(2175, 250, "up"),
          *set_chair_prims(375, 1550, "down"),
          *set_chair_prims(1275, 1550, "down"),
          *set_chair_prims(2175, 1550, "down")
        ] },
      { "id" => "desk_l", "name" => "L-Shape Desk", "cat" => "office",
        "w" => 1800, "d" => 1800, "prims" => [
          ["l", 0, 0, 1800, 0], ["l", 1800, 0, 1800, 700],
          ["l", 1800, 700, 700, 700], ["l", 700, 700, 700, 1800],
          ["l", 700, 1800, 0, 1800], ["l", 0, 1800, 0, 0],
          ["l", 100, 100, 1700, 100], ["l", 100, 100, 100, 1700],
          ["rr", 950, 260, 450, 170, 25],
          ["e", 1530, 345, 75, 50],
          ["r", 130, 1150, 450, 550],
          ["rr", 1000, 1180, 430, 150, 35],
          ["e", 1530, 1255, 30, 47.5]
        ] },
      { "id" => "workstation_pair", "name" => "Workstation Cluster - 4 Seats", "cat" => "office",
        "w" => 2800, "d" => 2600, "prims" => [
          ["r", 0, 500, 2800, 800],
          ["l", 1400, 500, 1400, 1300],
          ["r", 500, 700, 400, 250], ["r", 1900, 700, 400, 250],
          ["r", 500, 1050, 400, 250], ["r", 1900, 1050, 400, 250],
          *set_chair_prims(475, 150, "up"),
          *set_chair_prims(1875, 150, "up"),
          *set_chair_prims(475, 1250, "down"),
          *set_chair_prims(1875, 1250, "down")
        ] },
      { "id" => "filing_cabinet", "name" => "Filing Cabinet", "cat" => "office",
        "w" => 500, "d" => 700, "prims" => [
          ["r", 0, 0, 500, 700],
          ["r", 35, 35, 430, 630],
          ["l", 0, 70, 500, 70]
        ] },
      { "id" => "reception_desk", "name" => "Reception Desk", "cat" => "office",
        "w" => 2400, "d" => 1600, "prims" => [
          ["l", 0, 0, 2400, 0], ["l", 2400, 0, 2400, 650],
          ["l", 2400, 650, 700, 650], ["l", 700, 650, 700, 1600],
          ["l", 700, 1600, 0, 1600], ["l", 0, 1600, 0, 0],
          ["l", 150, 150, 2250, 150], ["l", 150, 150, 150, 1450],
          ["r", 900, 250, 600, 300]
        ] },
      { "id" => "office_printer", "name" => "Office Printer / Copier", "cat" => "office",
        "w" => 900, "d" => 700, "prims" => [
          ["r", 0, 0, 900, 700],
          ["r", 120, 100, 660, 400],
          ["r", 200, 500, 500, 180],
          ["c", 760, 570, 25], ["c", 820, 570, 25]
        ] },

      # ----- Bathroom -----------------------------------------------------
      { "id" => "toilet", "name" => "Close-Coupled Toilet", "cat" => "bathroom",
        "w" => 400, "d" => 700, "prims" => [
          ["rr", 15, 490, 370, 195, 28],
          ["rr", 38, 512, 324, 151, 20],
          ["rr", 168, 630, 64, 26, 12],
          *egg_prims(200, 490, 38, 170, 96, false),
          *egg_prims(200, 462, 84, 126, 60, true),
          ["c", 128, 474, 9], ["c", 272, 474, 9]
        ] },
      { "id" => "toilet_round", "name" => "Round-Front Toilet", "cat" => "bathroom",
        "w" => 400, "d" => 650, "prims" => [
          ["rr", 15, 450, 370, 185, 26],
          ["rr", 38, 470, 324, 143, 18],
          ["rr", 168, 583, 64, 26, 12],
          *egg_prims(200, 450, 55, 160, 128, false),
          *egg_prims(200, 424, 96, 118, 86, true),
          ["c", 130, 436, 9], ["c", 270, 436, 9]
        ] },
      { "id" => "toilet_accessible", "name" => "Accessible WC Clearance 1525 x 1420", "cat" => "bathroom",
        "w" => 1525, "d" => 1420, "centerline_x" => 430, "prims" => [
          ["r", 0, 0, 1525, 1420],
          # A close-coupled toilet on the 430 mm centreline, cistern to the wall.
          *draft_wc(380, 750, "close").map { |p| translate_primitive(p, 240, 670) },
          ["l", 430, 1320, 430, 1420],
          ["l", 70, 720, 70, 1320], ["l", 70, 1320, 700, 1320]
        ] },
      { "id" => "accessible_clear_floor", "name" => "Accessible Clear Floor 760 x 1220", "cat" => "bathroom",
        "w" => 760, "d" => 1220, "prims" => [
          ["r", 0, 0, 760, 1220],
          ["l", 330, 610, 430, 610], ["l", 380, 560, 380, 660]
        ] },
      { "id" => "accessible_turning_circle", "name" => "Accessible Turning Circle 1525", "cat" => "bathroom",
        "w" => 1525, "d" => 1525, "prims" => [
          ["c", 762.5, 762.5, 762.5],
          ["l", 712.5, 762.5, 812.5, 762.5], ["l", 762.5, 712.5, 762.5, 812.5]
        ] },
      { "id" => "shower_accessible_transfer", "name" => "Accessible Transfer Shower 915 x 915", "cat" => "bathroom",
        "w" => 915, "d" => 2135, "prims" => [
          ["r", 0, 0, 915, 1220],
          ["r", 0, 1220, 915, 915],
          ["c", 457.5, 1677.5, 40],
          ["l", 80, 1320, 80, 2055], ["l", 80, 2055, 835, 2055],
          ["r", 665, 1740, 170, 300],
          ["l", 150, 2000, 420, 1710],
          ["l", 420, 1710, 390, 1720], ["l", 420, 1710, 415, 1745],
          ["r", 400, 2000, 100, 40]
        ] },
      { "id" => "shower_accessible_roll_in", "name" => "Accessible Standard Roll-In Shower 1525 x 760", "cat" => "bathroom",
        "w" => 1525, "d" => 1520, "prims" => [
          ["r", 0, 0, 1525, 760],
          ["r", 0, 760, 1525, 760],
          ["c", 762.5, 1140, 40],
          ["l", 80, 840, 80, 1440], ["l", 80, 1440, 1445, 1440],
          ["r", 1265, 850, 180, 320],
          ["l", 250, 1350, 720, 1170],
          ["l", 720, 1170, 690, 1175], ["l", 720, 1170, 715, 1205],
          ["r", 700, 1380, 120, 40]
        ] },
      { "id" => "bathtub_accessible_clearance", "name" => "Accessible Tub + Clear Floor", "cat" => "bathroom",
        "w" => 1525, "d" => 1520, "prims" => [
          ["r", 0, 0, 1525, 760],
          ["r", 0, 760, 1525, 760],
          *horizontal_capsule(80, 1445, 1140, 260),
          ["c", 260, 1140, 40],
          ["l", 120, 1460, 1405, 1460]
        ] },
      { "id" => "lavatory_accessible", "name" => "Accessible Lavatory + 760 x 1220 Clear Floor", "cat" => "bathroom",
        "w" => 760, "d" => 1770, "prims" => [
          ["r", 0, 0, 760, 1220],
          ["r", 0, 1220, 760, 550],
          *horizontal_capsule(150, 610, 1490, 150),
          ["c", 380, 1700, 20],
          ["l", 0, 1770, 760, 1770]
        ] },
      { "id" => "toilet_wall", "name" => "Wall-Hung Toilet", "cat" => "bathroom",
        "w" => 400, "d" => 600, "prims" => [
          ["l", 0, 600, 400, 600],
          ["l", 25, 560, 375, 560],
          *egg_prims(200, 560, 45, 175, 100, false),
          *egg_prims(200, 528, 92, 130, 64, true),
          ["c", 130, 540, 9], ["c", 270, 540, 9]
        ] },
      { "id" => "toilet_squat", "name" => "Squat Toilet", "cat" => "bathroom",
        "w" => 500, "d" => 700, "prims" => [
          ["r", 50, 50, 400, 600],
          ["c", 250, 350, 100],
          ["r", 60, 150, 100, 400], ["r", 340, 150, 100, 400],
          ["l", 50, 590, 450, 590]
        ] },
      { "id" => "bidet", "name" => "Bidet", "cat" => "bathroom",
        "w" => 400, "d" => 650, "prims" => [
          *egg_prims(200, 610, 35, 168, 108, true),
          *egg_prims(200, 552, 100, 118, 74, true),
          ["c", 200, 552, 22], ["c", 152, 576, 13], ["c", 248, 576, 13]
        ] },
      { "id" => "urinal", "name" => "Urinal", "cat" => "bathroom",
        "w" => 450, "d" => 500, "prims" => [
          ["l", 75, 500, 375, 500],
          ["l", 75, 500, 50, 180], ["l", 375, 500, 400, 180],
          ["l", 50, 180, 150, 40], ["l", 400, 180, 300, 40],
          ["l", 150, 40, 300, 40],
          ["c", 225, 170, 45]
        ] },
      { "id" => "shower", "name" => "Shower", "cat" => "bathroom",
        "w" => 900, "d" => 900, "prims" => [
          ["r", 0, 0, 900, 900],
          ["r", 40, 40, 820, 820],
          ["l", 300, 0, 300, 40], ["l", 600, 0, 600, 40],
          ["c", 450, 450, 40],
          ["l", 140, 760, 410, 490],
          ["l", 410, 490, 370, 490], ["l", 410, 490, 410, 530],
          ["r", 400, 820, 100, 40],
          ["l", 450, 820, 450, 780]
        ] },
      { "id" => "shower_rect", "name" => "Rectangular Shower", "cat" => "bathroom",
        "w" => 1200, "d" => 900, "prims" => [
          ["r", 0, 0, 1200, 900],
          ["r", 40, 40, 1120, 820],
          ["l", 450, 0, 450, 40], ["l", 750, 0, 750, 40],
          ["c", 600, 450, 40],
          ["l", 180, 760, 560, 490],
          ["l", 560, 490, 520, 490], ["l", 560, 490, 560, 530],
          ["r", 550, 820, 100, 40],
          ["l", 600, 820, 600, 780]
        ] },
      { "id" => "shower_quadrant", "name" => "Quadrant Shower", "cat" => "bathroom",
        "w" => 900, "d" => 900, "prims" => [
          ["l", 0, 0, 900, 0], ["l", 0, 0, 0, 900],
          ["a", 0, 0, 900, 0, 90],
          ["a", 0, 0, 760, 0, 90],
          ["c", 250, 250, 40],
          ["l", 200, 700, 280, 330],
          ["l", 280, 330, 250, 340], ["l", 280, 330, 285, 365],
          ["r", 80, 80, 80, 60]
        ] },
      { "id" => "shower_neo_angle", "name" => "Neo-Angle Shower", "cat" => "bathroom",
        "w" => 1000, "d" => 1000, "prims" => [
          ["l", 0, 0, 1000, 0], ["l", 1000, 0, 1000, 600],
          ["l", 1000, 600, 600, 1000], ["l", 600, 1000, 0, 1000],
          ["l", 0, 1000, 0, 0],
          ["l", 120, 120, 880, 120], ["l", 880, 120, 880, 550],
          ["l", 880, 550, 550, 880], ["l", 550, 880, 120, 880],
          ["l", 120, 880, 120, 120],
          ["c", 300, 300, 40],
          ["l", 800, 800, 340, 340],
          ["l", 340, 340, 310, 350], ["l", 340, 340, 350, 375],
          ["r", 440, 40, 120, 40]
        ] },
      { "id" => "shower_walk_in", "name" => "Walk-In Shower", "cat" => "bathroom",
        "w" => 1400, "d" => 900, "prims" => [
          ["l", 0, 0, 0, 900], ["l", 0, 900, 1400, 900],
          ["l", 1400, 900, 1400, 0],
          ["l", 1050, 0, 1050, 650], ["l", 1050, 650, 1200, 650],
          ["l", 1050, 0, 1050, 40],
          ["c", 400, 450, 45],
          ["l", 150, 750, 360, 490],
          ["l", 360, 490, 330, 495], ["l", 360, 490, 355, 525],
          ["r", 100, 700, 300, 150],
          ["r", 200, 820, 100, 40]
        ] },
      { "id" => "tub_shower_combo", "name" => "Tub + Shower Combo", "cat" => "bathroom",
        "w" => 1700, "d" => 800, "prims" => [
          ["r", 0, 0, 1700, 800],
          *horizontal_capsule(100, 1600, 400, 300),
          ["c", 1450, 620, 45], ["c", 300, 400, 45],
          ["l", 1450, 575, 1250, 400], ["l", 1450, 575, 1550, 350]
        ] },
      { "id" => "bathtub", "name" => "Built-In Bathtub", "cat" => "bathroom",
        "w" => 1700, "d" => 750, "prims" => [
          ["r", 0, 0, 1700, 750],
          *horizontal_capsule(100, 1600, 375, 275),
          *horizontal_capsule(160, 1540, 375, 215),
          ["c", 320, 375, 50],
          ["c", 190, 200, 28], ["c", 190, 550, 28]
        ] },
      { "id" => "bathtub_freestanding", "name" => "Freestanding Oval Tub", "cat" => "bathroom",
        "w" => 1800, "d" => 850, "prims" => [
          ["l", 425, 25, 1375, 25], ["l", 425, 825, 1375, 825],
          ["a", 425, 425, 400, 90, 270], ["a", 1375, 425, 400, -90, 90],
          ["l", 500, 145, 1300, 145], ["l", 500, 705, 1300, 705],
          ["a", 500, 425, 280, 90, 270], ["a", 1300, 425, 280, -90, 90],
          ["c", 450, 425, 40]
        ] },
      { "id" => "bathtub_clawfoot", "name" => "Clawfoot Tub", "cat" => "bathroom",
        "w" => 1800, "d" => 900, "prims" => [
          *horizontal_capsule(100, 1700, 450, 350),
          *horizontal_capsule(180, 1620, 450, 260),
          ["c", 200, 120, 55], ["c", 1600, 120, 55],
          ["c", 200, 780, 55], ["c", 1600, 780, 55],
          ["c", 350, 450, 40], ["c", 1450, 820, 24], ["c", 1510, 820, 24]
        ] },
      { "id" => "bathtub_soaking", "name" => "Round Soaking Tub", "cat" => "bathroom",
        "w" => 1300, "d" => 1300, "prims" => [
          ["c", 650, 650, 620],
          ["c", 650, 650, 450],
          ["a", 650, 650, 330, 200, 340],
          ["c", 650, 650, 40],
          ["c", 550, 1150, 24], ["c", 650, 1180, 24], ["c", 750, 1150, 24]
        ] },
      { "id" => "bathtub_corner", "name" => "Corner Bathtub", "cat" => "bathroom",
        "w" => 1400, "d" => 1400, "prims" => [
          ["l", 0, 0, 1400, 0], ["l", 0, 0, 0, 1400],
          ["a", 0, 0, 1400, 0, 90],
          ["a", 0, 0, 1100, 0, 90],
          ["c", 250, 250, 45]
        ] },
      { "id" => "bathtub_drop_in", "name" => "Drop-In Deck Tub", "cat" => "bathroom",
        "w" => 1800, "d" => 1000, "prims" => [
          ["r", 0, 0, 1800, 1000],
          *horizontal_capsule(250, 1550, 500, 320),
          ["c", 400, 500, 45],
          ["c", 1500, 850, 25], ["c", 1570, 850, 25]
        ] },
      { "id" => "bathtub_spa", "name" => "Spa / Whirlpool Tub", "cat" => "bathroom",
        "w" => 2000, "d" => 1200, "prims" => [
          ["r", 0, 0, 2000, 1200],
          *horizontal_capsule(180, 1820, 600, 450),
          ["c", 350, 350, 35], ["c", 350, 850, 35],
          ["c", 1000, 250, 35], ["c", 1000, 950, 35],
          ["c", 1650, 350, 35], ["c", 1650, 850, 35],
          ["c", 250, 600, 45]
        ] },
      { "id" => "vanity", "name" => "Vanity", "cat" => "bathroom",
        "w" => 900, "d" => 550, "prims" => [
          ["r", 0, 0, 900, 550],
          *horizontal_capsule(260, 640, 250, 130),
          ["r", 400, 450, 100, 80],
          ["c", 450, 490, 18],
          ["l", 0, 530, 900, 530]
        ] },
      { "id" => "vanity_double", "name" => "Double Vanity", "cat" => "bathroom",
        "w" => 1800, "d" => 550, "prims" => [
          ["r", 0, 0, 1800, 550],
          *horizontal_capsule(310, 690, 250, 130),
          *horizontal_capsule(1110, 1490, 250, 130),
          ["r", 450, 450, 100, 80], ["r", 1250, 450, 100, 80],
          ["l", 900, 0, 900, 550]
        ] },
      { "id" => "basin_pedestal", "name" => "Pedestal Basin", "cat" => "bathroom",
        "w" => 600, "d" => 600, "prims" => [
          ["c", 300, 300, 230],
          ["e", 300, 300, 165, 150],
          ["c", 300, 470, 25],
          ["l", 300, 445, 300, 400]
        ] },
      { "id" => "basin_wall", "name" => "Wall-Mounted Basin", "cat" => "bathroom",
        "w" => 600, "d" => 500, "prims" => [
          ["l", 0, 500, 600, 500],
          ["rr", 50, 80, 500, 350, 70],
          ["c", 300, 250, 55], ["c", 300, 390, 22]
        ] },
      { "id" => "basin_double", "name" => "Double Wall Basin", "cat" => "bathroom",
        "w" => 1400, "d" => 600, "prims" => [
          ["l", 0, 600, 1400, 600],
          ["rr", 100, 80, 600, 450, 90], ["rr", 700, 80, 600, 450, 90],
          ["c", 400, 250, 55], ["c", 1000, 250, 55],
          ["c", 400, 450, 22], ["c", 1000, 450, 22]
        ] },

      # ----- Kitchen / utility --------------------------------------------
      { "id" => "sink_double", "name" => "Double Kitchen Sink", "cat" => "kitchen",
        "w" => 1000, "d" => 600, "prims" => [
          ["r", 0, 0, 1000, 600],
          ["rr", 80, 120, 380, 360, 60],
          ["rr", 540, 120, 380, 360, 60],
          ["c", 460, 355, 24], ["c", 540, 355, 24],
          ["c", 500, 530, 30],
          ["l", 500, 500, 500, 445]
        ] },
      { "id" => "sink_single", "name" => "Single Kitchen Sink", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          ["rr", 80, 100, 440, 400, 70],
          ["c", 300, 300, 35],
          ["l", 300, 70, 300, 30],
          ["l", 270, 50, 330, 50]
        ] },
      { "id" => "cooktop", "name" => "Cooktop", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          *burner_prims(160, 175, 86),
          *burner_prims(440, 175, 68),
          *burner_prims(160, 455, 68),
          *burner_prims(440, 455, 86),
          ["c", 250, 55, 16], ["c", 310, 55, 16],
          ["c", 370, 55, 16], ["c", 430, 55, 16]
        ] },
      { "id" => "fridge", "name" => "Fridge", "cat" => "kitchen",
        "w" => 750, "d" => 750, "prims" => [
          ["r", 0, 0, 750, 750],
          ["r", 50, 70, 650, 630],
          ["l", 0, 90, 750, 90],
          ["r", 300, 30, 150, 40],
          ["c", 85, 130, 16], ["c", 665, 130, 16]
        ] },
      { "id" => "fridge_side_by_side", "name" => "Side-by-Side Fridge", "cat" => "kitchen",
        "w" => 1000, "d" => 750, "prims" => [
          ["r", 0, 0, 1000, 750],
          ["r", 50, 70, 900, 630],
          ["l", 500, 0, 500, 700],
          ["l", 0, 90, 1000, 90],
          ["l", 410, 130, 470, 130], ["l", 530, 130, 590, 130],
          ["r", 180, 180, 140, 260]
        ] },
      { "id" => "washer", "name" => "Washing Machine", "cat" => "kitchen",
        "w" => 600, "d" => 650, "prims" => [
          ["r", 0, 0, 600, 650],
          ["r", 35, 35, 530, 565],
          ["l", 0, 70, 600, 70], ["l", 0, 590, 600, 590],
          ["r", 150, 180, 300, 300],
          ["l", 400, 35, 400, 70]
        ] },
      { "id" => "dryer", "name" => "Tumble Dryer", "cat" => "kitchen",
        "w" => 600, "d" => 650, "prims" => [
          ["r", 0, 0, 600, 650],
          ["r", 35, 35, 530, 565],
          ["l", 0, 70, 600, 70], ["l", 0, 590, 600, 590],
          ["r", 120, 200, 360, 260],
          ["l", 200, 35, 200, 70],
          ["l", 120, 530, 480, 530]
        ] },
      { "id" => "washer_dryer_stack", "name" => "Stacked Washer / Dryer", "cat" => "kitchen",
        "w" => 700, "d" => 700, "prims" => [
          ["r", 0, 0, 700, 700],
          ["r", 50, 50, 600, 600],
          ["l", 0, 80, 700, 80], ["l", 0, 620, 700, 620],
          ["rr", 100, 175, 500, 350, 70],
          ["l", 100, 350, 600, 350],
          ["rr", 100, 525, 500, 150, 40]
        ] },
      { "id" => "washer_top_load", "name" => "Top-Load Washer", "cat" => "kitchen",
        "w" => 700, "d" => 700, "prims" => [
          ["r", 0, 0, 700, 700],
          ["r", 75, 75, 550, 450],
          ["r", 105, 105, 490, 390],
          ["l", 0, 560, 700, 560],
          ["c", 490, 625, 22], ["c", 555, 625, 22], ["c", 620, 625, 22]
        ] },
      { "id" => "ironing_board", "name" => "Ironing Board", "cat" => "kitchen",
        "w" => 450, "d" => 1600, "prims" => [
          *vertical_capsule(225, 50, 1550, 200),
          ["rr", 140, 1080, 170, 240, 60],
          ["l", 30, 820, 420, 820]
        ] },
      { "id" => "microwave", "name" => "Microwave", "cat" => "kitchen",
        "w" => 600, "d" => 450, "prims" => [
          ["r", 0, 0, 600, 450],
          ["r", 35, 35, 530, 380],
          ["l", 0, 70, 600, 70], ["l", 0, 400, 600, 400]
        ] },
      custom_card("base_cabinet"),
      custom_card("pantry"),
      { "id" => "cabinet_wall_600", "name" => "Wall Cabinet 600 x 350", "cat" => "kitchen",
        "w" => 600, "d" => 350, "prims" => [
          ["r", 0, 0, 600, 350],
          ["r", 30, 30, 540, 290],
          ["l", 30, 30, 570, 320], ["l", 570, 30, 30, 320]
        ] },
      { "id" => "cabinet_drawer_base_600", "name" => "Drawer Base Cabinet 600 x 600", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          ["r", 35, 35, 530, 530],
          ["l", 0, 70, 600, 70]
        ] },
      { "id" => "cabinet_sink_base_600", "name" => "Sink Base Cabinet 600 x 600", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          ["r", 55, 75, 490, 450],
          *horizontal_capsule(130, 470, 300, 120),
          ["c", 300, 475, 22]
        ] },
      { "id" => "cabinet_tall_appliance_600", "name" => "Tall Appliance Cabinet 600 x 600", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          ["r", 35, 35, 530, 530],
          ["rr", 180, 125, 240, 350, 60],
          ["l", 0, 70, 600, 70], ["l", 0, 535, 600, 535]
        ] },
      { "id" => "dishwasher_compact_457", "name" => "Compact Dishwasher 457 x 600", "cat" => "kitchen",
        "w" => 457, "d" => 600, "prims" => [
          ["r", 0, 0, 457, 600],
          ["r", 30, 35, 397, 530],
          ["l", 0, 70, 457, 70], ["l", 0, 550, 457, 550]
        ] },
      { "id" => "beverage_cooler_600", "name" => "Beverage Cooler 600 x 600", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          ["r", 35, 35, 530, 530],
          ["l", 0, 70, 600, 70],
          ["l", 120, 520, 480, 520], ["l", 120, 550, 480, 550]
        ] },
      { "id" => "kitchen_peninsula", "name" => "Kitchen Peninsula 2400 x 900", "cat" => "kitchen",
        "w" => 2400, "d" => 900, "prims" => [
          ["r", 0, 0, 2400, 900],
          ["r", 0, 250, 2400, 650],
          ["l", 600, 250, 600, 900], ["l", 1200, 250, 1200, 900],
          ["l", 1800, 250, 1800, 900], ["l", 0, 200, 2400, 200]
        ] },
      { "id" => "kitchen_island", "name" => "Kitchen Island", "cat" => "kitchen",
        "w" => 1800, "d" => 900, "prims" => [
          ["r", 0, 0, 1800, 900],
          ["r", 100, 100, 1600, 700],
          ["l", 600, 100, 600, 800],
          ["l", 1200, 100, 1200, 800],
          ["l", 0, 150, 1800, 150],
          *horizontal_capsule(200, 600, 450, 120),
          ["c", 1200, 450, 130],
          ["c", 1200, 450, 60]
        ] },
      { "id" => "range_oven", "name" => "Range / Oven", "cat" => "kitchen",
        "w" => 600, "d" => 650, "prims" => [
          ["r", 0, 0, 600, 650],
          *burner_prims(150, 160, 78),
          *burner_prims(450, 160, 64),
          *burner_prims(150, 410, 64),
          *burner_prims(450, 410, 78),
          ["l", 0, 540, 600, 540],
          ["l", 220, 595, 380, 595]
        ] },
      { "id" => "wall_oven", "name" => "Wall Oven", "cat" => "kitchen",
        "w" => 600, "d" => 650, "prims" => [
          ["r", 0, 0, 600, 650],
          ["r", 35, 35, 530, 580],
          ["rr", 180, 175, 240, 400, 60],
          ["l", 0, 70, 600, 70], ["l", 0, 600, 600, 600]
        ] },
      { "id" => "range_hood", "name" => "Range Hood", "cat" => "kitchen",
        "w" => 900, "d" => 600, "prims" => [
          ["r", 0, 0, 900, 600],
          ["l", 120, 80, 780, 80], ["l", 780, 80, 650, 500],
          ["l", 650, 500, 250, 500], ["l", 250, 500, 120, 80],
          ["c", 450, 300, 110],
          ["l", 200, 550, 700, 550]
        ] },
      { "id" => "dishwasher", "name" => "Dishwasher", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [
          ["r", 0, 0, 600, 600],
          ["r", 35, 35, 530, 530],
          ["l", 0, 70, 600, 70], ["l", 0, 550, 600, 550],
          ["l", 270, 70, 270, 110], ["l", 330, 70, 330, 110]
        ] },
      { "id" => "cabinet_corner", "name" => "Corner Base Cabinet", "cat" => "kitchen",
        "w" => 1000, "d" => 1000, "prims" => [
          ["l", 0, 0, 1000, 0], ["l", 1000, 0, 1000, 600],
          ["l", 1000, 600, 600, 600], ["l", 600, 600, 600, 1000],
          ["l", 600, 1000, 0, 1000], ["l", 0, 1000, 0, 0],
          ["l", 0, 0, 600, 600],
          ["a", 600, 600, 300, 180, 270]
        ] },
      { "id" => "freezer", "name" => "Chest Freezer", "cat" => "kitchen",
        "w" => 1000, "d" => 700, "prims" => [
          ["r", 0, 0, 1000, 700],
          ["r", 70, 70, 860, 560],
          ["l", 500, 70, 500, 630],
          ["l", 400, 580, 600, 580]
        ] },
      { "id" => "sink_utility", "name" => "Laundry Utility Sink", "cat" => "kitchen",
        "w" => 800, "d" => 650, "prims" => [
          ["r", 0, 0, 800, 650],
          ["r", 80, 80, 640, 470],
          ["c", 400, 315, 40],
          ["c", 350, 600, 22], ["c", 450, 600, 22]
        ] },

      # ----- Openings (generated above) -----------------------------------
      *DOOR_VARIANTS,
      custom_card("sliding_door"),
      custom_card("pocket_door"),
      { "id" => "window_fixed", "name" => "Fixed Window 1200", "cat" => "openings",
        "w" => 1200, "d" => 100, "prims" => [
          ["r", 0, 0, 1200, 150],
          ["l", 0, 50, 1200, 50], ["l", 0, 75, 1200, 75],
          ["l", 0, 100, 1200, 100]
        ] },
      { "id" => "window_double_hung", "name" => "Double-Hung Window 1200", "cat" => "openings",
        "w" => 1200, "d" => 200, "prims" => [
          ["r", 0, 0, 1200, 200],
          ["l", 0, 45, 1200, 45], ["l", 0, 100, 1200, 100],
          ["l", 0, 155, 1200, 155],
          ["l", 100, 45, 100, 155], ["l", 1100, 45, 1100, 155]
        ] },
      { "id" => "window_awning", "name" => "Awning Window 1200 + Projection", "cat" => "openings",
        "w" => 1200, "d" => 600, "prims" => [
          ["r", 0, 0, 1200, 150],
          ["l", 0, 75, 1200, 75],
          ["l", 50, 75, 50, 550], ["l", 1150, 75, 1150, 550],
          ["l", 50, 550, 1150, 550]
        ] },
      { "id" => "door_pivot", "name" => "Offset Pivot Door 1000", "cat" => "openings",
        "w" => 1000, "d" => 920, "prims" => [
          ["l", 0, 60, 1000, 60],
          ["l", 250, 60, 250, 1000],
          ["a", 250, 250, 190, 180, 270],
          ["a", 250, 60, 750, 0, 90],
          ["c", 250, 60, 20],
          ["l", 0, 0, 0, 120], ["l", 1000, 0, 1000, 120]
        ] },
      { "id" => "door_french_glazed", "name" => "Glazed French Doors 1800", "cat" => "openings",
        "w" => 1800, "d" => 960, "prims" => [
          ["l", 0, 0, 0, 900], ["a", 0, 0, 900, 0, 90],
          ["l", 1800, 0, 1800, 900], ["a", 1800, 0, 900, 90, 180],
          ["l", 50, 0, 50, 830], ["l", 1750, 0, 1750, 830],
          ["l", 0, 0, 1800, 0],
          ["l", 0, 0, 0, 40], ["l", 1800, 0, 1800, 40]
        ] },
      { "id" => "door_bifold", "name" => "Bifold Door 1200", "cat" => "openings",
        "w" => 1200, "d" => 318, "prims" => [
          ["l", 0, 0, 0, 150], ["l", 1200, 0, 1200, 150],
          ["l", 0, 0, 300, 300], ["l", 300, 300, 600, 0],
          ["l", 600, 0, 900, 300], ["l", 900, 300, 1200, 0],
          ["c", 300, 300, 18], ["c", 900, 300, 18],
          ["r", 0, 0, 40, 150], ["r", 1160, 0, 40, 150],
          ["l", 0, 150, 1200, 150]
        ] },
      { "id" => "door_barn", "name" => "Barn Door 1200", "cat" => "openings",
        "w" => 2400, "d" => 220, "prims" => [
          ["r", 0, 30, 1200, 110],
          ["l", 0, 190, 2400, 190],
          ["c", 200, 170, 20], ["c", 1000, 170, 20],
          ["l", 1200, 0, 1200, 150], ["l", 2400, 0, 2400, 150],
          ["l", 1200, 75, 2400, 75],
          ["l", 2000, 190, 1960, 180], ["l", 2000, 190, 1960, 200],
          ["l", 1800, 0, 1800, 30]
        ] },
      { "id" => "window_casement", "name" => "Casement Window 1200", "cat" => "openings",
        "w" => 1200, "d" => 600, "prims" => [
          ["r", 0, 0, 1200, 150],
          ["l", 600, 0, 600, 150],
          ["l", 0, 150, 300, 540],
          ["l", 1200, 150, 900, 540],
          ["c", 560, 100, 10], ["c", 640, 100, 10]
        ] },
      { "id" => "window_slider", "name" => "Sliding Window 2000", "cat" => "openings",
        "w" => 2000, "d" => 100, "prims" => [
          ["r", 0, 0, 40, 100], ["r", 1960, 0, 40, 100],
          ["r", 40, 56, 980, 24], ["l", 60, 68, 1000, 68],
          ["l", 410, 90, 650, 90], ["l", 650, 90, 625, 102], ["l", 650, 90, 625, 78],
          ["r", 980, 20, 980, 24], ["l", 1000, 32, 1940, 32]
        ] },

      # ----- Site / other -------------------------------------------------
      { "id" => "plant", "name" => "Potted Plant", "cat" => "site",
        "w" => 500, "d" => 500, "prims" => [
          *canopy_prims(250, 250, 228, 9),
          ["c", 250, 250, 52],
          ["b", 250, 250, 300, 340, 330, 400, 300, 440],
          ["b", 250, 250, 340, 280, 400, 290, 430, 250],
          ["b", 250, 250, 300, 160, 350, 110, 330, 80],
          ["b", 250, 250, 170, 190, 110, 150, 90, 100],
          ["b", 250, 250, 160, 300, 100, 330, 70, 320],
          ["b", 250, 250, 220, 350, 180, 410, 200, 445]
        ] },
      { "id" => "tree_lobed", "name" => "Tree — Lobed Canopy", "cat" => "site",
        "w" => 3000, "d" => 3000,
        "tags" => ["tree", "plant", "canopy", "landscaping", "garden", "site", "vegetation"],
        "prims" => [
          *canopy_prims(1500, 1500, 1380, 12),
          ["c", 1500, 1500, 85],
          ["l", 1500, 1585, 1610, 1900], ["l", 1500, 1585, 1320, 1860],
          ["l", 1585, 1500, 1930, 1560], ["l", 1420, 1435, 1130, 1210]
        ] },
      { "id" => "tree_radial", "name" => "Tree — Branch Star", "cat" => "site",
        "w" => 2800, "d" => 2800,
        "tags" => ["tree", "plant", "branches", "landscaping", "garden", "site", "vegetation"],
        "prims" => radial_tree_prims(1400, 1400, 1330) },
      { "id" => "tree_segmented", "name" => "Tree — Segmented", "cat" => "site",
        "w" => 2400, "d" => 2400,
        "tags" => ["tree", "plant", "umbrella", "landscaping", "garden", "site", "vegetation"],
        "prims" => segmented_tree_prims(1200, 1200, 1140) },
      { "id" => "palm_plan", "name" => "Palm Tree", "cat" => "site",
        "w" => 2600, "d" => 2600,
        "tags" => ["palm", "tree", "plant", "tropical", "landscaping", "garden", "site", "vegetation"],
        "prims" => palm_prims(1300, 1300, 1240, 9) },
      { "id" => "car", "name" => "Sedan Car", "cat" => "site",
        "w" => 1800, "d" => 4600, "prims" => [
          *car_shell_prims(1800, 4600),
          ["rr", 290, 1450, 1220, 1720, 300],
          ["l", 340, 3170, 250, 3540], ["l", 1460, 3170, 1550, 3540],
          ["b", 250, 3540, 700, 3660, 1100, 3660, 1550, 3540],
          ["b", 210, 4030, 700, 4140, 1100, 4140, 1590, 4030],
          ["l", 340, 1450, 260, 1080], ["l", 1460, 1450, 1540, 1080],
          ["b", 260, 1080, 700, 960, 1100, 960, 1540, 1080],
          ["b", 240, 630, 700, 540, 1100, 540, 1560, 630],
          *car_mirrors_prims(1800, 3280),
          *car_detail_prims(1800, 4600)
        ] },
      { "id" => "car_compact", "name" => "Compact Hatchback", "cat" => "site",
        "w" => 1750, "d" => 4000, "tags" => ["car", "compact car", "small car", "hatchback", "city car", "vehicle", "parking"],
        "prims" => [
          *car_shell_prims(1750, 4000),
          ["rr", 280, 1250, 1190, 1650, 300],
          ["l", 330, 2900, 240, 3260], ["l", 1420, 2900, 1510, 3260],
          ["b", 240, 3260, 700, 3380, 1050, 3380, 1510, 3260],
          ["b", 200, 3600, 700, 3700, 1050, 3700, 1550, 3600],
          ["l", 330, 1250, 270, 950], ["l", 1420, 1250, 1480, 950],
          ["b", 270, 950, 700, 850, 1050, 850, 1480, 950],
          ["b", 230, 430, 700, 350, 1050, 350, 1520, 430],
          *car_mirrors_prims(1750, 3010),
          *car_detail_prims(1750, 4000)
        ] },
      { "id" => "car_suv", "name" => "Large SUV", "cat" => "site",
        "w" => 1950, "d" => 4800, "tags" => ["car", "suv", "large car", "sport utility vehicle", "4x4", "vehicle", "parking"],
        "prims" => [
          *car_shell_prims(1950, 4800),
          ["rr", 280, 950, 1390, 2450, 320],
          ["l", 430, 1050, 430, 3300], ["l", 1520, 1050, 1520, 3300],
          ["l", 330, 3400, 250, 3760], ["l", 1620, 3400, 1700, 3760],
          ["b", 250, 3760, 750, 3880, 1200, 3880, 1700, 3760],
          ["b", 220, 4160, 750, 4260, 1200, 4260, 1730, 4160],
          ["l", 330, 950, 280, 700], ["l", 1620, 950, 1670, 700],
          ["b", 280, 700, 750, 610, 1200, 610, 1670, 700],
          *car_mirrors_prims(1950, 3650),
          *car_detail_prims(1950, 4800)
        ] },
      { "id" => "car_pickup", "name" => "Pickup Truck", "cat" => "site",
        "w" => 2000, "d" => 5400, "tags" => ["car", "pickup", "pickup truck", "ute", "truck", "large car", "vehicle", "parking"],
        "prims" => [
          *car_shell_prims(2000, 5400),
          ["rr", 250, 250, 1500, 1850, 60],
          ["rr", 340, 340, 1320, 1670, 45],
          ["l", 250, 2250, 1750, 2250],
          ["rr", 320, 2400, 1360, 1300, 220],
          ["l", 370, 3700, 290, 4030], ["l", 1630, 3700, 1710, 4030],
          ["b", 290, 4030, 750, 4150, 1250, 4150, 1710, 4030],
          ["b", 250, 4460, 750, 4570, 1250, 4570, 1750, 4460],
          *car_mirrors_prims(2000, 3920),
          *car_detail_prims(2000, 5400)
        ] },
      { "id" => "car_panel_van", "name" => "Panel Van", "cat" => "site",
        "w" => 2050, "d" => 5200, "tags" => ["car", "panel van", "cargo van", "delivery van", "large car", "commercial vehicle", "vehicle", "parking"],
        "prims" => [
          *car_shell_prims(2050, 5200),
          ["rr", 260, 350, 1530, 3150, 120],
          ["l", 1025, 380, 1025, 3470],
          ["l", 310, 3500, 260, 3830], ["l", 1740, 3500, 1790, 3830],
          ["b", 260, 3830, 750, 3960, 1300, 3960, 1790, 3830],
          ["b", 300, 4560, 750, 4650, 1300, 4650, 1750, 4560],
          *car_mirrors_prims(2050, 3900),
          *car_detail_prims(2050, 5200)
        ] },
      { "id" => "car_sports", "name" => "Sports Car", "cat" => "site",
        "w" => 1900, "d" => 4400, "tags" => ["car", "sports car", "coupe", "performance car", "low car", "vehicle", "parking"],
        "prims" => [
          *car_shell_prims(1900, 4400),
          ["rr", 420, 1500, 1060, 1300, 320],
          ["l", 470, 2800, 380, 3200], ["l", 1430, 2800, 1520, 3200],
          ["b", 380, 3200, 750, 3330, 1150, 3330, 1520, 3200],
          ["b", 300, 3650, 750, 3760, 1150, 3760, 1600, 3650],
          ["l", 470, 1500, 400, 1200], ["l", 1430, 1500, 1500, 1200],
          ["b", 400, 1200, 750, 1100, 1150, 1100, 1500, 1200],
          ["b", 280, 520, 750, 430, 1150, 430, 1620, 520],
          *car_mirrors_prims(1900, 3130),
          *car_detail_prims(1900, 4400)
        ] },
      { "id" => "scooter", "name" => "Small Scooter", "cat" => "site",
        "w" => 700, "d" => 1900, "tags" => ["scooter", "small scooter", "motorbike", "motorcycle", "moped", "two wheel vehicle", "parking"],
        "prims" => [
          *vertical_capsule(350, 130, 730, 55),
          *vertical_capsule(350, 1290, 1830, 55),
          ["b", 350, 1830, 205, 1720, 128, 1400, 138, 1090],
          ["b", 138, 1090, 150, 820, 172, 560, 210, 380],
          ["l", 210, 380, 490, 380],
          ["b", 490, 380, 528, 560, 550, 820, 562, 1090],
          ["b", 562, 1090, 572, 1400, 495, 1720, 350, 1830],
          ["a", 350, 1470, 205, 190, 350],
          ["rr", 215, 950, 270, 320, 70],
          *vertical_capsule(350, 500, 800, 95),
          ["l", 105, 1660, 595, 1660],
          ["c", 88, 1665, 28], ["c", 612, 1665, 28],
          ["l", 130, 1660, 90, 1730], ["l", 570, 1660, 610, 1730],
          ["c", 80, 1742, 24], ["c", 620, 1742, 24],
          ["l", 350, 1620, 350, 1790]
        ] },
      { "id" => "motorcycle_standard", "name" => "Standard Motorcycle", "cat" => "site",
        "w" => 800, "d" => 2200, "tags" => ["motorcycle", "standard motorcycle", "motorbike", "street bike", "two wheel vehicle", "parking"],
        "prims" => [
          *vertical_capsule(400, 130, 730, 66),
          *vertical_capsule(400, 1470, 2070, 62),
          ["b", 400, 2060, 235, 1870, 205, 1500, 235, 1250],
          ["b", 235, 1250, 245, 1040, 255, 860, 255, 680],
          ["b", 255, 680, 255, 520, 265, 400, 290, 280],
          ["l", 290, 280, 510, 280],
          ["b", 510, 280, 535, 400, 545, 520, 545, 680],
          ["b", 545, 680, 545, 860, 555, 1040, 565, 1250],
          ["b", 565, 1250, 595, 1500, 565, 1870, 400, 2060],
          ["e", 400, 1250, 120, 170],
          *vertical_capsule(400, 500, 1000, 105),
          ["l", 120, 1560, 680, 1560],
          ["c", 105, 1565, 30], ["c", 695, 1565, 30],
          ["l", 145, 1560, 100, 1630], ["l", 655, 1560, 700, 1630],
          ["c", 92, 1642, 26], ["c", 708, 1642, 26],
          ["l", 400, 1530, 400, 2010]
        ] },
      { "id" => "motorcycle_touring", "name" => "Touring / Cruiser Motorcycle", "cat" => "site",
        "w" => 1000, "d" => 2600, "tags" => ["motorcycle", "touring motorcycle", "cruiser motorcycle", "large motorcycle", "motorbike", "two wheel vehicle", "parking"],
        "prims" => [
          *vertical_capsule(500, 130, 730, 72),
          *vertical_capsule(500, 1870, 2470, 68),
          ["b", 500, 2460, 300, 2250, 250, 1800, 285, 1560],
          ["b", 285, 1560, 300, 1330, 310, 1150, 305, 950],
          ["b", 305, 950, 300, 760, 315, 560, 345, 380],
          ["l", 345, 380, 655, 380],
          ["b", 655, 380, 685, 560, 700, 760, 695, 950],
          ["b", 695, 950, 690, 1150, 700, 1330, 715, 1560],
          ["b", 715, 1560, 750, 1800, 700, 2250, 500, 2460],
          ["b", 345, 2100, 300, 1950, 300, 1830, 340, 1700],
          ["b", 655, 2100, 700, 1950, 700, 1830, 660, 1700],
          ["e", 500, 1400, 135, 185],
          *vertical_capsule(500, 500, 1130, 110),
          ["r", 60, 500, 190, 620], ["r", 750, 500, 190, 620],
          ["l", 150, 1620, 850, 1620],
          ["c", 130, 1625, 32], ["c", 870, 1625, 32],
          ["l", 175, 1620, 130, 1690], ["l", 825, 1620, 870, 1690],
          ["c", 120, 1700, 28], ["c", 880, 1700, 28],
          ["l", 500, 1580, 500, 2420]
        ] },
      { "id" => "motorcycle_sport", "name" => "Sport Motorcycle", "cat" => "site",
        "w" => 800, "d" => 2250, "tags" => ["motorcycle", "sport motorcycle", "sport bike", "motorbike", "performance motorcycle", "two wheel vehicle", "parking"],
        "prims" => [
          *vertical_capsule(400, 130, 730, 64),
          *vertical_capsule(400, 1520, 2120, 60),
          ["b", 400, 2130, 265, 1990, 225, 1720, 250, 1500],
          ["b", 250, 1500, 262, 1300, 268, 1120, 262, 940],
          ["b", 262, 940, 258, 860, 265, 800, 285, 770],
          ["l", 285, 770, 515, 770],
          ["b", 515, 770, 535, 800, 542, 860, 538, 940],
          ["b", 538, 940, 532, 1120, 538, 1300, 550, 1500],
          ["b", 550, 1500, 575, 1720, 535, 1990, 400, 2130],
          ["e", 400, 1900, 125, 160],
          ["e", 400, 1330, 112, 160],
          ["rr", 310, 820, 180, 320, 60],
          ["l", 320, 1560, 480, 1560],
          ["l", 400, 1580, 400, 2040],
          ["l", 245, 1760, 195, 1820], ["l", 555, 1760, 605, 1820],
          ["c", 186, 1832, 20], ["c", 614, 1832, 20]
        ] },
      { "id" => "bicycle", "name" => "Bicycle", "cat" => "site",
        "w" => 650, "d" => 1800, "tags" => ["bicycle", "bike", "cycle", "pedal bike", "two wheel vehicle", "parking"],
        "prims" => [
          *vertical_capsule(325, 0, 700, 25), *vertical_capsule(325, 1100, 1800, 25),
          ["l", 325, 580, 210, 980], ["l", 210, 980, 325, 1220],
          ["l", 325, 1220, 440, 980], ["l", 440, 980, 325, 580],
          ["l", 210, 980, 440, 980], ["c", 325, 900, 70],
          ["l", 325, 900, 140, 900], ["l", 325, 900, 510, 900],
          ["l", 325, 1200, 325, 1370], ["l", 90, 1370, 560, 1370],
          ["c", 65, 1390, 35], ["c", 585, 1390, 35],
          ["l", 235, 720, 415, 720]
        ] },
      # ----- Catalog additions (drawn in symbol_design.rb) ----------------
      { "id" => "dressing_table", "name" => "Dressing Table + Stool", "cat" => "bedroom",
        "w" => 1100, "d" => 900, "prims" => [["r", 0, 450, 1100, 450], ["c", 550, 235, 190]] },
      { "id" => "piano_upright", "name" => "Upright Piano + Bench", "cat" => "living",
        "w" => 1500, "d" => 1000, "prims" => [["r", 0, 580, 1500, 420], ["r", 370, 30, 760, 340]] },
      { "id" => "piano_grand", "name" => "Grand Piano + Bench", "cat" => "living",
        "w" => 1500, "d" => 2300, "prims" => [["r", 0, 600, 1500, 1700], ["r", 370, 100, 760, 360]] },
      { "id" => "rug_round", "name" => "Round Rug 2000", "cat" => "living",
        "w" => 2000, "d" => 2000, "prims" => [["c", 1000, 1000, 1000]] },
      { "id" => "sideboard", "name" => "Sideboard / Buffet", "cat" => "dining",
        "w" => 1800, "d" => 450, "prims" => [["r", 0, 0, 1800, 450]] },
      { "id" => "water_heater", "name" => "Water Heater", "cat" => "kitchen",
        "w" => 600, "d" => 600, "prims" => [["c", 300, 300, 290]] },
      { "id" => "wall", "name" => "Wall", "cat" => "openings",
        "w" => 3000, "d" => 200, "prims" => [["r", 0, 0, 3000, 200]] },
      { "id" => "stair_straight", "name" => "Straight Stair 1000", "cat" => "openings",
        "w" => 1000, "d" => 3900, "prims" => [["r", 0, 0, 1000, 3900]] },
      { "id" => "stair_l", "name" => "L-Shaped Stair 1000 + Landing", "cat" => "openings",
        "w" => 2820, "d" => 2820, "prims" => [["r", 0, 0, 1000, 2820], ["r", 1000, 1820, 1820, 1000]] },
      { "id" => "stair_u", "name" => "U-Shaped Stair 1000 + Half Landing", "cat" => "openings",
        "w" => 2100, "d" => 2820, "prims" => [["r", 0, 0, 1000, 1820], ["r", 0, 1820, 2100, 1000], ["r", 1100, 0, 1000, 1820]] },
      { "id" => "stair_spiral", "name" => "Spiral Stair 1600", "cat" => "openings",
        "w" => 1600, "d" => 1600, "prims" => [["c", 800, 800, 780]] },
      { "id" => "garage_door_2400", "name" => "Garage Door 2400", "cat" => "openings",
        "w" => 2400, "d" => 2350, "prims" => [["r", 0, 105, 2400, 45]] },
      { "id" => "garage_door_4800", "name" => "Garage Door 4800", "cat" => "openings",
        "w" => 4800, "d" => 2350, "prims" => [["r", 0, 105, 4800, 45]] },
      { "id" => "ac_condenser", "name" => "AC Condenser Unit", "cat" => "site",
        "w" => 900, "d" => 900, "prims" => [["r", 0, 0, 900, 900]] },
      { "id" => "ac_wall_split", "name" => "Wall-Mounted Split AC 820", "cat" => "site",
        "w" => 820, "d" => 215, "prims" => [["r", 0, 0, 820, 215]] },
      { "id" => "ac_cassette_4way", "name" => "4-Way Ceiling Cassette AC 950", "cat" => "site",
        "w" => 950, "d" => 950, "prims" => [["r", 0, 0, 950, 950]] },
      { "id" => "ac_cassette_4way_mini", "name" => "Mini 4-Way Ceiling Cassette AC 620", "cat" => "site",
        "w" => 620, "d" => 620, "prims" => [["r", 0, 0, 620, 620]] },
      { "id" => "ac_cassette_1way", "name" => "1-Way Ceiling Cassette AC 1200", "cat" => "site",
        "w" => 1200, "d" => 460, "prims" => [["r", 0, 0, 1200, 460]] },
      { "id" => "hot_tub", "name" => "Hot Tub 2200", "cat" => "site",
        "w" => 2200, "d" => 2200, "prims" => [["r", 0, 0, 2200, 2200]] },
      { "id" => "patio_umbrella", "name" => "Patio Umbrella 2700", "cat" => "site",
        "w" => 2700, "d" => 2700, "prims" => [["c", 1350, 1350, 1340]] },
      { "id" => "wheelie_bin", "name" => "Wheelie Bin 240 L", "cat" => "site",
        "w" => 580, "d" => 740, "prims" => [["r", 0, 0, 580, 740]] },
      { "id" => "pool_table", "name" => "Pool Table 8 ft", "cat" => "living",
        "w" => 2540, "d" => 1420, "prims" => [["r", 0, 0, 2540, 1420]] },
      { "id" => "table_tennis", "name" => "Table Tennis Table", "cat" => "living",
        "w" => 2740, "d" => 1525, "prims" => [["r", 0, 0, 2740, 1525]] },
      { "id" => "treadmill", "name" => "Treadmill", "cat" => "living",
        "w" => 900, "d" => 2000, "prims" => [["r", 0, 0, 900, 2000]] },
      { "id" => "sun_lounger", "name" => "Sun Lounger", "cat" => "site",
        "w" => 700, "d" => 2000, "prims" => [["r", 0, 0, 700, 2000]] },
      { "id" => "sun_lounger_pair", "name" => "Sun Loungers — Pair + Side Table", "cat" => "site",
        "w" => 2050, "d" => 2000, "prims" => [["r", 0, 0, 700, 2000], ["r", 1350, 0, 700, 2000]] },
      { "id" => "banquet_round_8", "name" => "Banquet Round 1525 - 8 Seats", "cat" => "dining",
        "w" => 2325, "d" => 2325, "prims" => [["c", 1162.5, 1162.5, 762.5]] },
      { "id" => "banquet_round_10", "name" => "Banquet Round 1830 - 10 Seats", "cat" => "dining",
        "w" => 2630, "d" => 2630, "prims" => [["c", 1315, 1315, 915]] },
      { "id" => "banquet_rect_6", "name" => "Banquet Table 1830 x 760 - 6 Seats", "cat" => "dining",
        "w" => 1830, "d" => 1560, "prims" => [["r", 0, 400, 1830, 760]] },
      { "id" => "banquet_rect_8", "name" => "Banquet Table 2440 x 760 - 8 Seats", "cat" => "dining",
        "w" => 2440, "d" => 1560, "prims" => [["r", 0, 400, 2440, 760]] },
      { "id" => "cocktail_table", "name" => "Cocktail Table 760 (Standing)", "cat" => "dining",
        "w" => 760, "d" => 760, "prims" => [["c", 380, 380, 380]] },
      { "id" => "pool_rect", "name" => "Swimming Pool 8000 x 4000", "cat" => "site",
        "w" => 8000, "d" => 4000, "prims" => [["r", 0, 0, 8000, 4000]] },
      { "id" => "pool_lap", "name" => "Lap Pool 13000 x 3100", "cat" => "site",
        "w" => 13000, "d" => 3100, "prims" => [["r", 0, 0, 13000, 3100]] },
      { "id" => "pool_plunge", "name" => "Plunge Pool 3000 x 2500", "cat" => "site",
        "w" => 3000, "d" => 2500, "prims" => [["r", 0, 0, 3000, 2500]] },
      { "id" => "pool_kidney", "name" => "Kidney Pool 7500 x 4500", "cat" => "site",
        "w" => 7500, "d" => 4500, "prims" => [["e", 3750, 2250, 3750, 2250]] },
      { "id" => "garden_bed_linear", "name" => "Linear Garden Bed 4000 x 1000", "cat" => "site",
        "w" => 4000, "d" => 1000, "prims" => [["r", 0, 0, 4000, 1000]] },
      { "id" => "kitchen_linear_2400", "name" => "Linear Kitchen 2400 — Compact", "cat" => "kitchen",
        "w" => 2400, "d" => 600, "prims" => [["r", 0, 0, 2400, 600]] },
      { "id" => "kitchen_linear_3000", "name" => "Linear Kitchen 3000", "cat" => "kitchen",
        "w" => 3000, "d" => 600, "prims" => [["r", 0, 0, 3000, 600]] },
      { "id" => "kitchen_linear_4200", "name" => "Linear Kitchen 4200 + Oven Tower", "cat" => "kitchen",
        "w" => 4200, "d" => 600, "prims" => [["r", 0, 0, 4200, 600]] },
      # ----- Catalog expansion, September 2026 (drawn in symbol_design.rb) --
      { "id" => "kitchen_l_3000", "name" => "L-Shaped Kitchen 3000 x 2400", "cat" => "kitchen",
        "w" => 3000, "d" => 2400, "prims" => [["r", 0, 0, 3000, 2400]] },
      { "id" => "kitchen_u_3000", "name" => "U-Shaped Kitchen 3000 x 2700", "cat" => "kitchen",
        "w" => 3000, "d" => 2700, "prims" => [["r", 0, 0, 3000, 2700]] },
      { "id" => "kitchen_galley_3000", "name" => "Galley Kitchen 3000 x 2400", "cat" => "kitchen",
        "w" => 3000, "d" => 2400, "prims" => [["r", 0, 0, 3000, 2400]] },
      { "id" => "boiler", "name" => "Wall-Hung Boiler", "cat" => "kitchen",
        "w" => 450, "d" => 350, "prims" => [["r", 0, 0, 450, 350]] },
      { "id" => "furnace", "name" => "Furnace / Air Handler", "cat" => "kitchen",
        "w" => 600, "d" => 750, "prims" => [["r", 0, 0, 600, 750]] },
      { "id" => "towel_radiator", "name" => "Towel Radiator 500", "cat" => "bathroom",
        "w" => 500, "d" => 100, "prims" => [["r", 0, 0, 500, 100]] },
      { "id" => "lift", "name" => "Passenger Lift 1700 x 2000 (Shaft)", "cat" => "openings",
        "w" => 1700, "d" => 2000, "prims" => [["r", 0, 0, 1700, 2000]] },
      { "id" => "ramp", "name" => "Accessible Ramp 1200 x 7500 (1:12)", "cat" => "openings",
        "w" => 1200, "d" => 7500, "prims" => [["r", 0, 0, 1200, 7500]] },
      { "id" => "stair_winder", "name" => "L-Shaped Stair 1000 + Winders", "cat" => "openings",
        "w" => 2820, "d" => 2820, "prims" => [["r", 0, 0, 2820, 2820]] },
      { "id" => "window_bay", "name" => "Bay Window 2400", "cat" => "openings",
        "w" => 2400, "d" => 600, "prims" => [["r", 0, 0, 2400, 600]] },
      { "id" => "window_corner", "name" => "Corner Window 1200 x 1200", "cat" => "openings",
        "w" => 1200, "d" => 1200, "prims" => [["r", 0, 0, 1200, 1200]] },
      { "id" => "opening_cased", "name" => "Cased Opening / Archway 1000", "cat" => "openings",
        "w" => 1000, "d" => 100, "prims" => [["r", 0, 0, 1000, 100]] },
      { "id" => "radiator", "name" => "Radiator 1000", "cat" => "site",
        "w" => 1000, "d" => 100, "prims" => [["r", 0, 0, 1000, 100]] },
      { "id" => "garden_bench", "name" => "Garden Bench 1500", "cat" => "site",
        "w" => 1500, "d" => 600, "prims" => [["r", 0, 0, 1500, 600]] },
      { "id" => "outdoor_dining_6", "name" => "Outdoor Dining Set - 6 Seats", "cat" => "site",
        "w" => 1800, "d" => 1700, "prims" => [["r", 0, 0, 1800, 1700]] },
      { "id" => "bbq_grill", "name" => "BBQ Grill", "cat" => "site",
        "w" => 1300, "d" => 600, "prims" => [["r", 0, 0, 1300, 600]] },
      { "id" => "fire_pit", "name" => "Fire Pit 1000", "cat" => "site",
        "w" => 1000, "d" => 1000, "prims" => [["r", 0, 0, 1000, 1000]] },
      { "id" => "shrub", "name" => "Shrub 1000", "cat" => "site",
        "w" => 1000, "d" => 1000, "prims" => [["r", 0, 0, 1000, 1000]] },
      { "id" => "hedge", "name" => "Clipped Hedge 3000 x 600", "cat" => "site",
        "w" => 3000, "d" => 600, "prims" => [["r", 0, 0, 3000, 600]] },
      { "id" => "parking_bay", "name" => "Parking Bay 2500 x 5000", "cat" => "site",
        "w" => 2500, "d" => 5000, "prims" => [["r", 0, 0, 2500, 5000]] },
      { "id" => "parking_accessible", "name" => "Accessible Parking Bay 3600 x 5000", "cat" => "site",
        "w" => 3600, "d" => 5000, "prims" => [["r", 0, 0, 3600, 5000]] },
      { "id" => "ev_charger", "name" => "EV Charger (Wall Box)", "cat" => "site",
        "w" => 400, "d" => 300, "prims" => [["r", 0, 0, 400, 300]] },
      { "id" => "garden_shed", "name" => "Garden Shed 2400 x 1800", "cat" => "site",
        "w" => 2400, "d" => 1800, "prims" => [["r", 0, 0, 2400, 1800]] },
      { "id" => "trampoline", "name" => "Trampoline 3000", "cat" => "site",
        "w" => 3000, "d" => 3000, "prims" => [["r", 0, 0, 3000, 3000]] },
      { "id" => "meeting_round_4", "name" => "Meeting Table - Round, 4 Seats", "cat" => "office",
        "w" => 1900, "d" => 1900, "prims" => [["r", 0, 0, 1900, 1900]] },
      { "id" => "lockers", "name" => "Lockers 1200 (4 Doors)", "cat" => "office",
        "w" => 1200, "d" => 500, "prims" => [["r", 0, 0, 1200, 500]] },
      { "id" => "storage_cabinet", "name" => "Storage Cabinet 1000 x 450", "cat" => "office",
        "w" => 1000, "d" => 450, "prims" => [["r", 0, 0, 1000, 450]] },
      { "id" => "phone_booth", "name" => "Phone Booth 1000 x 1000", "cat" => "office",
        "w" => 1000, "d" => 1000, "prims" => [["r", 0, 0, 1000, 1000]] },
      { "id" => "server_rack", "name" => "Server Rack 600 x 1000", "cat" => "office",
        "w" => 600, "d" => 1000, "prims" => [["r", 0, 0, 600, 1000]] },
      { "id" => "booth_4", "name" => "Booth - 4 Seats", "cat" => "dining",
        "w" => 1200, "d" => 1850, "prims" => [["r", 0, 0, 1200, 1850]] },
      { "id" => "dining_bench_6", "name" => "Dining Set - Benches, 6 Seats", "cat" => "dining",
        "w" => 1800, "d" => 1700, "prims" => [["r", 0, 0, 1800, 1700]] },
      { "id" => "dining_bench_chairs_6", "name" => "Dining Set - Bench + Three Chairs", "cat" => "dining",
        "w" => 2000, "d" => 1800 },
      { "id" => "bar_counter_4", "name" => "Bar Counter + 4 Stools", "cat" => "dining",
        "w" => 2400, "d" => 1050, "prims" => [["r", 0, 0, 2400, 1050]] },
      { "id" => "exercise_bike", "name" => "Exercise Bike", "cat" => "living",
        "w" => 600, "d" => 1200, "prims" => [["r", 0, 0, 600, 1200]] },
      { "id" => "rowing_machine", "name" => "Rowing Machine", "cat" => "living",
        "w" => 600, "d" => 2400, "prims" => [["r", 0, 0, 600, 2400]] },
      { "id" => "weight_bench", "name" => "Weight Bench + Barbell", "cat" => "living",
        "w" => 1600, "d" => 1300, "prims" => [["r", 0, 0, 1600, 1300]] },
      { "id" => "north_arrow", "name" => "North Arrow", "cat" => "annotation",
        "w" => 800, "d" => 1000, "prims" => [["r", 0, 0, 800, 1000]] },
      { "id" => "scale_bar", "name" => "Scale Bar 5 m", "cat" => "annotation",
        "w" => 5000, "d" => 250, "prims" => [["r", 0, 0, 5000, 250]] },
      { "id" => "section_marker", "name" => "Section Marker", "cat" => "annotation",
        "w" => 600, "d" => 850, "prims" => [["r", 0, 0, 600, 850]] },
      { "id" => "bath_linear_3000", "name" => "Bathroom 3000 x 1500 — Basin, WC + Shower", "cat" => "bathroom",
        "w" => 3000, "d" => 1500, "prims" => [["r", 0, 0, 3000, 1500]] },
      { "id" => "bath_square_2000", "name" => "Bathroom 2000 x 2000 — Corner Shower", "cat" => "bathroom",
        "w" => 2000, "d" => 2000, "prims" => [["r", 0, 0, 2000, 2000]] },
      { "id" => "pool_equipment_pad", "name" => "Pool Equipment Pad — Pump, Filter + Heat Pump", "cat" => "site",
        "w" => 3400, "d" => 1200, "prims" => [["r", 0, 0, 3400, 1200]] },
      { "id" => "pool_pump", "name" => "Pool Pump", "cat" => "site",
        "w" => 700, "d" => 350, "prims" => [["r", 0, 0, 700, 350]] },
      { "id" => "pool_filter_sand", "name" => "Pool Sand Filter", "cat" => "site",
        "w" => 600, "d" => 600, "prims" => [["r", 0, 0, 600, 600]] },
      { "id" => "pool_filter_cartridge", "name" => "Pool Cartridge Filter", "cat" => "site",
        "w" => 500, "d" => 500, "prims" => [["r", 0, 0, 500, 500]] },
      { "id" => "pool_heat_pump", "name" => "Pool Heat Pump", "cat" => "site",
        "w" => 1000, "d" => 450, "prims" => [["r", 0, 0, 1000, 450]] },
      { "id" => "pool_heater_gas", "name" => "Pool Gas Heater", "cat" => "site",
        "w" => 650, "d" => 550, "prims" => [["r", 0, 0, 650, 550]] }
    ].map do |block|
      tags = BLOCK_TAGS[block["id"]]
      tagged = tags ? block.merge("tags" => tags) : block
      tagged = draft_symbol(tagged)
      composed = if NIGHTSTAND_BED_IDS.include?(tagged["id"])
        with_nightstands(tagged)
      elsif BUNDLED_SET_ITEMS.key?(tagged["id"])
        with_preset_metadata(tagged, BUNDLED_SET_ITEMS[tagged["id"]])
      else
        tagged
      end
      draft_linework(composed)
    end.freeze
  end
end
