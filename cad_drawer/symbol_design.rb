# Plan Crafter drafting standard. Dimensions are millimetres, Y up, and the
# back of every object (the wall side) is at y = d. Applied only to built-in
# catalog blocks and built-in parametric generators; personal and imported
# geometry is never restyled or rewritten.
#
# The standard, in short:
#   * Two pens plus hidden lines. "normal" draws every object outline and its
#     primary parts; "thin" draws secondary detail (cushion backs, bedding
#     folds, inner rims, hangers, drains). Simple drawing detail drops "thin".
#     "dashed" is for anything above or below the cut plane and for swings.
#   * Soft furniture has rounded outer corners; timber casework, appliances
#     and walls stay square with a 25 mm inner top edge.
#   * Parts abut or nest, they never cross. Components are line work without
#     fills, so an outline running through a cushion would read as a seam.
#   * Planning geometry (clearances, door swing radii, footprints) is exact.
module Demchenko
  module CadDrawer
    SYMBOL_DESIGN_EDITION = "plan-crafter-2026-09-25".freeze
    CLEARANCE_SYMBOLS = %w[toilet_accessible accessible_clear_floor
      accessible_turning_circle shower_accessible_transfer shower_accessible_roll_in
      bathtub_accessible_clearance lavatory_accessible].freeze
    DRAFT_ARITY = { "l" => 5, "r" => 5, "c" => 4, "a" => 6, "e" => 5, "rr" => 6, "b" => 9 }.freeze

    # ------------------------------------------------------------------
    # Pens and primitives
    # ------------------------------------------------------------------

    def self.scale_bar_name(w)
      "Scale Bar #{dimension_label(w / 1000.0)} m"
    end

    def self.draft_line(x1, y1, x2, y2, pen = "thin")
      ["l", x1, y1, x2, y2, pen]
    end

    def self.pen_line(x1, y1, x2, y2, pen = "normal")
      ["l", x1, y1, x2, y2, pen]
    end

    def self.pen_rect(x, y, w, h, pen = "normal")
      ["r", x, y, w, h, pen]
    end

    # Corner radii are clamped so narrow parametric sizes stay valid.
    def self.pen_round(x, y, w, h, r, pen = "normal")
      r = [[r.to_f, 0.0].max, w / 2.0, h / 2.0].min
      r >= 0.5 ? ["rr", x, y, w, h, r, pen] : ["r", x, y, w, h, pen]
    end

    def self.pen_circle(cx, cy, r, pen = "normal")
      ["c", cx, cy, r, pen]
    end

    def self.pen_ellipse(cx, cy, rx, ry, pen = "normal")
      ["e", cx, cy, rx, ry, pen]
    end

    def self.pen_arc(cx, cy, r, a1, a2, pen = "normal")
      ["a", cx, cy, r, a1, a2, pen]
    end

    def self.pen_curve(x1, y1, x2, y2, x3, y3, x4, y4, pen = "normal")
      ["b", x1, y1, x2, y2, x3, y3, x4, y4, pen]
    end

    # Adds a pen to primitives from the shared capsule helpers.
    def self.styled(prims, pen)
      prims.map { |q| q.length == DRAFT_ARITY[q[0]] ? q + [pen] : q }
    end

    def self.moved(prims, dx, dy)
      prims.map { |q| translate_primitive(q, dx, dy) }
    end

    # A box whose listed corners ("bl", "br", "tr", "tl") are rounded and the
    # rest square, so a sofa arm can round outward and meet the seat deck on
    # a straight inner edge.
    def self.soft_box(x, y, w, h, r, corners, pen = "normal")
      r = [[r.to_f, 0.0].max, w / 2.0, h / 2.0].min
      bl = corners.include?("bl") ? r : 0.0
      br = corners.include?("br") ? r : 0.0
      tr = corners.include?("tr") ? r : 0.0
      tl = corners.include?("tl") ? r : 0.0
      p = []
      p << pen_line(x + bl, y, x + w - br, y, pen) if w - bl - br > 0.01
      p << pen_arc(x + w - br, y + br, br, 270, 360, pen) if br > 0
      p << pen_line(x + w, y + br, x + w, y + h - tr, pen) if h - br - tr > 0.01
      p << pen_arc(x + w - tr, y + h - tr, tr, 0, 90, pen) if tr > 0
      p << pen_line(x + w - tr, y + h, x + tl, y + h, pen) if w - tl - tr > 0.01
      p << pen_arc(x + tl, y + h - tl, tl, 90, 180, pen) if tl > 0
      p << pen_line(x, y + h - tl, x, y + bl, pen) if h - tl - bl > 0.01
      p << pen_arc(x + bl, y + bl, bl, 180, 270, pen) if bl > 0
      p
    end

    # Turns primitives by `angle` (radians, anticlockwise) about (ox, oy) and
    # moves that point to (tx, ty). Lines, arcs, circles and curves stay
    # native; a rectangle becomes its four sides, and a rounded corner a
    # quarter-circle bezier, so a turned chair keeps true curves instead of
    # dozens of loose chords.
    def self.rotated_primitives(prims, ox, oy, angle, tx, ty)
      ca = Math.cos(angle); sa = Math.sin(angle); deg = angle * 180 / Math::PI
      quarter = (deg / 90.0).round
      if (deg - quarter * 90.0).abs < 1.0e-6
        # Quarter turns keep rectangles, rounded rectangles and circles as
        # native primitives; only their corners are recomputed.
        ca = [1, 0, -1, 0][quarter % 4]; sa = [0, 1, 0, -1][quarter % 4]
      end
      turn = lambda { |x, y| [tx + (x - ox) * ca - (y - oy) * sa, ty + (x - ox) * sa + (y - oy) * ca] }
      if (deg - quarter * 90.0).abs < 1.0e-6
        return prims.map do |q|
          pen = q[-1].is_a?(String) ? q[-1] : "normal"
          case q[0]
          when "r", "rr"
            x1, y1 = turn.call(q[1], q[2]); x2, y2 = turn.call(q[1] + q[3], q[2] + q[4])
            [q[0], [x1, x2].min, [y1, y2].min, (x2 - x1).abs, (y2 - y1).abs] + (q[0] == "rr" ? [q[5]] : []) + [pen]
          when "c" then ["c"] + turn.call(q[1], q[2]) + [q[3], pen]
          when "e" then ["e"] + turn.call(q[1], q[2]) + (quarter.odd? ? [q[4], q[3]] : [q[3], q[4]]) + [pen]
          when "l" then ["l"] + turn.call(q[1], q[2]) + turn.call(q[3], q[4]) + [pen]
          when "a" then ["a"] + turn.call(q[1], q[2]) + [q[3], q[4] + quarter * 90, q[5] + quarter * 90, pen]
          when "b" then ["b"] + turn.call(q[1], q[2]) + turn.call(q[3], q[4]) + turn.call(q[5], q[6]) + turn.call(q[7], q[8]) + [pen]
          else raise ArgumentError, "cannot turn a #{q[0]} primitive"
          end
        end
      end
      k = 4.0 * (Math.sqrt(2) - 1) / 3 # quarter-circle bezier handle
      prims.flat_map do |q|
        pen = q[-1].is_a?(String) ? q[-1] : "normal"
        parts = case q[0]
                when "r" then soft_box(q[1], q[2], q[3], q[4], 0, [], pen)
                when "rr"
                  r = [[q[5].to_f, 0.0].max, q[3] / 2.0, q[4] / 2.0].min
                  soft_box(q[1], q[2], q[3], q[4], r, %w[bl br tr tl], pen).map do |s|
                    next s unless s[0] == "a"
                    a0 = s[4] * Math::PI / 180; a1 = s[5] * Math::PI / 180
                    cx = s[1]; cy = s[2]; rad = s[3]
                    x0 = cx + rad * Math.cos(a0); y0 = cy + rad * Math.sin(a0)
                    x3 = cx + rad * Math.cos(a1); y3 = cy + rad * Math.sin(a1)
                    ["b", x0, y0, x0 - k * rad * Math.sin(a0), y0 + k * rad * Math.cos(a0),
                     x3 + k * rad * Math.sin(a1), y3 - k * rad * Math.cos(a1), x3, y3, pen]
                  end
                else [q]
                end
        parts.map do |s|
          case s[0]
          when "l" then ["l"] + turn.call(s[1], s[2]) + turn.call(s[3], s[4]) + [pen]
          when "a" then ["a"] + turn.call(s[1], s[2]) + [s[3], s[4] + deg, s[5] + deg, pen]
          when "c" then ["c"] + turn.call(s[1], s[2]) + [s[3], pen]
          when "b" then ["b"] + turn.call(s[1], s[2]) + turn.call(s[3], s[4]) +
                           turn.call(s[5], s[6]) + turn.call(s[7], s[8]) + [pen]
          else raise ArgumentError, "cannot turn a #{s[0]} primitive"
          end
        end
      end
    end

    # Points along each primitive's outline, dense enough to test clearances
    # and extents without the geometry code in main.rb, which loads later.
    def self.sample_points(prims)
      prims.flat_map do |q|
        case q[0]
        when "l" then [[q[1], q[2]], [q[3], q[4]]]
        when "r" then [[q[1], q[2]], [q[1] + q[3], q[2]], [q[1] + q[3], q[2] + q[4]], [q[1], q[2] + q[4]]]
        when "rr"
          r = [[q[5].to_f, 0.0].max, q[3] / 2.0, q[4] / 2.0].min
          [[q[1] + r, q[2] + r, 180], [q[1] + q[3] - r, q[2] + r, 270], [q[1] + q[3] - r, q[2] + q[4] - r, 0], [q[1] + r, q[2] + q[4] - r, 90]].flat_map do |cx, cy, a0|
            (0..6).map { |i| a = (a0 + 15 * i) * Math::PI / 180; [cx + r * Math.cos(a), cy + r * Math.sin(a)] }
          end
        when "c", "e"
          rx = q[3]; ry = q[0] == "e" ? q[4] : q[3]
          (0...48).map { |i| a = Math::PI * i / 24; [q[1] + rx * Math.cos(a), q[2] + ry * Math.sin(a)] }
        when "a"
          (0..24).map { |i| a = (q[4] + (q[5] - q[4]) * i / 24.0) * Math::PI / 180; [q[1] + q[3] * Math.cos(a), q[2] + q[3] * Math.sin(a)] }
        when "b"
          (0..16).map do |i|
            t = i / 16.0; u = 1 - t
            [u**3 * q[1] + 3 * u * u * t * q[3] + 3 * u * t * t * q[5] + t**3 * q[7],
             u**3 * q[2] + 3 * u * u * t * q[4] + 3 * u * t * t * q[6] + t**3 * q[8]]
          end
        else []
        end
      end
    end

    # Evenly scalloped canopy: circular lobes that meet exactly, drawn as arcs.
    def self.draft_scallops(cx, cy, radius, lobes, pen = "normal")
      half = Math::PI / lobes
      s = Math.sin(half)
      lobe = radius * 1.25 * s / (1 + 1.25 * s)
      ring = radius - lobe
      reach = ring * Math.cos(half) + Math.sqrt([lobe * lobe - (ring * s)**2, 0.0].max)
      (0...lobes).map do |i|
        theta = 2 * Math::PI * i / lobes
        lx = cx + ring * Math.cos(theta); ly = cy + ring * Math.sin(theta)
        a1 = Math.atan2(cy + reach * Math.sin(theta - half) - ly, cx + reach * Math.cos(theta - half) - lx)
        a2 = Math.atan2(cy + reach * Math.sin(theta + half) - ly, cx + reach * Math.cos(theta + half) - lx)
        a1 *= 180 / Math::PI; a2 *= 180 / Math::PI
        a2 += 360 while a2 <= a1
        pen_arc(lx, ly, lobe, a1, a2, pen)
      end
    end

    def self.draft_turn(prims, width, depth, turns)
      result = prims.map { |p| p.dup }
      turns.times do
        result = result.map do |p|
          style = p[-1].is_a?(String) ? p[-1] : nil
          q = case p[0]
          when "l" then ["l", depth - p[2], p[1], depth - p[4], p[3]]
          when "r" then ["r", depth - p[2] - p[4], p[1], p[4], p[3]]
          when "rr" then ["rr", depth - p[2] - p[4], p[1], p[4], p[3], p[5]]
          when "c" then ["c", depth - p[2], p[1], p[3]]
          when "e" then ["e", depth - p[2], p[1], p[4], p[3]]
          when "a" then ["a", depth - p[2], p[1], p[3], p[4] + 90, p[5] + 90]
          when "b" then ["b", depth - p[2], p[1], depth - p[4], p[3],
                          depth - p[6], p[5], depth - p[8], p[7]]
          else raise ArgumentError, "unsupported symbol primitive #{p[0]}"
          end
          q << style if style
          q
        end
        width, depth = depth, width
      end
      result
    end

    # ------------------------------------------------------------------
    # Sleeping
    # ------------------------------------------------------------------

    # Frame, headboard band, mattress, pillows, then a folded sheet and a
    # turned-back corner as thin detail. `headboard` is "panel" (or true),
    # "upholstered" (a deeper band with channel seams) or "none" (or false).
    def self.draft_bed(w, d, pillows, headboard = true)
      style = headboard == false || headboard.to_s == "none" ? "none" : (headboard.to_s == "upholstered" ? "upholstered" : "panel")
      head = { "none" => 0.0, "panel" => 70.0, "upholstered" => 110.0 }.fetch(style)
      inset = 25.0
      top = d - head - (head > 0 ? 12.0 : inset)
      p = [pen_rect(0, 0, w, d)]
      p << pen_line(0, d - head, w, d - head) if head > 0
      if style == "upholstered"
        x = 90.0
        while x < w - 60
          p << pen_line(x, d - head + 18, x, d - 18, "thin")
          x += 150.0
        end
      end
      p << pen_round(inset, inset, w - 2 * inset, top - inset, 40)
      n = [pillows.to_i, 1].max
      gap = 40.0
      pillow_w = (w - 2 * inset - gap * (n + 1)) / n
      # A pillow reads about 400 mm deep in plan; shallower reads as a bolster.
      pillow_d = [400.0, d * 0.2].min
      pillow_y = top - 40 - pillow_d
      n.times do |i|
        p << pen_round(inset + gap + i * (pillow_w + gap), pillow_y, pillow_w, pillow_d, 60)
      end
      fold = pillow_y - 110
      if fold - 80 > inset + 300
        p << pen_line(inset, fold, w - inset, fold, "thin")
        p << pen_line(inset, fold - 80, w - inset, fold - 80, "thin")
        # Turned-back corner: the fold line and the flap it lays over the
        # duvet. The flap tip stops short of the full reflection, as the
        # duvet's thickness does, so it reads as a fold rather than a box.
        turn = [260.0, (w - 2 * inset) * 0.3, (fold - 80 - inset) * 0.5].min
        if turn > 60
          x0 = w - inset - turn
          tip_x = x0 + turn * 0.12; tip_y = inset + turn * 0.88
          p << pen_line(x0, inset, w - inset, inset + turn, "thin")
          p << pen_line(x0, inset, tip_x, tip_y, "thin")
          p << pen_line(tip_x, tip_y, w - inset, inset + turn, "thin")
        end
      end
      p
    end

    def self.draft_nightstand_sized(w, d)
      m = [w, d].min
      [pen_round(0, 0, w, d, [18.0, m * 0.05].min),
       pen_circle(w / 2.0, d / 2.0, m * 0.28),
       pen_circle(w / 2.0, d / 2.0, m * 0.09, "thin")]
    end

    def self.draft_nightstand(x, y)
      moved(draft_nightstand_sized(450, 400), x, y)
    end

    def self.draft_lamp(w, d)
      m = [w, d].min
      [pen_circle(w / 2.0, d / 2.0, m * 0.46),
       pen_circle(w / 2.0, d / 2.0, m * 0.41, "thin"),
       pen_circle(w / 2.0, d / 2.0, m * 0.12)]
    end

    # A standing lamp takes the light-fitting cross, so it never reads as a
    # table lamp: shade, inner rim, finial and the diagonal cross between.
    def self.draft_floor_lamp(w, d)
      cx = w / 2.0; cy = d / 2.0
      m = [w, d].min
      p = [pen_circle(cx, cy, m * 0.46), pen_circle(cx, cy, m * 0.41, "thin"),
           pen_circle(cx, cy, m * 0.07)]
      [45, 135, 225, 315].each do |deg|
        a = deg * Math::PI / 180
        p << pen_line(cx + m * 0.07 * Math.cos(a), cy + m * 0.07 * Math.sin(a),
                      cx + m * 0.41 * Math.cos(a), cy + m * 0.41 * Math.sin(a), "thin")
      end
      p
    end

    def self.draft_bunk(w, d)
      p = [pen_rect(0, 0, w, d), pen_line(0, d - 70, w, d - 70),
           pen_round(25, 200, w - 50, d - 70 - 12 - 200, 40),
           pen_round(65, d - 122 - 266, w - 130, 266, 60),
           pen_line(25, d - 530, w - 25, d - 530, "thin"),
           pen_line(12, d * 0.4, 12, d - 82, "thin"),
           pen_line(w - 12, d * 0.4, w - 12, d - 82, "thin"),
           pen_rect(w * 0.25, 40, w * 0.5, 120)]
      4.times { |i| p << pen_line(w * 0.25 + w * 0.1 * (i + 1), 40, w * 0.25 + w * 0.1 * (i + 1), 160, "thin") }
      p
    end

    # Back rail along one long side, end rails, mattress, and three back
    # cushions resting on the mattress against the rail.
    def self.draft_daybed(w, d)
      back = w - 110
      mx = back - 15
      my1 = 105; my2 = d - 105
      p = [pen_rect(0, 0, w, d), pen_line(back, 0, back, d),
           pen_line(0, 90, back, 90), pen_line(0, d - 90, back, d - 90),
           pen_round(25, my1, mx - 25, my2 - my1, 40)]
      gap = 30.0
      length = (my2 - my1 - 4 * gap) / 3.0
      3.times { |i| p << pen_round(mx - 20 - 180, my1 + gap + i * (length + gap), 180, length, 60) }
      p
    end

    def self.draft_crib(w, d, iw, id)
      ix = (w - iw) / 2.0
      p = [pen_rect(0, 0, w, d), pen_rect(ix, 35, iw, id),
           pen_round(ix + 20, 55, iw - 40, id - 40, 30, "thin")]
      y = 100
      while y < d - 60
        p << pen_line(0, y, ix, y, "thin")
        p << pen_line(w - ix, y, w, y, "thin")
        y += 100
      end
      p
    end

    # Opened: the back and arms keep the sofa's 900 mm depth and the mattress
    # unfolds forward from between the arms.
    def self.draft_sofa_bed(w, d)
      back_y = d - 340
      arm_y = [d - 900.0, 40.0].max
      p = soft_box(0, back_y, w, 340, 60, %w[tl tr])
      3.times { |i| p << pen_round(40 + i * (w - 80) / 3.0 + 8, back_y + 40, (w - 80) / 3.0 - 16, 240, 50, "thin") }
      p += soft_box(0, arm_y, 110, back_y - arm_y, 45, %w[bl])
      p += soft_box(w - 110, arm_y, 110, back_y - arm_y, 45, %w[br])
      p += soft_box(110, 40, w - 220, back_y - 40, 40, %w[bl br])
      pillow_w = (w - 220 - 120) / 2.0
      2.times { |i| p << pen_round(150 + i * (pillow_w + 40), back_y - 40 - 250, pillow_w, 250, 60) }
      p << pen_line(110, back_y - 420, w - 110, back_y - 420, "thin")
      p << pen_line(110, back_y - 500, w - 110, back_y - 500, "thin")
      p
    end

    # ------------------------------------------------------------------
    # Seating
    # ------------------------------------------------------------------

    SOFA_ARM_STYLES = %w[standard slim rolled none].freeze

    # Arm width by style. Standard arms scale gently with the sofa; slim track
    # arms, rolled arms and armless sofas are fixed variations of it.
    def self.sofa_arm(w, style = "standard")
      base = [110.0, [200.0, w * 0.085].min].max
      case style.to_s
      when "slim" then [70.0, base * 0.55].max
      when "rolled" then [260.0, base * 1.3].min
      when "none" then 0.0
      else base
      end
    end

    # Arms round outward and meet the deck on a straight inner edge. The back
    # band and seat cushions sit between them; back cushions are detail.
    # style: "arms" (standard/slim/rolled/none), "cushions" (split/bench),
    # "back" (loose/tight).
    def self.draft_sofa(w, d, seats, x = 0, y = 0, style = {})
      n = [seats.to_i, 1].max
      arms = SOFA_ARM_STYLES.include?(style["arms"].to_s) ? style["arms"].to_s : "standard"
      arm = sofa_arm(w, arms)
      back = [160.0, d * 0.24].max
      gap = 12.0
      if arm > 0
        corner = arms == "rolled" ? arm / 2.0 - 1 : [arm / 2.0 - 1, arms == "slim" ? 20.0 : 45.0].min
        p = soft_box(0, 0, arm, d, corner, %w[bl tl]) +
            soft_box(w - arm, 0, arm, d, corner, %w[br tr])
        p << pen_line(arm, d, w - arm, d)
        p << pen_line(arm, d - back, w - arm, d - back)
        p << pen_line(arm, 0, w - arm, 0)
        edge = 0.0
      else
        # Armless: one softly rounded frame, cushions inset from its sides.
        p = soft_box(0, 0, w, d, 45, %w[bl br tr tl])
        p << pen_line(0, d - back, w, d - back)
        edge = 20.0
      end
      left = arm + edge
      inner = w - 2 * left
      seat_w = inner / n
      if style["cushions"].to_s == "bench"
        p << pen_round(left + gap, gap, inner - 2 * gap, d - back - 2 * gap, 40)
      else
        n.times { |i| p << pen_round(left + i * seat_w + gap, gap, seat_w - 2 * gap, d - back - 2 * gap, 40) }
      end
      if style["back"].to_s == "tight"
        # A tight back is one upholstered band; its welt is the only detail.
        p << pen_line(left + gap, d - back * 0.45, w - left - gap, d - back * 0.45, "thin")
      else
        n.times { |i| p << pen_round(left + i * seat_w + gap, d - back + gap, seat_w - 2 * gap, back - 2 * gap, 30, "thin") }
      end
      moved(p, x, y)
    end

    def self.sectional_depth(d)
      [1000.0, d * 0.45].min
    end

    SECTIONAL_ARMS = { "standard" => 160.0, "slim" => 80.0, "rolled" => 220.0 }.freeze

    def self.sectional_arm(style = {})
      SECTIONAL_ARMS.fetch(style["arms"].to_s, SECTIONAL_ARMS["standard"])
    end

    def self.sectional_arm_corner(style, arm)
      case style["arms"].to_s
      when "rolled" then arm / 2.0 - 1
      when "slim" then 20.0
      else 45.0
      end
    end

    # Seat cushions between x1 and x2 (one each, or one bench cushion) and
    # the back above them (loose cushions per seat, or a tight welt).
    def self.sectional_run(p, x1, x2, deck, d, back, seats, style, bench_allowed = true)
      gap = 12.0
      n = [seats.to_i, 1].max
      seat_w = (x2 - x1) / n
      return p unless seat_w - 2 * gap > 0
      if bench_allowed && style["cushions"].to_s == "bench"
        p << pen_round(x1 + gap, deck + gap, x2 - x1 - 2 * gap, d - back - deck - 2 * gap, 40)
      else
        n.times { |i| p << pen_round(x1 + i * seat_w + gap, deck + gap, seat_w - 2 * gap, d - back - deck - 2 * gap, 40) }
      end
      if style["back"].to_s == "tight"
        p << pen_line(x1 + gap, d - back * 0.45, x2 - gap, d - back * 0.45, "thin")
      else
        n.times { |i| p << pen_round(x1 + i * seat_w + gap, d - back + gap, seat_w - 2 * gap, back - 2 * gap, 30, "thin") }
      end
      p
    end

    # L-shaped: back along the top, chaise along the left, arm on the right.
    # style: "arms" (standard/slim/rolled), "cushions" (split/bench) and
    # "back" (loose/tight); the chaise side is a mirror of this drawing.
    def self.sectional_chaise_left_prims(w, d, seats = 2, style = {})
      chaise = [1000.0, w * 0.42].min
      arm = sectional_arm(style)
      corner = sectional_arm_corner(style, arm)
      deck = d - sectional_depth(d)
      back = [160.0, (d - deck) * 0.24].max
      p = soft_box(0, 0, arm, d, corner, %w[bl tl]) +
          soft_box(w - arm, deck, arm, d - deck, corner, %w[br tr])
      p << pen_line(arm, d, w - arm, d)
      p << pen_line(arm, d - back, w - arm, d - back)
      p << pen_line(arm, 0, chaise, 0)
      p << pen_line(chaise, 0, chaise, deck)
      p << pen_line(chaise, deck, w - arm, deck)
      sectional_run(p, arm, chaise, 0, d, back, 1, style, false)
      sectional_run(p, chaise, w - arm, deck, d, back, seats, style)
    end

    def self.sectional_u_prims(w, d, seats = 2, style = {})
      chaise = w * 0.28
      arm = sectional_arm(style)
      corner = sectional_arm_corner(style, arm)
      deck = d - sectional_depth(d)
      back = [160.0, (d - deck) * 0.24].max
      p = soft_box(0, 0, arm, d, corner, %w[bl tl]) + soft_box(w - arm, 0, arm, d, corner, %w[br tr])
      p << pen_line(arm, d, w - arm, d)
      p << pen_line(arm, d - back, w - arm, d - back)
      p << pen_line(arm, 0, chaise, 0)
      p << pen_line(w - chaise, 0, w - arm, 0)
      p << pen_line(chaise, 0, chaise, deck)
      p << pen_line(w - chaise, 0, w - chaise, deck)
      p << pen_line(chaise, deck, w - chaise, deck)
      sectional_run(p, arm, chaise, 0, d, back, 1, style, false)
      sectional_run(p, w - chaise, w - arm, 0, d, back, 1, style, false)
      sectional_run(p, chaise, w - chaise, deck, d, back, seats, style)
    end

    # Corner sofa made of two sofas: one along the top, running into the
    # corner, and one down the left, butting against it at a seam. The back
    # runs round the outside of both, each sofa ends in an arm, and the
    # corner seat belongs to the top sofa. `left_seats` excludes the corner.
    def self.draft_corner_sofa(w, d, top_seats = 3, left_seats = 2, style = {})
      sd = sectional_depth([w, d].min)
      arm = sectional_arm(style)
      corner = sectional_arm_corner(style, arm)
      back = [160.0, sd * 0.24].max
      gap = 12.0
      seam = d - sd
      p = soft_box(w - arm, seam, arm, sd, corner, %w[br tr]) +
          soft_box(0, 0, sd, arm, corner, %w[bl br])
      p << pen_line(0, d, w - arm, d) << pen_line(0, arm, 0, d)
      p << pen_line(sd, seam, w - arm, seam) << pen_line(sd, arm, sd, seam)
      # The seam between the two sofas, across the left sofa's full depth.
      p << pen_line(0, seam, sd, seam)
      p << pen_line(back, d - back, w - arm, d - back)
      p << pen_line(back, arm, back, seam) << pen_line(back, seam, back, d - back)
      top_n = [top_seats.to_i, 1].max
      left_n = [left_seats.to_i, 1].max
      loose = style["back"].to_s != "tight"
      # Top sofa: the corner seat, then the rest of its seats up to the arm.
      runs = [[back, sd]]
      seat_w = (w - arm - sd) / (top_n - 1).to_f if top_n > 1
      (top_n - 1).times { |i| runs << [sd + i * seat_w, sd + (i + 1) * seat_w] }
      runs.each do |x1, x2|
        p << pen_round(x1 + gap, seam + gap, x2 - x1 - 2 * gap, sd - back - 2 * gap, 40)
        p << pen_round(x1 + gap, d - back + gap, x2 - x1 - 2 * gap, back - 2 * gap, 30, "thin") if loose
      end
      p << pen_round(gap, seam + gap, back - 2 * gap, sd - back - 2 * gap, 30, "thin") if loose
      # Left sofa: its seats from its arm up to the seam.
      seat_h = (seam - arm) / left_n.to_f
      left_n.times do |i|
        y1 = arm + i * seat_h
        p << pen_round(back + gap, y1 + gap, sd - back - 2 * gap, seat_h - 2 * gap, 40)
        p << pen_round(gap, y1 + gap, back - 2 * gap, seat_h - 2 * gap, 30, "thin") if loose
      end
      unless loose
        p << pen_line(gap, d - back * 0.45, w - arm - gap, d - back * 0.45, "thin")
      end
      p
    end

    # A seat with a back band; `facing` is the direction the sitter looks.
    def self.draft_chair_sized(x, y, cw, cd, facing)
      horizontal = facing == "left" || facing == "right"
      bw, bh = horizontal ? [cd, cw] : [cw, cd]
      band = [cd * 0.21, 90.0].min
      seat = pen_round(x, y, bw, bh, [55.0, cw / 4.0].min)
      back = case facing
      when "up" then pen_round(x + 15, y + 15, bw - 30, band, 30)
      when "down" then pen_round(x + 15, y + bh - 15 - band, bw - 30, band, 30)
      when "left" then pen_round(x + bw - 15 - band, y + 15, band, bh - 30, 30)
      when "right" then pen_round(x + 15, y + 15, band, bh - 30, 30)
      else raise ArgumentError, "unknown chair facing #{facing}"
      end
      [seat, back]
    end

    # 450 x 400 dining chair, the envelope every set and table family uses.
    def self.draft_chair(x, y, facing)
      draft_chair_sized(x, y, 450, 400, facing)
    end

    # Seat, back and arm pads over a five-star swivel base, which sits below
    # the seat and is therefore hidden (dashed), one leg pointing forward.
    def self.draft_task_chair(w, d)
      cx = w / 2.0
      cy = d * 0.43
      reach = [0.385 * [w, d].min, cy - 10].min
      p = [pen_round(cx - 230, d * 0.09, 460, d * 0.68, 100),
           pen_round(cx - 210, d * 0.79, 420, d * 0.17, 50),
           pen_round(cx - 285, d * 0.26, 50, d * 0.4, 20, "thin"),
           pen_round(cx + 235, d * 0.26, 50, d * 0.4, 20, "thin")]
      5.times do |i|
        a = (-90 + 72 * i) * Math::PI / 180
        p << pen_line(cx + 35 * Math.cos(a), cy + 35 * Math.sin(a),
                      cx + reach * Math.cos(a), cy + reach * Math.sin(a), "dashed")
      end
      p
    end

    def self.draft_chaise(w, d)
      [pen_round(0, 0, w, d, 50), pen_line(0, d - 220, w, d - 220),
       pen_round(40, 40, w - 80, d - 220 - 80, 60),
       pen_round(40, d - 200, w - 80, 160, 50, "thin")]
    end

    def self.draft_recliner(w, d)
      body = d - 260
      draft_sofa(w, body, 1, 0, 260) +
        [pen_round(w * 0.18, 20, w * 0.64, 220, 50),
         pen_round(w * 0.18 + 25, 45, w * 0.64 - 50, 170, 35, "thin"),
         pen_line(w * 0.28, 240, w * 0.28, 260, "thin"),
         pen_line(w * 0.72, 240, w * 0.72, 260, "thin")]
    end

    def self.draft_ottoman(w, d)
      p = [pen_round(0, 0, w, d, [90.0, w / 6.0].min), pen_round(60, 60, w - 120, d - 120, 60, "thin")]
      [[0.35, 0.35], [0.65, 0.35], [0.35, 0.65], [0.65, 0.65]].each do |fx, fy|
        p << pen_circle(w * fx, d * fy, 12, "thin")
      end
      p
    end

    def self.draft_bench(w, d)
      half = (w - 100) / 2.0
      [pen_round(0, 0, w, d, 40),
       pen_round(40, 40, half - 10, d - 80, 30, "thin"),
       pen_round(60 + half, 40, half - 10, d - 80, 30, "thin")]
    end

    def self.draft_stool(w, d, back)
      cx = w / 2.0
      p = [pen_circle(cx, 250, 200), pen_circle(cx, 250, 165, "thin")]
      if back
        p << pen_circle(cx, 250, 225, "dashed")
        p << pen_round(85, 480, 330, 60, 28)
      else
        p << pen_circle(cx, 250, 240, "dashed")
      end
      p
    end

    # ------------------------------------------------------------------
    # Tables and casework
    # ------------------------------------------------------------------

    def self.draft_table(x, y, w, d, r = 40)
      [pen_round(x, y, w, d, r), pen_round(x + 35, y + 35, w - 70, d - 70, [r - 15, 0].max, "thin")]
    end

    def self.draft_round_table(cx, cy, r)
      [pen_circle(cx, cy, r), pen_circle(cx, cy, r - 40, "thin")]
    end

    def self.draft_casework(w, d, bays = 1)
      p = [pen_rect(0, 0, w, d), pen_rect(25, 25, w - 50, d - 50, "thin")]
      (1...bays).each { |i| p << pen_line(w * i / bays.to_f, 25, w * i / bays.to_f, d - 25, "thin") }
      p
    end

    # The conventional diagonal cross of a tall unit, drawn as four arms
    # meeting at the centre. It identifies the unit, so it keeps the normal
    # pen and survives Simple detail.
    def self.draft_cross(x1, y1, x2, y2)
      cx = (x1 + x2) / 2.0; cy = (y1 + y2) / 2.0
      [[x1, y1], [x2, y1], [x2, y2], [x1, y2]].map { |x, y| pen_line(x, y, cx, cy) }
    end

    # Tall units carry the conventional diagonal cross.
    def self.draft_tall_unit(w, d, split = false)
      p = [pen_rect(0, 0, w, d), pen_rect(25, 25, w - 50, d - 50, "thin")] + draft_cross(25, 25, w - 25, d - 25)
      p << pen_line(w / 2.0, 0, w / 2.0, 25) if split
      p
    end

    # Countertop with its front nosing; `hidden` adds the unit below.
    def self.draft_counter(w, d, hidden = true)
      p = [pen_rect(0, 0, w, d), pen_line(0, 25, w, 25, "thin")]
      p << pen_rect(40, 60, w - 80, d - 100, "dashed") if hidden && w > 120 && d > 180
      p
    end

    def self.draft_keyboard(x, y, w = 430, d = 150)
      [pen_round(x, y, w, d, 20, "thin"), pen_line(x + 25, y + d / 2.0, x + w - 25, y + d / 2.0, "thin")]
    end

    def self.draft_monitor(x, y, w = 560)
      [pen_round(x, y, w, 40, 10), pen_round(x + w / 2.0 - 60, y + 40, 120, 50, 12, "thin")]
    end

    DEFAULT_TV_DIAGONAL = 55

    def self.tv_screen_width(diagonal, cabinet_width)
      width = diagonal * 25.4 * 16 / Math.sqrt(16**2 + 9**2)
      if width > cabinet_width
        raise ArgumentError, "A #{diagonal}-inch TV needs a unit at least #{width.ceil} mm wide. Widen the unit or choose a smaller TV."
      end
      width
    end

    def self.draft_tv_unit(w, d, diagonal = DEFAULT_TV_DIAGONAL)
      screen = tv_screen_width(diagonal, w)
      raise ArgumentError, "The TV pedestal needs a unit at least 220 mm deep." if d < 220
      left = (w - screen) / 2.0
      y = d - 110
      p = [pen_round(0, 0, w, d, 20)]
      p << pen_round(25, 25, w - 50, d - 50, 10, "thin") if left > 25
      [w * 0.25, w * 0.75].each do |x|
        if x.between?(left, left + screen)
          joint_end = (x - w / 2.0).abs <= 160 ? y - 80 : y
          p << pen_line(x, 25, x, joint_end, "thin") << pen_line(x, y + 45, x, d - 25, "thin")
        else
          p << pen_line(x, 25, x, d - 25, "thin")
        end
      end
      p << pen_round(w / 2.0 - 160, y - 80, 320, 80, 12, "thin")
      p << pen_round(left, y, screen, 45, 8)
    end

    def self.draft_shoe_rack(w, d)
      raise ArgumentError, "A pair of shoes needs a rack at least 160 × 260 mm." if w < 160 || d < 260
      bays = [(w / 300.0).floor, 1].max
      pitch = w / bays.to_f
      y = (d - 25 - 230) / 2.0
      p = [pen_rect(0, 0, w, d), pen_line(0, d - 25, w, d - 25, "thin")]
      bays.times do |i|
        p << pen_line(i * pitch, 0, i * pitch, d - 25, "thin") if i > 0
        x = (i + 0.5) * pitch - 67.5
        p << pen_round(x, y, 60, 230, 28) << pen_round(x + 75, y, 60, 230, 28)
      end
      p
    end

    # Hanging rail with evenly spaced, slanted hanger strokes. The rail is
    # the closet's symbol and survives Simple detail; each stroke is drawn
    # as two halves meeting on the rail, so no line crosses it.
    def self.rail_hangers_prims(x1, x2, y, tick_len, count)
      return [] unless x2.to_f - x1.to_f > 1.0
      safe_count = [[count.to_i, 0].max, RAIL_HANGER_MAXIMUM].min
      prims = [["l", x1, y, x2, y, "normal"]]
      step = (x2 - x1) / (safe_count + 1.0)
      half = [step * 0.23, 22.0].min
      safe_count.times do |i|
        x = x1 + step * (i + 1)
        prims << ["l", x - half, y - tick_len / 2.0, x, y, "thin"]
        prims << ["l", x, y, x + half, y + tick_len / 2.0, "thin"]
      end
      prims
    end

    def self.rail_hangers_vertical_prims(x, y1, y2, tick_len, count)
      rail_hangers_prims(y1, y2, x, tick_len, count).map do |p|
        q = p.dup
        (1...(p.length - 1)).step(2) { |i| q[i], q[i + 1] = p[i + 1], p[i] }
        q
      end
    end

    # ------------------------------------------------------------------
    # Casework family. Catalog tiles, width generators and the Adjust sheet
    # all draw through draft_casework_unit, so a card and its default
    # regeneration are the same drawing. Kinds keep their own conventions:
    # sliding wardrobes and reach-in closets show bypass door panels, open
    # shelving a back panel, tall pantries the diagonal cross, filing and
    # drawer modules a pull, other casework a 25 mm inner top edge.
    # ------------------------------------------------------------------

    CASEWORK_BAY_WIDTH = { "wardrobe" => 600.0, "closet_run" => 600.0, "bookcase" => 600.0,
                           "pantry" => 1200.0, "dresser" => 650.0, "closet_island" => 750.0,
                           "drawers" => 800.0 }.freeze

    def self.casework_kind(id)
      case id.to_s
      when /\A(?:custom_)?wardrobe(?:_|\z)/ then "wardrobe"
      when /\A(?:custom_)?closet_run(?:_|\z)/ then "closet_run"
      when /\A(?:custom_)?bookcase(?:_|\z)/ then "bookcase"
      when /\A(?:custom_)?pantry(?:_|\z)/ then "pantry"
      when "closet_island" then "closet_island"
      when "filing_cabinet", "closet_drawer_module_750" then "drawers"
      else "dresser"
      end
    end

    def self.casework_auto_bays(kind, w)
      [[(w / CASEWORK_BAY_WIDTH.fetch(kind, 600.0)).ceil, 1].max, 12].min
    end

    def self.casework_default_layout(kind)
      %w[wardrobe closet_run].include?(kind) ? "hanging" : "plain"
    end

    # Bypass sliding doors: 18 mm panels alternate between two tracks and
    # overlap by 40 mm where they meet, roughly one panel per metre.
    def self.draft_sliding_panels(w)
      doors = [[(w / 1000.0).ceil, 2].max, 6].min
      leaf = (w - 36.0) / doors
      (0...doors).map do |i|
        x1 = 18.0 + leaf * i - (i.zero? ? 0 : 20)
        x2 = 18.0 + leaf * (i + 1) + (i == doors - 1 ? 0 : 20)
        pen_rect(x1, i.even? ? 18.0 : 44.0, x2 - x1, 18, "thin")
      end
    end

    def self.draft_casework_unit(kind, w, d, bays = nil, layout = nil)
      w = w.to_f; d = d.to_f
      bays = bays.to_i > 0 ? bays.to_i : casework_auto_bays(kind, w)
      layout ||= casework_default_layout(kind)
      bay = w / bays
      case kind
      when "wardrobe", "closet_run"
        p = kind == "wardrobe" ? [pen_rect(0, 0, w, d)] : [pen_line(0, 0, 0, d), pen_line(0, d, w, d), pen_line(w, d, w, 0)]
        p += draft_sliding_panels(w) if w > 120
        z0 = 80.0; z1 = d
        (1...bays).each { |i| p << pen_line(bay * i, z0, bay * i, d) }
      when "bookcase"
        p = [pen_rect(0, 0, w, d), pen_line(0, d - 25, w, d - 25, "thin")]
        z0 = 0.0; z1 = d - 25
        (1...bays).each { |i| p << pen_line(bay * i, 0, bay * i, z1) }
      else
        p = draft_casework(w, d, bays)
        z0 = 25.0; z1 = d - 25
      end
      bays.times do |i|
        x = bay * i
        hanging = layout == "hanging" || (layout == "mixed" && i.even?)
        if hanging
          next unless bay > 150
          length = [[300.0, z1 - z0 - 120].min, 40.0].max
          p += rail_hangers_prims(x + 45, x + bay - 45, (z0 + z1) / 2.0, length, [((bay - 90) / 95.0).floor, 1].max)
        elsif layout == "drawers" || layout == "mixed"
          # A drawer bank reads by its box and the pull at its front edge.
          p << pen_round(x + 45, z0 + 20, bay - 90, z1 - z0 - 40, 10, "thin")
          p << pen_line(x + bay / 2.0 - 50, z0 + 35, x + bay / 2.0 + 50, z0 + 35)
        elsif kind == "pantry" && w > 60
          # Tall units carry the conventional diagonal cross, one per bay.
          p += draft_cross([x, 25.0].max, 25, [x + bay, w - 25].min, d - 25)
        end
        # Pairs of pantry doors meet mid-bay; drawer modules show their pull.
        p << pen_line(x + bay / 2.0, 0, x + bay / 2.0, 25) if kind == "pantry" && bay > 600
        p << pen_line(x + bay / 2.0 - 60, 12, x + bay / 2.0 + 60, 12) if kind == "drawers"
      end
      p
    end

    def self.draft_wardrobe(w, d)
      draft_casework_unit("wardrobe", w, d)
    end

    def self.draft_closet_run(w, d)
      draft_casework_unit("closet_run", w, d)
    end

    def self.draft_bookcase(w, d)
      draft_casework_unit("bookcase", w, d)
    end

    # A base run is its worktop; the counter-run generator also draws the
    # Adjust sheet, so the default card and its regeneration agree.
    def self.draft_base_run(w, d)
      smart_counter_run(w, d, "bays" => 0, "sink" => "none", "hob" => "none")
    end

    def self.draft_pantry(w, d)
      return [pen_rect(0, 0, w, d)] if w <= 60
      draft_casework_unit("pantry", w, d)
    end

    # ------------------------------------------------------------------
    # Walk-in closets: walls, dashed shelf fronts, one rail per section.
    # ------------------------------------------------------------------

    def self.closet_section_x(x1, x2, y, count)
      rail_hangers_prims(x1 + 50, x2 - 50, y, 300, count)
    end

    def self.closet_section_y(x, y1, y2, count)
      rail_hangers_vertical_prims(x, y1 + 50, y2 - 50, 300, count)
    end

    def self.draft_walk_in_l(w, d)
      p = [pen_line(0, 0, 0, d), pen_line(0, d, w, d), pen_line(w, d, w, 0),
           pen_line(0, 0, 500, 0), pen_line(w - 500, 0, w, 0),
           pen_line(600, 0, 600, 1600, "dashed"), pen_line(600, 1600, w, 1600, "dashed"),
           pen_line(0, 600, 600, 600, "thin"), pen_line(0, 1200, 600, 1200, "thin"),
           pen_line(1200, 1600, 1200, d, "thin"), pen_line(1800, 1600, 1800, d, "thin")]
      [[0, 600], [600, 1200], [1200, d]].each { |a, b| p += closet_section_y(300, a, b, ((b - a - 100) / 95.0).floor) }
      [[600, 1200], [1200, 1800], [1800, w]].each { |a, b| p += closet_section_x(a, b, 1900, ((b - a - 100) / 95.0).floor) }
      p
    end

    def self.draft_walk_in_u(w, d)
      p = [pen_line(0, 0, 0, d), pen_line(0, d, w, d), pen_line(w, d, w, 0),
           pen_line(0, 0, 500, 0), pen_line(w - 500, 0, w, 0),
           pen_line(600, 0, 600, 1600, "dashed"), pen_line(600, 1600, w - 600, 1600, "dashed"),
           pen_line(w - 600, 1600, w - 600, 0, "dashed"),
           pen_line(0, 600, 600, 600, "thin"), pen_line(0, 1200, 600, 1200, "thin"),
           pen_line(w - 600, 600, w, 600, "thin"), pen_line(w - 600, 1200, w, 1200, "thin"),
           pen_line(1000, 1600, 1000, d, "thin"), pen_line(1600, 1600, 1600, d, "thin")]
      [[0, 600], [600, 1200], [1200, d]].each do |a, b|
        count = ((b - a - 100) / 95.0).floor
        p += closet_section_y(300, a, b, count) + closet_section_y(w - 300, a, b, count)
      end
      [[600, 1000], [1000, 1600], [1600, w - 600]].each { |a, b| p += closet_section_x(a, b, 1900, ((b - a - 100) / 95.0).floor) }
      p
    end

    def self.draft_walk_in_parallel(w, d)
      p = [pen_line(0, 0, 0, d), pen_line(0, d, w, d), pen_line(w, d, w, 0),
           pen_line(0, 0, 500, 0), pen_line(w - 500, 0, w, 0),
           pen_line(0, 300, 580, 300, "dashed"), pen_line(580, 300, 580, d, "dashed"),
           pen_line(w - 580, 300, w, 300, "dashed"), pen_line(w - 580, 300, w - 580, d, "dashed")]
      [1050, 1800].each do |y|
        p << pen_line(0, y, 580, y, "thin")
        p << pen_line(w - 580, y, w, y, "thin")
      end
      [[300, 1050], [1050, 1800], [1800, d]].each do |a, b|
        count = ((b - a - 100) / 95.0).floor
        p += closet_section_y(300, a, b, count) + closet_section_y(w - 300, a, b, count)
      end
      p + [pen_round(925, 1750, 750, 500, 40), pen_round(965, 1790, 670, 420, 30, "thin")]
    end

    # ------------------------------------------------------------------
    # Bathroom
    # ------------------------------------------------------------------

    def self.draft_basin(x, y, w, d)
      m = [w, d].min
      r = m * 0.2
      [pen_round(x, y, w, d, r),
       pen_round(x + w * 0.1, y + d * 0.1, w * 0.8, d * 0.66, r * 0.9, "thin"),
       pen_circle(x + w / 2.0, y + d * 0.43, m * 0.035, "thin"),
       pen_round(x + w / 2.0 - m * 0.045, y + d * 0.8, m * 0.09, d * 0.12, m * 0.03)]
    end

    # Elliptical arc as cubic curves (each at most a quarter turn), angles in
    # degrees counter-clockwise from +x.
    def self.ellipse_arc(cx, cy, rx, ry, a0, a1, pen = "normal")
      n = [((a1 - a0).abs / 90.0).ceil, 1].max
      step = (a1 - a0) / n.to_f
      k = 4.0 / 3.0 * Math.tan(step * Math::PI / 720.0)
      (0...n).map do |i|
        t0 = (a0 + step * i) * Math::PI / 180.0
        t1 = (a0 + step * (i + 1)) * Math::PI / 180.0
        pen_curve(cx + rx * Math.cos(t0), cy + ry * Math.sin(t0),
                  cx + rx * (Math.cos(t0) - k * Math.sin(t0)), cy + ry * (Math.sin(t0) + k * Math.cos(t0)),
                  cx + rx * (Math.cos(t1) + k * Math.sin(t1)), cy + ry * (Math.sin(t1) - k * Math.cos(t1)),
                  cx + rx * Math.cos(t1), cy + ry * Math.sin(t1), pen)
      end
    end

    # Toilet seat in plan, as CAD toilet blocks draw it: an oval whose back
    # tucks under the cistern (or the pan's wall bracket) at y_cut, with the
    # oval seat opening inside it and the two hinge bolts behind that.
    def self.wc_seat(cx, y_cut, rx, y_front, tuck)
      ry = (y_cut + tuck - y_front) / 2.0
      cy = y_front + ry
      a = Math.asin([(y_cut - cy) / ry, 1.0].min) * 180.0 / Math::PI
      p = ellipse_arc(cx, cy, rx, ry, 180.0 - a, 360.0 + a)
      ory = (y_cut - 50 - (y_front + 45)) / 2.0
      p << pen_ellipse(cx, y_front + 45 + ory, rx - 50, ory, "thin")
      [-1, 1].each { |s| p << pen_circle(cx + s * (rx - 75), y_cut - 25, 10, "thin") }
      p
    end

    # Close-coupled and round-front toilets: a cistern across the full width
    # with its lid line and flush button, the seat oval tucked under it
    # (rounder on a round-front pan). A wall-hung pan has no cistern in the
    # room: its seat tucks under the bracket that fixes it to the wall line.
    def self.draft_wc(w, d, kind)
      cx = w / 2.0
      if kind == "wall"
        bracket = d - 70
        [pen_line(0, d, w, d), pen_round(cx - 120, bracket, 240, 70, 10)] +
          wc_seat(cx, bracket, cx - 35, 10, 30)
      else
        tank_h = kind == "round" ? 165.0 : 175.0
        cut = d - 5 - tank_h
        [pen_round(5, cut, w - 10, tank_h, 22),
         pen_round(22, cut + 17, w - 44, tank_h - 34, 12, "thin"),
         pen_circle(cx, cut + tank_h / 2.0, 20, "thin")] +
          wc_seat(cx, cut, kind == "round" ? cx - 22 : cx - 30, 10, 40)
      end
    end

    # Squat pan: rim, the oval bowl with its outlet toward the front, the
    # ribbed foot treads either side and the flush inlet at the back.
    def self.draft_squat_wc(w, d)
      cx = w / 2.0
      p = [pen_round(20, 20, w - 40, d - 40, 80), pen_round(45, 45, w - 90, d - 90, 60, "thin")]
      p << pen_ellipse(cx, d * 0.5, 105, d * 0.3) << pen_ellipse(cx, d * 0.5 - 10, 75, d * 0.26, "thin")
      p << pen_circle(cx, d * 0.5 - d * 0.26 + 60, 30, "thin") << pen_circle(cx, d - 85, 20, "thin")
      [60, w - 140].each do |x|
        p << pen_round(x, 200, 80, 300, 30, "thin")
        (0...5).each { |i| p << pen_line(x + 15, 250 + i * 50, x + 65, 250 + i * 50, "thin") }
      end
      p
    end

    # A box with a different corner radius at each end, so a bath's basin can
    # be rounder at the head than at the foot.
    def self.two_radius_box(x, y, w, h, r_left, r_right, pen = "normal")
      rl = [[r_left.to_f, 0.0].max, h / 2.0].min
      rr = [[r_right.to_f, 0.0].max, h / 2.0].min
      p = [pen_line(x + rl, y, x + w - rr, y, pen)]
      p << pen_arc(x + w - rr, y + rr, rr, 270, 360, pen) if rr > 0
      p << pen_line(x + w, y + rr, x + w, y + h - rr, pen) if h - 2 * rr > 0.01
      p << pen_arc(x + w - rr, y + h - rr, rr, 0, 90, pen) if rr > 0
      p << pen_line(x + w - rr, y + h, x + rl, y + h, pen)
      p << pen_arc(x + rl, y + h - rl, rl, 90, 180, pen) if rl > 0
      p << pen_line(x, y + h - rl, x, y + rl, pen) if h - 2 * rl > 0.01
      p << pen_arc(x + rl, y + rl, rl, 180, 270, pen) if rl > 0
      p
    end

    # A bath as real CAD libraries draw it: the outer shell, the rim as a
    # rounded box inside it, and the basin inside the rim, wide and round at
    # the head and narrower and squarer at the foot, with the waste (a ring
    # in a ring) near the foot.
    def self.draft_tub(w, d)
      rim_x = w * 0.052; rim_y = d * 0.065
      head = w * 0.22; foot = w * 0.073; side = d * 0.165
      drain = [d * 0.064, 60.0].min
      [pen_round(0, 0, w, d, d * 0.02),
       pen_round(rim_x, rim_y, w - 2 * rim_x, d - 2 * rim_y, d * 0.14)] +
        two_radius_box(head, side, w - head - foot, d - 2 * side, d * 0.16, d * 0.05) +
        [pen_circle(w - foot - w * 0.085, d / 2.0, drain, "thin"),
         pen_circle(w - foot - w * 0.085, d / 2.0, drain / 2.0, "thin")]
    end

    # The shower head symbol of a CAD plan, mounted on the wall at y = wall_y
    # and projecting toward -y: two valve boxes on the wall, a bar across them,
    # the arm as a pair of lines and the rose as a ring with its centre.
    def self.draft_shower_head(cx, wall_y)
      rose = 70.0
      cy = wall_y - 80 - 120 - rose
      reach = Math.sqrt(rose**2 - 15.0**2)
      [pen_rect(cx - 110, wall_y - 55, 55, 55), pen_rect(cx + 55, wall_y - 55, 55, 55),
       pen_rect(cx - 110, wall_y - 80, 220, 25),
       pen_line(cx - 15, wall_y - 80, cx - 15, cy + reach), pen_line(cx + 15, wall_y - 80, cx + 15, cy + reach),
       pen_circle(cx, cy, rose), pen_circle(cx, cy, 32, "thin"), pen_circle(cx, cy, 8, "thin")]
    end

    # A shower tray: its outline and waste, with the head on the back wall.
    def self.draft_shower_tray(w, d)
      cx = w / 2.0
      drain = 45.0
      [pen_rect(0, 0, w, d), pen_circle(cx, d * 0.42, drain), pen_circle(cx, d * 0.42, drain / 2.0, "thin")] +
        draft_shower_head(cx, d)
    end

    def self.draft_capsule(left, right, cy, r, pen)
      styled(horizontal_capsule(left, right, cy, r), pen)
    end

    # ------------------------------------------------------------------
    # Kitchen and laundry
    # ------------------------------------------------------------------

    def self.draft_sink(w, d, bowls, taps = 1)
      p = [pen_rect(0, 0, w, d)]
      gap = 40.0
      bowl_w = (w - 140 - (bowls - 1) * gap) / bowls.to_f
      bowl_d = d - 90 - 150
      bowls.times do |i|
        x = 70 + i * (bowl_w + gap)
        p << pen_round(x, 90, bowl_w, bowl_d, 40)
        p << pen_round(x + 20, 110, bowl_w - 40, bowl_d - 40, 30, "thin")
        p << pen_circle(x + bowl_w / 2.0, 90 + bowl_d / 2.0, 24, "thin")
      end
      if taps == 2
        p << pen_circle(w / 2.0 - 50, d - 45, 20) << pen_circle(w / 2.0 + 50, d - 45, 20)
      else
        p << pen_circle(w / 2.0, d - 45, 22) << pen_line(w / 2.0, d - 67, w / 2.0, 90 + bowl_d + 15)
      end
      p
    end

    def self.draft_burners(centers)
      centers.flat_map { |x, y, r| [pen_circle(x, y, r), pen_circle(x, y, r * 0.45, "thin")] }
    end

    def self.draft_cooktop(w, d)
      [pen_rect(0, 0, w, d)] +
        draft_burners([[160, 175, 86], [440, 175, 68], [160, 455, 68], [440, 455, 86]]) +
        [225, 275, 325, 375].map { |x| pen_circle(x, 45, 14, "thin") }
    end

    def self.draft_range(w, d)
      [pen_rect(0, 0, w, d), pen_line(0, 80, w, 80, "thin")] +
        draft_burners([[150, 210, 78], [450, 210, 64], [150, 450, 64], [450, 450, 78]]) +
        [180, 260, 340, 420].map { |x| pen_circle(x, 40, 13, "thin") }
    end

    # Appliance tops: case, front door line, back control strip.
    def self.draft_appliance(w, d, id)
      p = [pen_rect(0, 0, w, d), pen_line(0, 30, w, 30, "thin")]
      case id
      when "washer", "dryer"
        p << pen_line(0, d - 90, w, d - 90, "thin")
        p << pen_round(35, 60, w - 70, d - 180, 25, "thin")
        p << pen_round(w - 120, d - 68, 80, 46, 10, "thin")
        p << pen_round(40, d - 70, 140, 50, 8, "thin") if id == "washer"
        # Top-mounted lint filter slot at the rear of the lid.
        p << pen_round(w * 0.3, d - 175, w * 0.4, 24, 10, "thin") if id == "dryer"
      when "washer_dryer_stack"
        # A stack is a tall appliance, so it takes the tall-unit cross over
        # the top machine, with that machine's control strip behind it.
        p << pen_line(0, d - 90, w, d - 90, "thin")
        p += draft_cross(35, 60, w - 35, d - 120)
        p << pen_round(w - 120, d - 68, 80, 46, 10, "thin")
      when "washer_top_load"
        p << pen_line(0, d - 140, w, d - 140, "thin")
        p << pen_round(75, 75, w - 150, d - 250, 60)
        p << pen_round(105, 105, w - 210, d - 310, 45, "thin")
        [w - 210, w - 145, w - 80].each { |x| p << pen_circle(x, d - 70, 22, "thin") }
      when "fridge", "fridge_side_by_side", "beverage_cooler_600"
        if id == "fridge_side_by_side"
          p << pen_rect(35, 65, w / 2.0 - 50, d - 100, "thin") << pen_rect(w / 2.0 + 15, 65, w / 2.0 - 50, d - 100, "thin")
          p << pen_line(w / 2.0, 30, w / 2.0, d - 35)
          p << pen_round(w / 2.0 - 70, 5, 50, 20, 8, "thin") << pen_round(w / 2.0 + 20, 5, 50, 20, 8, "thin")
        else
          p << pen_rect(35, 65, w - 70, d - 100, "thin")
          p << pen_round(w / 2.0 - 75, 5, 150, 20, 8, "thin")
        end
      when "freezer"
        p = [pen_rect(0, 0, w, d), pen_round(40, 40, w - 80, d - 80, 20, "thin"),
             pen_round(w / 2.0 - 80, 8, 160, 22, 8, "thin")]
      when "microwave"
        p << pen_line(w - 140, 30, w - 140, d, "thin")
        p << pen_round(35, 60, w - 200, d - 90, 15, "thin")
      when "dishwasher", "dishwasher_compact_457"
        p = draft_counter(w, d) + [pen_round(w / 2.0 - 60, 30, 120, 20, 8, "thin")]
      end
      p
    end

    # Worktop over a row of base units on the working side (front) and a
    # 300 mm seating overhang behind them. The units, their joints and the
    # overhang line sit under the top, so they are hidden; the sink takes the
    # end bay with its tap behind the bowl.
    def self.draft_island(w, d)
      cab = [d - 300.0, d * 0.6].max
      bays = [(w / 600.0).ceil, 1].max
      bay = w / bays.to_f
      p = [pen_rect(0, 0, w, d), pen_rect(25, 25, w - 50, d - 50, "thin"),
           pen_line(25, cab, w - 25, cab, "dashed")]
      (1...bays).each { |i| p << pen_line(bay * i, 25, bay * i, cab, "dashed") }
      cx = w - bay / 2.0
      bowl_w = [450.0, bay - 120].min
      bowl_d = cab - 240
      p << pen_round(cx - bowl_w / 2.0, 90, bowl_w, bowl_d, 40)
      p << pen_round(cx - bowl_w / 2.0 + 20, 110, bowl_w - 40, bowl_d - 40, 30, "thin")
      p << pen_circle(cx, 90 + bowl_d / 2.0, 24, "thin")
      p << pen_circle(cx, cab - 45, 22) << pen_line(cx, cab - 67, cx, 90 + bowl_d + 15)
      p
    end

    # ------------------------------------------------------------------
    # Openings. Swing radii and jamb origins are planning geometry.
    # ------------------------------------------------------------------

    # Every opening sits between two frames, drawn the way the sliding
    # window's are: 40 mm along the wall and 100 mm deep across it unless the
    # opening's options say otherwise. A hinged leaf hangs from the inner
    # face of one frame at its face and swings clear of it, so the open leaf
    # never overlaps a frame; its swing lands on the opposite frame.
    OPENING_FRAME = 40.0
    OPENING_FRAME_DEPTH = 100.0
    OPENING_FRAME_RANGE = [20.0, 300.0].freeze
    OPENING_FRAME_DEPTH_RANGE = [50.0, 400.0].freeze
    DOOR_LEAF_THICKNESS = 40.0
    MIN_DOOR_LEAF = 200.0
    MIN_WINDOW_GLASS = 100.0

    # Frame width along the wall, falling back to the default.
    def self.opening_frame(frame)
      value = frame.nil? ? OPENING_FRAME : frame.to_f
      value.finite? && value > 0 ? value : OPENING_FRAME
    end

    # Frame depth across the wall, falling back to the default.
    def self.opening_frame_depth(depth)
      value = depth.nil? ? OPENING_FRAME_DEPTH : depth.to_f
      value.finite? && value > 0 ? value : OPENING_FRAME_DEPTH
    end

    # Block depth of a hinged door: the frame depth plus the leaf swing.
    def self.hinged_door_depth(w, leaves = 1, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      opening_frame_depth(frame_depth) + (w - 2 * opening_frame(frame)) / leaves.to_f
    end

    # The two frames (no line across the opening, as in CAD door blocks), then each leaf open at 90
    # degrees with its swing.
    def self.draft_hinged_door(w, leaves = 1, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH,
                               leaf_t = DOOR_LEAF_THICKNESS, handle = true)
      f = opening_frame(frame)
      j = opening_frame_depth(frame_depth)
      leaf = (w - 2 * f) / leaves.to_f
      if leaf < MIN_DOOR_LEAF
        raise ArgumentError, "#{f.round} mm frames leave #{leaf.round} mm per leaf; allow at least #{MIN_DOOR_LEAF.round} mm (reduce the frame width or widen the door)."
      end
      p = [pen_rect(0, 0, f, j), pen_rect(w - f, 0, f, j)]
      p += door_leaf(f, j, leaf, leaf_t, handle) << pen_arc(f, j, leaf, 0, 90, "dashed")
      if leaves == 2
        # The leaf is symmetric about its centre line, so the second leaf is
        # the same drawing hung from the other frame.
        p += door_leaf(w - f - leaf_t, j, leaf, leaf_t, handle, w)
        p << pen_arc(w - f, j, leaf, 90, 180, "dashed")
      end
      p
    end

    # One leaf open at 90 degrees, hinged at (hx, hy) and running along +y,
    # with the lock-edge handle CAD door blocks carry at the free end: a plate
    # across the leaf and three prongs running back along it, the outer two
    # clear of the leaf and the middle one down its centre. The leaf's sides
    # stop at the plate, so nothing crosses it.
    def self.door_leaf(hx, hy, leaf, thick, handle = true, right_edge = nil)
      tip = hy + leaf
      cx = hx + thick / 2.0
      half = [50.0, cx - 5.0].min
      half = [half, right_edge - cx - 5.0].min if right_edge
      plate_y = tip - 85
      prong = [100.0, leaf * 0.25].min
      if !handle || half < thick / 2.0 + 10 || leaf < 200
        return [pen_rect(hx, hy, thick, leaf)]
      end
      [pen_line(hx, hy, hx + thick, hy), pen_line(hx, hy, hx, plate_y), pen_line(hx + thick, hy, hx + thick, plate_y),
       pen_rect(cx - half, plate_y, 2 * half, 40),
       pen_line(hx, plate_y + 40, hx, tip), pen_line(hx + thick, plate_y + 40, hx + thick, tip),
       pen_line(hx, tip, hx + thick, tip),
       pen_rect(cx - half, plate_y - prong, 20, prong, "thin"), pen_rect(cx + half - 20, plate_y - prong, 20, prong, "thin"),
       pen_line(cx, plate_y, cx, plate_y - prong, "thin")]
    end

    def self.draft_door(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      draft_hinged_door(w, 1, frame, frame_depth)
    end

    def self.draft_double_door(w, frame = OPENING_FRAME, frame_depth = OPENING_FRAME_DEPTH)
      draft_hinged_door(w, 2, frame, frame_depth)
    end

    # A window is its frame: the outline is the frame depth, the frame
    # widths are the thin lines at each end, and the glass runs between.
    def self.draft_window(w, d = OPENING_FRAME_DEPTH, glass = 2, frame = OPENING_FRAME)
      f = opening_frame(frame)
      if w - 2 * f < MIN_WINDOW_GLASS
        raise ArgumentError, "#{f.round} mm frames leave #{(w - 2 * f).round} mm of glass; allow at least #{MIN_WINDOW_GLASS.round} mm (reduce the frame width or widen the window)."
      end
      p = [pen_rect(0, 0, w, d)]
      p << pen_line(f, 0, f, d, "thin") << pen_line(w - f, 0, w - f, d, "thin")
      if glass == 1
        p << pen_line(f, d / 2.0, w - f, d / 2.0)
      else
        p << pen_line(f, d * 0.44, w - f, d * 0.44) << pen_line(f, d * 0.56, w - f, d * 0.56)
      end
      p
    end

    def self.draft_arrow(x, y, length, head = 12)
      [pen_line(x - length / 2.0, y, x + length / 2.0, y, "thin"),
       pen_line(x + length / 2.0, y, x + length / 2.0 - 25, y + head, "thin"),
       pen_line(x + length / 2.0, y, x + length / 2.0 - 25, y - head, "thin")]
    end

    # Sliding window and door panel types, by panel count. Each letter is a
    # panel from left to right: X slides, O is fixed.
    SLIDING_TYPES = { 2 => "XO", 3 => "XOX", 4 => "OXXO" }.freeze

    # Jambs, then each panel in its track: fixed panels on the outer track,
    # sliding panels on the inner one. Panels on different tracks overlap by
    # 40 mm; two sliding panels meeting on the same track meet at an
    # interlock. Every panel carries its glass line, and an arrow beside
    # each sliding panel shows the way it opens.
    def self.draft_sliding(w, d = OPENING_FRAME_DEPTH, panels = 2, frame = OPENING_FRAME)
      f = opening_frame(frame)
      type = SLIDING_TYPES.fetch(panels.to_i, "XO")
      n = type.length
      clear = w - 2 * f
      if clear / n < 300
        raise ArgumentError, "#{n} sliding panels need at least #{(n * 300 + 2 * f).round} mm width with #{f.round} mm frames."
      end
      p = [pen_rect(0, 0, f, d), pen_rect(w - f, 0, f, d)]
      n.times do |i|
        moving = type[i] == "X"
        left = type[i - 1] if i > 0
        right = type[i + 1] if i < n - 1
        x1 = f + clear * i / n - (left && left != type[i] ? 20 : 0)
        x2 = f + clear * (i + 1) / n + (right && right != type[i] ? 20 : 0)
        y = moving ? d * 0.56 : d * 0.2
        p << pen_rect(x1, y, x2 - x1, d * 0.24)
        p << pen_line(x1 + 20, y + d * 0.12, x2 - 20, y + d * 0.12, "thin")
        next unless moving
        # Sliding panels travel toward the fixed panel they pass.
        toward = if type[i + 1] == "O" then 1 elsif type[i - 1] == "O" && i > 0 then -1 else (i < n / 2.0 ? 1 : -1) end
        length = [(x2 - x1) * 0.3, 240].min
        cx = (x1 + x2) / 2.0
        # The arrow scales with the track so a shallow frame keeps its head
        # clear of the panel above and of the jamb below.
        p += toward > 0 ? draft_arrow(cx, d * 0.9, length, d * 0.06) :
          draft_arrow(cx, d * 0.9, length, d * 0.06).map { |q| mirror_prims_x([q], 2 * cx)[0] }
      end
      p
    end

    # Frame, the clear opening, the pocket the leaf runs into (as long as the
    # opening), then the far frame closing the pocket.
    def self.pocket_door_width(clear, frame = OPENING_FRAME)
      2 * clear + 2 * opening_frame(frame)
    end

    def self.draft_pocket(clear, d = OPENING_FRAME_DEPTH, frame = OPENING_FRAME)
      f = opening_frame(frame)
      mouth = f + clear
      pocket_end = f + 2 * clear
      leaf_x = f + clear * 0.35
      [pen_rect(0, 0, f, d), pen_rect(pocket_end, 0, f, d),
       pen_line(mouth, 0, pocket_end, 0), pen_line(mouth, d, pocket_end, d),
       pen_line(mouth, 0, mouth, d * 0.3), pen_line(mouth, d * 0.7, mouth, d),
       pen_rect(leaf_x, d * 0.38, clear, d * 0.24)] +
        # The head scales with a shallow frame so the arrow stays inside it
        # (0.85 d + 0.12 d); from 100 mm up it is the usual 12 mm.
        draft_arrow(leaf_x + clear * 0.3, d * 0.85, [clear * 0.3, 200].min, [12.0, d * 0.12].min)
    end

    # ------------------------------------------------------------------
    # Stairs. A plan cuts a stair about 1.2 m up: treads below the diagonal
    # break line are thin, those above it are hidden. The walking line runs
    # up from a start dot to an arrow below the break; it is drawn one tread
    # at a time, so it meets each nosing instead of crossing it.
    # ------------------------------------------------------------------

    STAIR_GOING = 260.0

    # Whole treads of about 260 mm fill the given run exactly.
    def self.stair_going(length)
      length / [(length / STAIR_GOING).round, 1].max.to_f
    end

    # Where the cut crosses a flight: a diagonal from (0, b0) to (width, b1)
    # about seven risers up. The zigzag at mid-width dips 70 mm below it.
    def self.stair_break(width, going)
      b0 = going * 4.65
      [b0, b0 + width * 0.52]
    end

    # One straight flight `width` wide and `length` long rising along +Y,
    # with a nosing at every going. Nosings above the break are hidden.
    def self.draft_stair_flight(width, length, going = nil)
      going ||= stair_going(length)
      treads = (length / going).round
      b0, b1 = stair_break(width, going)
      slope = (b1 - b0) / width
      mid = b0 + slope * width * 0.5
      pts = [[0.0, b0], [width * 0.44, b0 + slope * width * 0.44], [width * 0.475, mid + 70],
             [width * 0.525, mid - 70], [width * 0.56, b0 + slope * width * 0.56], [width.to_f, b1]]
      p = []
      pts.each_cons(2) { |(x1, y1), (x2, y2)| p << pen_line(x1, y1, x2, y2) }
      # Each nosing is split wherever it meets the break (the zigzag can
      # cross it more than once): hidden beyond the cut, thin before it.
      (1...treads).each do |i|
        y = going * i
        xs = []
        pts.each_cons(2) do |(x1, y1), (x2, y2)|
          lo, hi = [y1, y2].sort
          xs << x1 + (y - y1) * (x2 - x1) / (y2 - y1) if y > lo && y < hi || (y == y2 && y2 != y1 && x2 < width)
        end
        xs = xs.sort.uniq
        edges = [0.0] + xs + [width.to_f]
        hidden = y > b0
        edges.each_cons(2) do |x1, x2|
          p << pen_line(x1, y, x2, y, hidden ? "dashed" : "thin") if x2 - x1 > 0.5
          hidden = !hidden
        end
      end
      cx = width / 2.0
      tip_tread = ((mid - 71) / going).floor
      tip = going * tip_tread - 50
      p << pen_circle(cx, going / 2.0, 30)
      y = going / 2.0 + 30
      (1...tip_tread).each do |i|
        p << pen_line(cx, y, cx, going * i, "thin")
        y = going * i
      end
      p << pen_line(cx, y, cx, tip, "thin")
      p << pen_line(cx, tip, cx - 45, tip - 110, "thin") << pen_line(cx, tip, cx + 45, tip - 110, "thin")
      p
    end

    def self.stair_minimum_length(width, going = STAIR_GOING)
      stair_break(width, going)[1] + going
    end

    def self.draft_stair_straight(w, d)
      raise ArgumentError, "A straight stair needs at least 600 mm width and #{stair_minimum_length(w).ceil} mm length." if w < 600 || d < stair_minimum_length(w)
      [pen_rect(0, 0, w, d)] + draft_stair_flight(w, d)
    end

    # Quarter-landing stair: a first flight up the left, a square landing,
    # and a second flight to the right, all beyond the break hidden.
    def self.draft_stair_l(w, d)
      b = [1000.0, [w, d].min * 0.36].min
      land = d - b
      if b < 600 || land < stair_minimum_length(b) - STAIR_GOING + 60 || w - b < 3 * STAIR_GOING
        raise ArgumentError, "An L-shaped stair this size leaves no room for its flights; allow at least #{(stair_minimum_length(1000) + 1000).ceil} mm each way."
      end
      p = [pen_line(0, 0, b, 0), pen_line(b, 0, b, land), pen_line(b, land, w, land),
           pen_line(w, land, w, d), pen_line(w, d, 0, d), pen_line(0, d, 0, 0),
           pen_line(0, land, b, land, "dashed"), pen_line(b, land, b, d, "dashed")]
      p += draft_stair_flight(b, land)
      going = stair_going(w - b)
      (1...((w - b) / going).round).each { |i| x = b + going * i; p << pen_line(x, land, x, d, "dashed") }
      p
    end

    # Half-landing (U-shaped) stair: a first flight up the left, a landing
    # across the full width, and a second flight back down the right beside
    # an open well. Everything beyond the break is hidden, as on the L.
    STAIR_U_WELL = 100.0

    def self.draft_stair_u(w, d)
      b = [1000.0, (w - STAIR_U_WELL) / 2.0].min
      land = d - b
      if b < 600 || land < stair_minimum_length(b) - STAIR_GOING + 60
        raise ArgumentError, "A U-shaped stair this size leaves no room for its flights; allow at least #{(1200 + STAIR_U_WELL).ceil} mm wide and #{(stair_minimum_length(600) - STAIR_GOING + 660).ceil} mm long."
      end
      p = [pen_line(0, 0, b, 0), pen_line(b, 0, b, land), pen_line(b, land, w - b, land),
           pen_line(w - b, land, w - b, 0), pen_line(w - b, 0, w, 0), pen_line(w, 0, w, d),
           pen_line(w, d, 0, d), pen_line(0, d, 0, 0),
           pen_line(0, land, b, land, "dashed"), pen_line(w - b, land, w, land, "dashed")]
      p += draft_stair_flight(b, land)
      going = stair_going(land)
      (1...(land / going).round).each { |i| y = going * i; p << pen_line(w - b, y, w, y, "dashed") }
      p
    end

    # Spiral stair in its floor well: twelve 30° treads around a central
    # column, entered at the bottom and rising anticlockwise; the cut falls
    # half a turn up. A non-square well keeps the stair round and centred.
    def self.draft_stair_spiral(w, d)
      raise ArgumentError, "A spiral stair needs at least 1200 mm diameter." if [w, d].min < 1200
      cx = w / 2.0; cy = d / 2.0
      outer = [w, d].min / 2.0 - 20
      column = 90.0
      walk = column + (outer - column) * 0.62
      start = -90.0
      rad = Math::PI / 180
      p = [pen_rect(0, 0, w, d), pen_circle(cx, cy, outer), pen_circle(cx, cy, column)]
      12.times do |k|
        a = (start + 30 * k) * rad
        p << pen_line(cx + column * Math.cos(a), cy + column * Math.sin(a),
                      cx + outer * Math.cos(a), cy + outer * Math.sin(a), k <= 6 ? "thin" : "dashed")
      end
      cut = (start + 195) * rad
      p << pen_line(cx + column * Math.cos(cut), cy + column * Math.sin(cut),
                    cx + outer * Math.cos(cut), cy + outer * Math.sin(cut))
      dot = (start + 15) * rad
      p << pen_circle(cx + walk * Math.cos(dot), cy + walk * Math.sin(dot), 30)
      from = start + 15 + 30.0 / walk / rad
      6.times do |k|
        to = k == 5 ? start + 172 : start + 30 * (k + 1)
        p << pen_arc(cx, cy, walk, from, to, "thin")
        from = to
      end
      tip = (start + 172) * rad
      tx = cx + walk * Math.cos(tip); ty = cy + walk * Math.sin(tip)
      [-1, 1].each do |side|
        back = tip - 110.0 / walk
        off = walk + side * 45
        p << pen_line(tx, ty, cx + off * Math.cos(back), cy + off * Math.sin(back), "thin")
      end
      p
    end

    def self.draft_stair(id, w, d)
      case id
      when "stair_l" then draft_stair_l(w, d)
      when "stair_u" then draft_stair_u(w, d)
      when "stair_winder" then draft_stair_winder(w, d)
      when "stair_spiral" then draft_stair_spiral(w, d)
      else draft_stair_straight(w, d)
      end
    end

    # Sectional overhead door: jamb reveals, the door closed at the inner
    # face of the opening, and its raised position hidden overhead with its
    # panel joints.
    def self.draft_garage_door(w, d)
      p = [pen_line(0, 0, 0, 105), pen_line(w, 0, w, 105), pen_rect(0, 105, w, 45),
           pen_line(0, 150, 0, d, "dashed"), pen_line(w, 150, w, d, "dashed"), pen_line(0, d, w, d, "dashed")]
      (1...4).each { |i| y = 150 + (d - 150) * i / 4.0; p << pen_line(0, y, w, y, "dashed") }
      p
    end

    # ------------------------------------------------------------------
    # Music
    # ------------------------------------------------------------------

    def self.draft_piano_bench(x, y)
      [pen_round(x, y, 760, 340, 40), pen_round(x + 30, y + 30, 700, 280, 25, "thin")]
    end

    # Upright: case against the wall, keyboard projecting in front of it,
    # bench pulled up to the keys.
    def self.draft_piano_upright(w, d)
      case_y = d - 420
      [pen_rect(0, case_y, w, 420), pen_rect(70, case_y - 180, w - 140, 180),
       pen_line(90, case_y - 110, w - 90, case_y - 110, "thin")] + draft_piano_bench(w / 2.0 - 380, 30)
    end

    # Grand: straight bass side, treble side bending in to the tail,
    # keyboard between its cheeks at the front, music desk behind the keys.
    def self.draft_piano_grand(w, d)
      f = d - 1700
      k = w / 1500.0
      [pen_line(0, f, w, f), pen_line(w, f, w, f + 550),
       pen_curve(w, f + 550, w, f + 950, 1050 * k, f + 900, 900 * k, f + 1300),
       pen_curve(900 * k, f + 1300, 820 * k, f + 1600, 250 * k, f + 1700, 0, f + 1480),
       pen_line(0, f + 1480, 0, f),
       pen_line(90, f, 90, f + 180), pen_line(w - 90, f, w - 90, f + 180), pen_line(0, f + 180, w, f + 180),
       pen_line(90, f + 100, w - 90, f + 100, "thin"),
       pen_round(350 * k, f + 250, 800 * k, 60, 10, "thin")] + draft_piano_bench(w / 2.0 - 380, f - 500)
    end

    # ------------------------------------------------------------------
    # Recreation
    # ------------------------------------------------------------------

    # Pool table: rails, the cloth's cushion edge broken at six pockets, the
    # fifteen balls racked with the apex on the foot spot, the cue ball on the
    # head spot, and a cue resting along the near cushion.
    def self.draft_pool_table(w, d)
      rail = 150.0; pocket = 55.0
      x1 = rail; x2 = w - rail; y1 = rail; y2 = d - rail; mid = w / 2.0
      p = [pen_round(0, 0, w, d, 60)]
      [y1, y2].each do |y|
        p << pen_line(x1 + pocket, y, mid - pocket, y) << pen_line(mid + pocket, y, x2 - pocket, y)
      end
      p << pen_line(x1, y1 + pocket, x1, y2 - pocket) << pen_line(x2, y1 + pocket, x2, y2 - pocket)
      [[x1, y1], [mid, y1], [x2, y1], [x1, y2], [mid, y2], [x2, y2]].each { |x, y| p << pen_circle(x, y, pocket) }
      # Balls scale with the cloth so a resized table keeps its rack inside it.
      ball = [28.5, (y2 - y1) / 40.0].min
      foot = x1 + (x2 - x1) * 0.75; cy = d / 2.0
      5.times do |row|
        (row + 1).times do |i|
          p << pen_circle(foot + row * ball * Math.sqrt(3), cy + (i - row / 2.0) * ball * 2, ball, "thin")
        end
      end
      p << pen_circle(x1 + (x2 - x1) * 0.25, cy, ball)
      p + draft_pool_cue(x1 + (x2 - x1) * 0.1, y2 - (y2 - y1) * 0.06, x1 + (x2 - x1) * 0.76, y2 - (y2 - y1) * 0.14)
    end

    # A cue from butt to tip: a tapering shaft, the wrap near the butt and
    # the ferrule behind the tip.
    def self.draft_pool_cue(bx, by, tx, ty)
      len = Math.hypot(tx - bx, ty - by)
      ux = (tx - bx) / len; uy = (ty - by) / len; nx = -uy; ny = ux
      at = lambda { |s, half| [bx + ux * len * s + nx * half, by + uy * len * s + ny * half] }
      butt = 15.0; tip = 6.5
      half = lambda { |s| butt + (tip - butt) * s }
      a, b = at.call(0.0, butt), at.call(0.0, -butt)
      c, e = at.call(1.0, tip), at.call(1.0, -tip)
      p = [pen_line(a[0], a[1], c[0], c[1]), pen_line(b[0], b[1], e[0], e[1]),
           pen_line(a[0], a[1], b[0], b[1]), pen_line(c[0], c[1], e[0], e[1])]
      [0.2, 0.3, 0.98].each do |s|
        q, r = at.call(s, half.call(s)), at.call(s, -half.call(s))
        p << pen_line(q[0], q[1], r[0], r[1], "thin")
      end
      p
    end

    # Table tennis: the net across the middle and the centre line, drawn in
    # halves that meet at the net, with a bat resting on each half and a
    # ball by the net. The bats sit clear of both lines.
    def self.draft_table_tennis(w, d)
      [pen_rect(0, 0, w, d), pen_line(w / 2.0, 0, w / 2.0, d),
       pen_line(0, d / 2.0, w / 2.0, d / 2.0, "thin"), pen_line(w / 2.0, d / 2.0, w, d / 2.0, "thin")] +
        draft_table_tennis_bat(w * 0.22, d * 0.62, -45) + draft_table_tennis_bat(w * 0.78, d * 0.36, 135) +
        [pen_circle(w * 0.58, d * 0.7, 20)]
    end

    # A bat: round blade and a handle leaving it along local -y, turned by
    # `deg` about the blade centre. The handle sides start on the blade edge
    # so no line crosses the rubber.
    def self.draft_table_tennis_bat(cx, cy, deg)
      r = 80.0; hw = 15.0; len = 105.0
      y0 = -Math.sqrt(r * r - hw * hw); y1 = -r - len
      bat = [pen_circle(0, 0, r), pen_circle(0, 0, r - 12, "thin"),
             pen_line(-hw, y0, -hw, y1 + 8), pen_line(hw, y0, hw, y1 + 8),
             pen_curve(-hw, y1 + 8, -hw, y1 + 2, -hw + 2, y1, -hw + 8, y1),
             pen_line(-hw + 8, y1, hw - 8, y1),
             pen_curve(hw - 8, y1, hw - 2, y1, hw, y1 + 2, hw, y1 + 8)]
      rotated_primitives(bat, 0, 0, deg * Math::PI / 180, cx, cy)
    end

    # Treadmill: deck and belt, motor hood and console at the front, and the
    # handrails reaching back from the console.
    def self.draft_treadmill(w, d)
      deck_x = w * 0.11; deck_w = w - 2 * deck_x
      hood = d - 280
      [pen_round(deck_x, 0, deck_w, hood, 40), pen_round(deck_x + 70, 50, deck_w - 140, hood - 100, 20, "thin"),
       pen_round(deck_x, hood, deck_w, 180, 40), pen_round(0, d - 100, w, 100, 40),
       pen_line(40, d - 500, 40, d - 100, "thin"), pen_line(w - 40, d - 500, w - 40, d - 100, "thin")]
    end

    # ------------------------------------------------------------------
    # Utility and outdoor
    # ------------------------------------------------------------------

    def self.draft_water_heater(w, d)
      cx = w / 2.0; cy = d / 2.0
      r = [w, d].min / 2.0 - 10
      [pen_circle(cx, cy, r), pen_circle(cx, cy, r - 35, "thin"), pen_circle(cx, cy, r * 0.2, "thin"),
       pen_circle(cx - r * 0.25, cy + r * 0.55, 20), pen_circle(cx + r * 0.25, cy + r * 0.55, 20)]
    end

    # Top-discharge condenser: casing, fan guard rings and hub, and the
    # service-valve cover in a corner clear of the fan.
    def self.draft_ac_condenser(w, d)
      cx = w / 2.0; cy = d / 2.0
      r = [w, d].min * 0.42
      [pen_round(0, 0, w, d, 40), pen_circle(cx, cy, r),
       pen_circle(cx, cy, r * 0.79, "thin"), pen_circle(cx, cy, r * 0.58, "thin"), pen_circle(cx, cy, r * 0.37, "thin"),
       pen_circle(cx, cy, r * 0.16), pen_round(w - 130, 20, 110, 150, 10, "thin")]
    end

    # Indoor air-conditioning units, drawn as CAD AC blocks draw them.
    # Wall split, seen from above with its back to the wall: the top intake
    # grille between the end caps, and the front lip over the louver.
    def self.draft_ac_wall(w, d)
      p = [pen_round(0, 0, w, d, 35), pen_line(25, 35, w - 25, 35, "thin"),
           pen_line(45, 35, 45, d, "thin"), pen_line(w - 45, 35, w - 45, d, "thin")]
      y = 70.0
      while y < d - 30
        p << pen_line(70, y, w - 70, y, "thin")
        y += 25
      end
      p
    end

    # A cassette's vane outlet: a slot with the vane line along it.
    def self.ac_vane(x, y, len, depth, horizontal)
      if horizontal
        [pen_round(x, y, len, depth, 8), pen_line(x + 20, y + depth / 2.0, x + len - 20, y + depth / 2.0, "thin")]
      else
        [pen_round(x, y, depth, len, 8), pen_line(x + depth / 2.0, y + 20, x + depth / 2.0, y + len - 20, "thin")]
      end
    end

    # Slatted intake grille in `strips` strips between x1..x2, y1..y2.
    def self.ac_grille(x1, y1, x2, y2, strips, pitch)
      p = [pen_rect(x1, y1, x2 - x1, y2 - y1)]
      sw = (x2 - x1) / strips.to_f
      (1...strips).each { |i| p << pen_line(x1 + sw * i, y1, x1 + sw * i, y2) }
      strips.times do |i|
        y = y1 + pitch
        while y < y2 - pitch / 2.0
          p << pen_line(x1 + sw * i + 12, y, x1 + sw * (i + 1) - 12, y, "thin")
          y += pitch
        end
      end
      p
    end

    # 4-way ceiling cassette as seen from below: the panel, a vane outlet
    # along each side and the central intake grille.
    def self.draft_ac_cassette4(w, d)
      m = w * 0.063
      vane = w * 0.65
      depth = [w * 0.053, 50.0].min
      g = w * 0.285
      p = [pen_round(0, 0, w, d, 12)]
      p += ac_vane((w - vane) / 2.0, m, vane, depth, true) + ac_vane((w - vane) / 2.0, d - m - depth, vane, depth, true)
      p += ac_vane(m, (d - vane) / 2.0, vane, depth, false) + ac_vane(w - m - depth, (d - vane) / 2.0, vane, depth, false)
      p + ac_grille(w / 2.0 - g, d / 2.0 - g, w / 2.0 + g, d / 2.0 + g, 4, w > 800 ? 30.0 : 25.0)
    end

    # 1-way ceiling cassette as seen from below: the panel, one long vane
    # outlet along the front and the intake grille behind it.
    def self.draft_ac_cassette1(w, d)
      p = [pen_round(0, 0, w, d, 12)]
      p += ac_vane(80, 45, w - 160, 55, true)
      p + ac_grille(80, 150, w - 80, d - 45, 6, 28.0)
    end

    def self.draft_hot_tub(w, d)
      [pen_round(0, 0, w, d, 200), pen_round(150, 150, w - 300, d - 300, 320),
       pen_round(260, 300, 480, d - 700, 140, "thin"),
       pen_round(w - 1350, d - 1650, 1000, 1000, 250, "thin"),
       pen_round(w / 2.0 - 150, d - 120, 300, 70, 12, "thin")]
    end

    # The canopy is overhead, so it and its ribs are hidden; the pole and
    # the weighted base stand on the ground.
    def self.draft_patio_umbrella(w, d)
      cx = w / 2.0; cy = d / 2.0
      r = [w, d].min / 2.0 - 10
      corners = (0...8).map { |i| a = (22.5 + 45 * i) * Math::PI / 180; [cx + r * Math.cos(a), cy + r * Math.sin(a)] }
      p = corners.each_with_index.map { |(x, y), i| pen_line(x, y, corners[(i + 1) % 8][0], corners[(i + 1) % 8][1], "dashed") }
      corners.each { |x, y| p << pen_line(cx, cy, x, y, "dashed") }
      p << pen_round(cx - 250, cy - 250, 500, 500, 30, "thin") << pen_circle(cx, cy, 30)
      p
    end

    # ------------------------------------------------------------------
    # Swimming pools. The outer line is the coping, the inner the water's
    # edge; the shallow end is on the left. Entry steps sit in a shallow-end
    # corner, the shallow-to-deep floor break and anything else under water
    # is hidden, and the ladder's handrails stand on the coping.
    # ------------------------------------------------------------------

    POOL_COPING = 300.0

    def self.draft_pool(kind, w, d)
      return draft_turn(draft_pool(kind, d, w), d, w, 1) if d > w
      c = POOL_COPING
      x1 = c; y1 = c; x2 = w - c; y2 = d - c
      ww = x2 - x1; wd = y2 - y1
      raise ArgumentError, "A pool needs at least #{(1500 + 2 * c).round} × #{(1200 + 2 * c).round} mm including its coping." if ww < 1500 || wd < 1200
      p = [pen_rect(0, 0, w, d), pen_rect(x1, y1, ww, wd)]
      steps = kind == "plunge" ? 2 : 3
      sw = [1500.0, wd * 0.45].min
      steps.times { |i| p << pen_line(x1 + 300 * (i + 1), y1, x1 + 300 * (i + 1), y1 + sw, "thin") }
      p << pen_line(x1, y1 + sw, x1 + 300 * steps, y1 + sw, "thin")
      if kind == "lap"
        # A lane line down the middle of the lap pool.
        p << pen_line(x1, (y1 + y2) / 2.0, x2, (y1 + y2) / 2.0, "thin")
      elsif kind == "rect"
        p << pen_line(x1 + ww * 0.45, y1, x1 + ww * 0.45, y2, "dashed")
        p << pen_round(x1 + ww * 0.78 - 150, (y1 + y2) / 2.0 - 150, 300, 300, 20, "thin")
      end
      unless kind == "plunge"
        ly = y2 - [900.0, wd * 0.6].min
        p << pen_round(x2 - 160, ly, 150, 500, 20, "thin")
        p << pen_circle(x2 + c / 2.0, ly + 50, 25) << pen_circle(x2 + c / 2.0, ly + 450, 25)
      end
      p
    end

    # Freeform kidney pool: a smooth closed curve with a deep dent along one
    # long side and a fuller lobe at one end, fitted to the footprint. The
    # water's edge is the same curve drawn 300 mm in toward its centre, so
    # the two outlines can never cross. Both pass through 24 points as curves.
    KIDNEY_SAMPLES = 24

    def self.kidney_unit(t)
      delta = Math.atan2(Math.sin(t - Math::PI / 2), Math.cos(t - Math::PI / 2))
      g = (1 - 0.42 * Math.exp(-(delta / 0.6)**2)) * (1 + 0.18 * Math.cos(t))
      [g * Math.cos(t), g * 0.62 * Math.sin(t)]
    end

    def self.kidney_curve(pts)
      n = pts.length
      (0...n).map do |k|
        a, b, c, e = pts[(k - 1) % n], pts[k], pts[(k + 1) % n], pts[(k + 2) % n]
        pen_curve(b[0], b[1], b[0] + (c[0] - a[0]) / 6.0, b[1] + (c[1] - a[1]) / 6.0,
                  c[0] - (e[0] - b[0]) / 6.0, c[1] - (e[1] - b[1]) / 6.0, c[0], c[1])
      end
    end

    def self.draft_pool_kidney(w, d)
      unit = (0...KIDNEY_SAMPLES).map { |k| kidney_unit(2 * Math::PI * k / KIDNEY_SAMPLES) }
      xs = unit.map(&:first); ys = unit.map(&:last)
      sx = (w - 80.0) / (xs.max - xs.min); sy = (d - 80.0) / (ys.max - ys.min)
      ox = 40 - sx * xs.min; oy = 40 - sy * ys.min
      outer = unit.map { |x, y| [ox + sx * x, oy + sy * y] }
      water = unit.map do |x, y|
        len = Math.hypot(sx * x, sy * y)
        k = [(len - POOL_COPING) / len, 0.2].max
        [ox + sx * x * k, oy + sy * y * k]
      end
      p = kidney_curve(outer) + kidney_curve(water)
      # Ladder handrails on the coping at the fuller end.
      [-0.1, 0.1].each do |a|
        x, y = kidney_unit(a)
        len = Math.hypot(sx * x, sy * y)
        k = (len - POOL_COPING / 2.0) / len
        p << pen_circle(ox + sx * x * k, oy + sy * y * k, 25)
      end
      p
    end

    # Pool sun lounger, head at the back: frame, the backrest hinge, seat and
    # back pads either side of it, a head pillow, and the wheels at the head
    # end hidden beneath the frame.
    def self.draft_sun_lounger(w, d, x = 0, y = 0)
      back = [d * 0.37, 750.0].min
      hinge = d - back
      p = [pen_round(0, 0, w, d, 60), pen_line(0, hinge, w, hinge),
           pen_round(40, 40, w - 80, hinge - 60, 40, "thin"),
           pen_round(40, hinge + 20, w - 80, back - 60, 40, "thin"),
           pen_round(w / 2.0 - 200, d - 230, 400, 170, 60, "thin"),
           pen_round(10, d - 190, 60, 150, 20, "dashed"), pen_round(w - 70, d - 190, 60, 150, 20, "dashed")]
      moved(p, x, y)
    end

    # Two loungers either side of a low side table level with their heads.
    def self.draft_sun_lounger_pair(w, d)
      lounger = 700.0
      table = w - 2 * lounger - 200
      draft_sun_lounger(lounger, d) + draft_sun_lounger(lounger, d, w - lounger, 0) +
        [pen_round(lounger + 100, d - 650, table, table, 30), pen_round(lounger + 130, d - 620, table - 60, table - 60, 15, "thin")]
    end

    def self.draft_wheelie_bin(w, d)
      [pen_round(0, 0, w, d - 80, 50), pen_round(w / 2.0 - 100, 20, 200, 40, 12, "thin"),
       pen_line(40, d - 120, w - 40, d - 120, "thin"), pen_rect(40, d - 80, w - 80, 40),
       pen_round(10, d - 180, 80, 170, 20, "dashed"), pen_round(w - 90, d - 180, 80, 170, 20, "dashed")]
    end

    # ------------------------------------------------------------------
    # Site
    # ------------------------------------------------------------------

    CAR_CABINS = {
      "car" => [0.27, 0.69], "car_compact" => [0.19, 0.70], "car_suv" => [0.16, 0.72],
      "car_pickup" => [0.44, 0.73], "car_panel_van" => [0.52, 0.78], "car_sports" => [0.31, 0.67]
    }.freeze

    # Per type: windscreen and rear-glass lengths and how long the rounded
    # nose and tail are, as fractions of length. Vans and SUVs are boxier.
    CAR_SHAPES = {
      "car" => { "glass" => 0.10, "rear_glass" => 0.07, "nose" => 0.06, "tail" => 0.05, "trunk" => true },
      "car_compact" => { "glass" => 0.10, "rear_glass" => 0.05, "nose" => 0.06, "tail" => 0.045 },
      "car_suv" => { "glass" => 0.09, "rear_glass" => 0.04, "nose" => 0.05, "tail" => 0.035, "rails" => true },
      "car_pickup" => { "glass" => 0.09, "rear_glass" => 0.035, "nose" => 0.05, "tail" => 0.03 },
      "car_panel_van" => { "glass" => 0.08, "rear_glass" => 0.0, "nose" => 0.045, "tail" => 0.03 },
      "car_sports" => { "glass" => 0.12, "rear_glass" => 0.08, "nose" => 0.08, "tail" => 0.05, "trunk" => true }
    }.freeze

    # Car in plan, front at the top, drawn the way CAD car blocks are: the
    # body narrowing into a rounded nose and tail, the glasshouse
    # (windscreen, A-pillars, roof, B-pillar, rear window), bonnet creases,
    # head and tail lights, door seams and wing mirrors. Tyres are under the
    # body and are not drawn.
    def self.draft_car(w, d, id)
      rear, front = CAR_CABINS.fetch(id)
      shape = CAR_SHAPES.fetch(id)
      m = 70.0
      cx = w / 2.0
      hb = (w - 2 * m) / 2.0
      nose = d * shape["nose"]
      tail = d * shape["tail"]
      # Body, left half: nose, flank (slightly waisted at the doors), tail.
      left = [
        pen_curve(cx, d, cx - hb * 0.6, d, cx - hb * 0.95, d - nose * 0.25, cx - hb * 0.95, d - nose),
        pen_curve(cx - hb * 0.95, d - nose, cx - hb * 0.98, d - nose - d * 0.06, cx - hb, d - d * 0.2, cx - hb, d - d * 0.25),
        pen_curve(cx - hb, d - d * 0.25, cx - hb * 0.99, d * 0.6, cx - hb * 0.99, d * 0.4, cx - hb, d * 0.25),
        pen_curve(cx - hb, d * 0.25, cx - hb, d * 0.15, cx - hb * 0.97, tail + d * 0.03, cx - hb * 0.95, tail),
        pen_curve(cx - hb * 0.95, tail, cx - hb * 0.95, tail * 0.25, cx - hb * 0.6, 0, cx, 0)
      ]
      p = left + mirror_prims_x(left, w)
      gw = hb * 0.86
      gr = hb * 0.70
      yf = d * front
      yt = yf - d * shape["glass"]
      yr = d * rear
      yrt = yr + d * shape["rear_glass"]
      # Glasshouse: windscreen, roof edges, side-window belt, pillars.
      p << pen_curve(cx - gw, yf, cx - gw * 0.5, yf + d * 0.025, cx + gw * 0.5, yf + d * 0.025, cx + gw, yf)
      p << pen_curve(cx - gr, yt, cx - gr * 0.5, yt + d * 0.012, cx + gr * 0.5, yt + d * 0.012, cx + gr, yt)
      [-1, 1].each do |s|
        p << pen_line(cx + s * gw, yf, cx + s * gr, yt)
        p << pen_line(cx + s * gw, yf, cx + s * gw, yr)
        p << pen_line(cx + s * gr, yt, cx + s * gr, yrt)
      end
      if shape["rear_glass"] > 0
        p << pen_curve(cx - gr, yrt, cx - gr * 0.5, yrt - d * 0.008, cx + gr * 0.5, yrt - d * 0.008, cx + gr, yrt)
        p << pen_curve(cx - gw, yr, cx - gw * 0.5, yr - d * 0.015, cx + gw * 0.5, yr - d * 0.015, cx + gw, yr)
        [-1, 1].each { |s| p << pen_line(cx + s * gw, yr, cx + s * gr, yrt) }
      else
        p << pen_line(cx - gw, yr, cx + gw, yr)
        [-1, 1].each { |s| p << pen_line(cx + s * gw, yr, cx + s * gr, yrt) }
      end
      # B-pillar across the side windows, and the door seam below it.
      unless id == "car_panel_van"
        yb = yt - (yt - yrt) * (id == "car_pickup" ? 0.5 : 0.42)
        [-1, 1].each do |s|
          p << pen_line(cx + s * gw, yb, cx + s * gr, yb)
          p << pen_line(cx + s * hb * 0.96, yb, cx + s * gw, yb, "thin")
        end
      end
      # Bonnet creases, headlights and tail lights.
      [-1, 1].each do |s|
        p << pen_line(cx + s * hb * 0.42, yf + d * 0.035, cx + s * hb * 0.36, d - nose - d * 0.01, "thin")
        head = [cx + s * hb * 0.86, d - nose - d * 0.02, cx + s * hb * 0.5, d - d * 0.035]
        p << pen_line(*head, "thin")
        p << pen_curve(head[0], head[1], cx + s * hb * 0.9, d - d * 0.045, cx + s * hb * 0.72, d - d * 0.028,
                       head[2], head[3], "thin")
        lamp = [cx + s * hb * 0.86, tail + d * 0.02, cx + s * hb * 0.6, d * 0.022]
        p << pen_line(*lamp, "thin")
        p << pen_curve(lamp[0], lamp[1], cx + s * hb * 0.89, tail * 0.8, cx + s * hb * 0.76, d * 0.016,
                       lamp[2], lamp[3], "thin")
      end
      if shape["trunk"]
        yk = yr - d * 0.075
        p << pen_curve(cx - hb * 0.85, yk, cx - hb * 0.4, yk - d * 0.01, cx + hb * 0.4, yk - d * 0.01, cx + hb * 0.85, yk, "thin")
      end
      if shape["rails"]
        [-1, 1].each { |s| p << pen_line(cx + s * gr * 0.82, yrt + d * 0.02, cx + s * gr * 0.82, yt - d * 0.02, "thin") }
      end
      case id
      when "car_pickup"
        p << pen_round(cx - hb * 0.84, d * 0.05, hb * 1.68, d * 0.33, 40)
        p << pen_round(cx - hb * 0.76, d * 0.07, hb * 1.52, d * 0.29, 30, "thin")
      when "car_panel_van"
        p << pen_round(cx - gw, d * 0.05, gw * 2, yr - d * 0.07, 60, "thin")
        [0.15, 0.25, 0.35, 0.45].each { |f| p << pen_line(cx - gw + 40, d * f, cx + gw - 40, d * f, "thin") }
      end
      mirror_y = yf - d * 0.02
      p << pen_round(0, mirror_y, m, 110, 30) << pen_round(w - m, mirror_y, m, 110, 30)
      p
    end

    # Smooth symmetric outline through [y, half width] knots, front to back,
    # starting and ending on the centreline (Catmull-Rom as cubic curves).
    def self.smooth_outline(cx, knots, pen = "normal")
      pts = knots.map { |y, hw| [cx - hw, y] }
      ext = [[2 * cx - pts[1][0], pts[1][1]]] + pts + [[2 * cx - pts[-2][0], pts[-2][1]]]
      left = (1...ext.length - 2).map do |i|
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        pen_curve(p1[0], p1[1], p1[0] + (p2[0] - p0[0]) / 6.0, p1[1] + (p2[1] - p0[1]) / 6.0,
                  p2[0] - (p3[0] - p1[0]) / 6.0, p2[1] - (p3[1] - p1[1]) / 6.0, p2[0], p2[1], pen)
      end
      left + mirror_prims_x(left, 2 * cx)
    end

    # Knobbly tread: chevrons across a tyre between y1 and y2, pointing
    # down (dir 1) or up (dir -1).
    def self.tyre_tread(cx, tyre_w, y1, y2, dir = 1)
      p = []
      y = y2 - 40
      while y > y1 + 25
        tip = y - 14 * dir
        p << pen_line(cx - tyre_w * 0.3, y, cx, tip, "thin") << pen_line(cx, tip, cx + tyre_w * 0.3, y, "thin")
        y -= 42
      end
      p
    end

    # Motorcycles and scooters in plan, front at the top, drawn like CAD
    # bike blocks: tyres with knobbly tread where they show ahead of and
    # behind the machine, the headlight between the fork tubes, the top
    # clamp and its dials, the bar with grips, levers and mirrors on stalks,
    # one continuous body (tank, seat and tail) with the filler cap, seat
    # step and tail light, finned engine cases and footpegs either side, and
    # the exhaust. Touring bikes add a windscreen, floorboards and panniers,
    # sport bikes a fairing nose, clip-ons and a pointed tail, scooters an
    # apron and floorboard.
    def self.draft_two_wheeler(w, d, id)
      cx = w / 2.0
      scooter = id == "scooter"
      touring = id == "motorcycle_touring"
      sport = id == "motorcycle_sport"
      tyre_w = [w * 0.16, touring ? 160.0 : 120.0].min
      front_y = d * (scooter ? 0.795 : (touring ? 0.765 : 0.78))
      tail_y = d * 0.205
      p = []
      # Tyres with a mudguard over the front one.
      p << pen_round(cx - tyre_w / 2.0, front_y, tyre_w, d - front_y, tyre_w * 0.45)
      p << pen_round(cx - tyre_w / 2.0, 0, tyre_w, tail_y - 5, tyre_w * 0.45)
      guard = front_y + (d - front_y) * 0.5
      p << pen_round(cx - tyre_w * 0.36, front_y + 20, tyre_w * 0.72, guard - front_y - 20, tyre_w * 0.3, "thin")
      p += tyre_tread(cx, tyre_w, guard, d)
      p += tyre_tread(cx, tyre_w, 0, tail_y * 0.62, -1)
      # Top clamp and dials; headlight and fork tubes ahead of it.
      clamp_y = d * (scooter ? 0.72 : 0.675)
      clamp_h = d * 0.026
      clamp_top = clamp_y + clamp_h
      p << pen_round(cx - 85, clamp_y, 170, clamp_h, 12)
      p << pen_circle(cx - 38, clamp_y + clamp_h / 2.0, 14, "thin") << pen_circle(cx + 38, clamp_y + clamp_h / 2.0, 14, "thin")
      unless touring || sport
        fork = tyre_w / 2.0 + 15
        [-1, 1].each { |s| p << pen_line(cx + s * fork, clamp_top, cx + s * fork, front_y + (d - front_y) * 0.3) }
        gap = front_y - clamp_top
        p << pen_ellipse(cx, clamp_top + gap / 2.0, fork - 12, gap / 2.0 - 6)
        p << pen_ellipse(cx, clamp_top + gap / 2.0, fork - 32, gap / 2.0 - 22, "thin")
      end
      # Bar, grips, levers ahead of the grips, and mirrors on stalks.
      bar_y = clamp_y - d * 0.012
      reach = sport ? 0.3 : 0.42
      grip_w = w * 0.09
      grip_h = d * 0.022
      p << pen_line(cx - w * reach + grip_w, bar_y, cx + w * reach - grip_w, bar_y)
      [-1, 1].each do |s|
        inner = cx + s * (w * reach - grip_w)
        p << pen_round(s < 0 ? inner - grip_w : inner, bar_y - grip_h / 2.0, grip_w, grip_h, 8)
        p << pen_line(inner, bar_y + grip_h / 2.0 + 10, inner + s * grip_w * 0.9, bar_y + grip_h / 2.0 + 30, "thin")
        if touring || sport
          # Mirrors sit on the fairing, clear of the screen.
          edge = cx + s * (w * (touring ? 0.3 : 0.2) + 10)
          p << pen_round(s < 0 ? edge - 75 : edge, clamp_top, 75, 38, 12)
        else
          stalk = cx + s * 120
          tip = cx + s * w * 0.26
          p << pen_line(stalk, bar_y, tip, bar_y + d * 0.045, "thin")
          p << pen_round(s < 0 ? tip - 75 : tip, bar_y + d * 0.045, 75, 38, 12)
        end
      end
      if touring
        p << pen_curve(cx - w * 0.3, clamp_top + 15, cx - w * 0.2, front_y - 30, cx + w * 0.2, front_y - 30,
                       cx + w * 0.3, clamp_top + 15)
        p << pen_curve(cx - w * 0.24, clamp_top + 15, cx - w * 0.15, front_y - 60, cx + w * 0.15, front_y - 60,
                       cx + w * 0.24, clamp_top + 15, "thin")
      elsif sport
        p << pen_curve(cx - w * 0.2, clamp_top + 10, cx - w * 0.16, front_y - 60, cx - 40, front_y - 12, cx, front_y - 12)
        p << pen_curve(cx, front_y - 12, cx + 40, front_y - 12, cx + w * 0.16, front_y - 60, cx + w * 0.2, clamp_top + 10)
        p << pen_line(cx - w * 0.2, clamp_top + 10, cx + w * 0.2, clamp_top + 10, "thin")
      end
      # One continuous body from behind the bar to the tail.
      top = bar_y - grip_h / 2.0 - 20
      seat_front = d * (scooter ? 0.47 : 0.47)
      if scooter
        knots = [[top, 0], [top - 10, w * 0.26], [d * 0.64, w * 0.3], [d * 0.615, w * 0.21],
                 [d * 0.48, w * 0.2], [d * 0.4, w * 0.22], [d * 0.29, w * 0.19], [d * 0.225, w * 0.09], [tail_y + 5, 0]]
        p += smooth_outline(cx, knots)
        p << pen_line(cx - w * 0.21, d * 0.615, cx + w * 0.21, d * 0.615, "thin")
        p << pen_round(cx - w * 0.15, seat_front + 20, w * 0.3, d * 0.6 - seat_front - 20, 30, "thin")
        p << pen_round(cx - w * 0.15, d * 0.26, w * 0.3, seat_front - d * 0.26, 45)
        p << pen_line(cx - w * 0.15 + 20, d * 0.36, cx + w * 0.15 - 20, d * 0.36, "thin")
      else
        tw = w * (touring ? 0.2 : (sport ? 0.17 : 0.19))
        sw = w * (touring ? 0.14 : (sport ? 0.085 : 0.105))
        tail = sport ? w * 0.02 : w * 0.06
        knots = [[top, 0], [top - d * 0.012, tw * 0.6], [d * 0.6, tw], [d * 0.53, tw * 0.92],
                 [seat_front, sw], [d * 0.33, sw], [d * 0.26, sw * 0.8], [d * 0.215, tail], [tail_y + 5, 0]]
        p += smooth_outline(cx, knots)
        p << pen_curve(cx - sw, seat_front, cx - sw * 0.5, seat_front + 25, cx + sw * 0.5, seat_front + 25, cx + sw, seat_front, "thin")
        p << pen_line(cx - sw + 15, d * 0.35, cx + sw - 15, d * 0.35, "thin")
        p << pen_circle(cx, d * 0.585, 26, "thin")
        # Finned engine cases either side of the tank.
        ew = w * (touring ? 0.13 : 0.11)
        [-1, 1].each do |s|
          ex = s < 0 ? cx - tw - 25 - ew : cx + tw + 25
          p << pen_round(ex, d * 0.5, ew, d * 0.085, 25)
          (1..3).each { |i| p << pen_line(ex + 15, d * 0.5 + d * 0.085 * i / 4.0, ex + ew - 15, d * 0.5 + d * 0.085 * i / 4.0, "thin") }
        end
      end
      p << pen_round(cx - 25, d * 0.245, 50, d * 0.012, 6, "thin")
      # Footpegs, or floorboards on a tourer.
      [-1, 1].each do |s|
        pw = touring ? w * 0.13 : w * 0.1
        px = s < 0 ? cx - w * 0.36 : cx + w * 0.36 - pw
        p << pen_round(px, d * (touring ? 0.4 : 0.425), pw, d * (touring ? 0.06 : 0.018), 8)
      end
      # Exhaust along the rear wheel on the right, with its end cap.
      ex = cx + [tyre_w / 2.0 + 25, w * 0.14].max
      p << pen_round(ex, d * 0.05, w * 0.085, d * 0.16, 30)
      p << pen_line(ex + 12, d * 0.05 + 25, ex + w * 0.085 - 12, d * 0.05 + 25, "thin")
      if touring
        p << pen_round(w * 0.02, d * 0.06, w * 0.2, d * 0.2, 35) << pen_round(w * 0.78, d * 0.06, w * 0.2, d * 0.2, 35)
      end
      p
    end

    # The handlebar passes over the front tyre and the frame over the cranks,
    # so the lower part is broken where the upper one crosses it.
    def self.draft_bicycle(w, d)
      cx = w / 2.0
      bar = d - 420
      [pen_round(cx - 20, 0, 40, 700, 20),
       pen_arc(cx, d - 680, 20, 180, 360), pen_line(cx - 20, d - 680, cx - 20, bar - 20),
       pen_line(cx + 20, d - 680, cx + 20, bar - 20),
       pen_line(cx - 20, bar + 20, cx - 20, d - 20), pen_line(cx + 20, bar + 20, cx + 20, d - 20),
       pen_arc(cx, d - 20, 20, 0, 180),
       pen_line(cx, 900, cx, d - 700, "thin"),
       pen_round(cx - 60, 720, 120, 180, 50),
       pen_line(cx - 160, 980, cx - 12, 980, "thin"), pen_line(cx + 12, 980, cx + 160, 980, "thin"),
       pen_round(cx - 190, 960, 30, 40, 8, "thin"), pen_round(cx + 160, 960, 30, 40, 8, "thin"),
       pen_line(w * 0.13, bar, w * 0.87, bar),
       pen_round(w * 0.04, bar - 20, w * 0.09, 40, 12), pen_round(w * 0.87, bar - 20, w * 0.09, 40, 12)]
    end

    def self.draft_plant(w, d, id)
      cx, cy = w / 2.0, d / 2.0
      radius = [w, d].min * 0.47
      case id
      when "plant"
        p = draft_scallops(cx, cy, radius, 9) + [pen_circle(cx, cy, radius * 0.1, "thin")]
        9.times do |i|
          a = 2 * Math::PI * i / 9
          p << pen_line(cx + radius * 0.12 * Math.cos(a), cy + radius * 0.12 * Math.sin(a),
                        cx + radius * 0.72 * Math.cos(a), cy + radius * 0.72 * Math.sin(a), "thin")
        end
        p
      when "tree_radial"
        p = [pen_circle(cx, cy, radius), pen_circle(cx, cy, radius * 0.06)]
        8.times do |i|
          a = (i * 45.0 + 11.0) * Math::PI / 180
          reach = radius * 0.86
          p << pen_line(cx + radius * 0.08 * Math.cos(a), cy + radius * 0.08 * Math.sin(a),
                        cx + reach * Math.cos(a), cy + reach * Math.sin(a), "thin")
          [-0.45, 0.45].each do |spread|
            bx = cx + reach * 0.62 * Math.cos(a); by = cy + reach * 0.62 * Math.sin(a)
            p << pen_line(bx, by, bx + radius * 0.22 * Math.cos(a + spread), by + radius * 0.22 * Math.sin(a + spread), "thin")
          end
        end
        p
      when "tree_segmented"
        p = [pen_circle(cx, cy, radius), pen_circle(cx, cy, radius * 0.06)]
        # Segment lines stop just inside the canopy instead of cutting it.
        8.times do |i|
          a = (i * 45.0 + 22.0) * Math::PI / 180
          mid = a + 0.22
          p << pen_curve(cx + radius * 0.06 * Math.cos(a), cy + radius * 0.06 * Math.sin(a),
                         cx + radius * 0.5 * Math.cos(mid), cy + radius * 0.5 * Math.sin(mid),
                         cx + radius * 0.5 * Math.cos(mid), cy + radius * 0.5 * Math.sin(mid),
                         cx + radius * 0.95 * Math.cos(a), cy + radius * 0.95 * Math.sin(a), "thin")
        end
        p
      when "palm_plan"
        draft_palm(cx, cy, radius, 9)
      else
        p = draft_scallops(cx, cy, radius, 12) + [pen_circle(cx, cy, radius * 0.06)]
        7.times do |i|
          a = 2 * Math::PI * i / 7 + 0.4
          p << pen_line(cx + radius * 0.06 * Math.cos(a), cy + radius * 0.06 * Math.sin(a),
                        cx + radius * 0.55 * Math.cos(a), cy + radius * 0.55 * Math.sin(a), "thin")
        end
        p
      end
    end

    # ------------------------------------------------------------------
    # Linear garden bed: a long planting strip inside an optional kerb or
    # raised wall. Plants are spaced evenly along the bed so every length
    # comes out balanced; `spacing` 0 picks a pitch from the bed depth.
    # ------------------------------------------------------------------

    GARDEN_BED_DEFAULTS = {'planting'=>'mixed','edging'=>'kerb','spacing'=>0.0}.freeze
    GARDEN_BED_EDGING = {'none'=>0.0,'kerb'=>100.0,'raised'=>150.0}.freeze

    def self.draft_garden_bed(w, d, options = GARDEN_BED_DEFAULTS)
      style = options['planting'] || 'mixed'
      edge = GARDEN_BED_EDGING.fetch(options['edging'] || 'kerb', 100.0)
      raise ArgumentError, "A garden bed needs at least 600 mm length and #{(2 * edge + 200).ceil} mm depth." if w < 600 || d < 2 * edge + 200
      p = [edge > 120 ? pen_rect(0, 0, w, d, "thick") : pen_rect(0, 0, w, d)]
      p << pen_rect(edge, edge, w - 2 * edge, d - 2 * edge, edge > 120 ? "normal" : "thin") if edge > 0
      # Plants keep a small margin off the edging so no outline touches it.
      m = edge + [30.0, (d - 2 * edge) * 0.04].min
      x0 = m; len = w - 2 * m; di = d - 2 * m; cy = d / 2.0
      spacing = options['spacing'].to_f
      # Plants per bed, kept within the per-block segment budget; `cost` is
      # the segments one repeat of the planting draws.
      fit = lambda do |hint, cost|
        n = [(len / hint).round, 1].max
        limit = (GARDEN_SEGMENT_BUDGET / cost).floor
        raise ArgumentError, "This bed would hold #{n} plants; increase the plant spacing to fit at most #{limit}." if n > limit
        n
      end
      case style
      when 'hedge'
        lobe = spacing > 0 ? spacing : [[di * 0.35, 120.0].max, 400.0].min
        fit.call(lobe, 13)
        p + draft_hedge_band(x0, m, len, di, lobe)
      when 'grasses'
        n = fit.call(spacing > 0 ? spacing : di * 0.4, 17)
        pitch = len / n
        r = [di * 0.24, pitch * 0.48].min
        n.times do |i|
          y = di >= 3.2 * r ? cy + (i.even? ? -1 : 1) * [di * 0.17, di / 2.0 - r].min : cy
          p += draft_grass_tuft(x0 + pitch * (i + 0.5), y, r)
        end
        p
      when 'shrubs'
        # 42 segments a shrub, as measured from draft_shrub.
        n = fit.call(spacing > 0 ? spacing : di, 42)
        pitch = len / n
        r = [di * 0.42, pitch * 0.45].min
        n.times { |i| p += draft_shrub(x0 + pitch * (i + 0.5), cy, r) }
        p
      else
        # Mixed border: large shrubs with a pair of perennials between each.
        # A repeat is a shrub (42) and two perennials (20 each).
        n = fit.call(spacing > 0 ? spacing : di * 1.35, 82)
        pitch = len / n
        big = [di * 0.42, pitch * 0.45].min; small = [di * 0.2, pitch * 0.45].min; off = di * 0.22
        reach = Math.hypot(pitch / 2.0, off)
        scale = [1.0, 0.95 * reach / (big + small)].min
        big *= scale; small *= scale
        n.times do |i|
          p += draft_shrub(x0 + pitch * (i + 0.5), cy, big)
          next if i.zero?
          [-off, off].each { |dy| p += draft_perennial(x0 + pitch * i, cy + dy, small) }
        end
        p
      end
    end

    # Garden plants are drawn from short straight runs rather than arcs: a
    # long bed holds dozens of them and every arc costs 48 segments.
    GARDEN_SEGMENT_BUDGET = 4400.0

    def self.polyline_prims(points, pen)
      points.each_cons(2).map { |(x1, y1), (x2, y2)| pen_line(x1, y1, x2, y2, pen) }
    end

    def self.draft_shrub(cx, cy, r)
      lobes = 9; steps = 4
      half = Math::PI / lobes; s = Math.sin(half)
      lobe = r * 1.25 * s / (1 + 1.25 * s); ring = r - lobe
      reach = ring * Math.cos(half) + Math.sqrt([lobe * lobe - (ring * s)**2, 0.0].max)
      pts = []
      lobes.times do |i|
        theta = 2 * Math::PI * i / lobes
        lx = cx + ring * Math.cos(theta); ly = cy + ring * Math.sin(theta)
        a1 = Math.atan2(cy + reach * Math.sin(theta - half) - ly, cx + reach * Math.cos(theta - half) - lx)
        a2 = Math.atan2(cy + reach * Math.sin(theta + half) - ly, cx + reach * Math.cos(theta + half) - lx)
        a2 += 2 * Math::PI while a2 <= a1
        (0...steps).each { |k| a = a1 + (a2 - a1) * k / steps.to_f; pts << [lx + lobe * Math.cos(a), ly + lobe * Math.sin(a)] }
      end
      pts << pts.first
      polyline_prims(pts, "normal") + garden_dot(cx, cy, r * 0.08)
    end

    def self.draft_perennial(cx, cy, r)
      ring = lambda { |rad, n| (0..n).map { |i| a = 2 * Math::PI * i / n; [cx + rad * Math.cos(a), cy + rad * Math.sin(a)] } }
      polyline_prims(ring.call(r, 14), "thin") + garden_dot(cx, cy, r * 0.25)
    end

    # A small hexagon standing in for a stem or crown dot.
    def self.garden_dot(cx, cy, r)
      polyline_prims((0..6).map { |i| a = Math::PI * i / 3; [cx + r * Math.cos(a), cy + r * Math.sin(a)] }, "thin")
    end

    # Ornamental grass: blades radiating from a small crown.
    def self.draft_grass_tuft(cx, cy, r)
      p = garden_dot(cx, cy, r * 0.12)
      11.times do |i|
        a = 2 * Math::PI * i / 11 + 0.3
        reach = r * (i.even? ? 1.0 : 0.78)
        p << pen_line(cx + r * 0.12 * Math.cos(a), cy + r * 0.12 * Math.sin(a),
                      cx + reach * Math.cos(a), cy + reach * Math.sin(a), "thin")
      end
      p
    end

    # Clipped hedge: a band whose long sides are scalloped lobes of chord
    # about `lobe`, closed by straight ends, with a thin ridge line.
    def self.draft_hedge_band(x, y, len, depth, lobe)
      n = [(len / lobe).round, 1].max
      c = len.to_f / n; s = [c * 0.22, depth * 0.12].min
      r = (c * c / 4.0 + s * s) / (2.0 * s)
      a = Math.atan2(r - s, c / 2.0) * 180 / Math::PI
      top = y + depth; p = []
      n.times do |i|
        cx = x + c * (i + 0.5)
        up = (0..6).map { |k| t = (a + (180 - 2 * a) * k / 6.0) * Math::PI / 180; [cx + r * Math.cos(t), top - r + r * Math.sin(t)] }
        p += polyline_prims(up, "normal") + polyline_prims(up.map { |px, py| [px, 2 * y + depth - py] }, "normal")
      end
      p << pen_line(x, y + s, x, top - s) << pen_line(x + len, y + s, x + len, top - s)
      p << pen_line(x + c / 2.0, y + depth / 2.0, x + len - c / 2.0, y + depth / 2.0, "thin") if n > 1
      p
    end

    # Palm crown: lens-shaped fronds springing from the trunk, each with a
    # thin midrib. Fronds start on the trunk circle, so no outline crosses it.
    def self.draft_palm(cx, cy, r, fronds)
      trunk = r * 0.07
      p = [pen_circle(cx, cy, trunk)]
      fronds.times do |i|
        ang = 2.0 * Math::PI * i / fronds + 0.17
        ux = Math.cos(ang); uy = Math.sin(ang)
        reach = r * (0.86 + 0.13 * (CANOPY_JITTER[i % CANOPY_JITTER.length] - 0.84))
        bx = cx + trunk * ux; by = cy + trunk * uy
        tx = cx + reach * ux; ty = cy + reach * uy
        mx = cx + (trunk + reach) * 0.5 * ux; my = cy + (trunk + reach) * 0.5 * uy
        off = reach * 0.13
        nx = -uy * off; ny = ux * off
        p << pen_curve(bx, by, mx + nx, my + ny, mx + nx, my + ny, tx, ty)
        p << pen_curve(tx, ty, mx - nx, my - ny, mx - nx, my - ny, bx, by)
        p << pen_line(cx + r * 0.12 * ux, cy + r * 0.12 * uy, cx + reach * 0.8 * ux, cy + reach * 0.8 * uy, "thin")
      end
      p
    end

    # ------------------------------------------------------------------
    # Sets drawn by their own generators. Dining and conference sets and the
    # workstation cluster are the table and desk generators run with each
    # card's defaults, so a card and its Adjust sheet are one drawing, chairs
    # flush with the table as everywhere else.
    # ------------------------------------------------------------------

    CATALOG_TABLES = {
      "dining_2" => [700, 600, 2, "rectangle"], "dining_4" => [1200, 800, 4, "rectangle"],
      "dining_6" => [1800, 900, 6, "rectangle"], "dining_8" => [2400, 1100, 8, "rectangle"],
      "dining_round" => [1200, 1200, 4, "round"], "dining_round_6" => [1400, 1400, 6, "round"],
      "conference_6" => [2400, 1000, 6, "rectangle"],
      "banquet_round_8" => [1525, 1525, 8, "round"], "banquet_round_10" => [1830, 1830, 10, "round"],
      "banquet_rect_6" => [1830, 760, 6, "rectangle"], "banquet_rect_8" => [2440, 760, 8, "rectangle"],
      "outdoor_dining_6" => [1800, 900, 6, "rectangle"], "meeting_round_4" => [1100, 1100, 4, "round"]
    }.freeze

    # ------------------------------------------------------------------
    # Catalog expansion, September 2026: circulation, services, outdoor,
    # office, dining, fitness and annotation symbols.
    # ------------------------------------------------------------------

    # Symbols drawn again at a new size rather than stretched, so repeated
    # parts (fins, lockers, landings, bays, stools) are added or removed.
    REDRAWN_SYMBOLS = %w[lift ramp radiator parking_bay parking_accessible window_bay window_corner
                         opening_cased lockers hedge bar_counter_4 scale_bar shoe_rack console_table
                         desk desk_l reception_desk].freeze

    # Lift shaft: walls with the landing opening at the front, the car with
    # a dashed cross (it is a void through every floor), the counterweight
    # beside it and the two-panel landing doors closed in the opening.
    def self.draft_lift(w, d)
      raise ArgumentError, "A lift shaft needs at least 1300 × 1500 mm." if w < 1300 || d < 1500
      t = 100.0; door = [900.0, w - 2 * t - 300].min
      x0 = (w - door) / 2.0; x1 = x0 + door
      cw = w - 2 * t - 300; cd = d - 2 * t - 250
      cx = (w - cw) / 2.0; cy = t + 150
      p = [pen_line(0, 0, x0, 0, "thick"), pen_line(x1, 0, w, 0, "thick"), pen_line(w, 0, w, d, "thick"),
           pen_line(w, d, 0, d, "thick"), pen_line(0, d, 0, 0, "thick"),
           pen_line(t, t, x0, t), pen_line(x1, t, w - t, t), pen_line(w - t, t, w - t, d - t),
           pen_line(w - t, d - t, t, d - t), pen_line(t, d - t, t, t),
           pen_line(x0, 0, x0, t), pen_line(x1, 0, x1, t),
           pen_rect(x0, t * 0.35, door / 2.0, 30, "thin"), pen_rect(x0 + door / 2.0, t * 0.35, door / 2.0, 30, "thin"),
           pen_rect(cx, cy, cw, cd),
           pen_line(cx, cy, cx + cw, cy + cd, "dashed"), pen_line(cx, cy + cd, cx + cw, cy, "dashed"),
           pen_rect(cx + cw + 30, cy + cd * 0.25, 90, cd * 0.5, "thin")]
      p
    end

    # Ramp at 1:12 with a 1500 mm landing at the top and one after every
    # 9 m of slope; each sloping run carries an arrow pointing up it and
    # edge kerbs along both sides.
    RAMP_LANDING = 1500.0

    def self.draft_ramp(w, d)
      raise ArgumentError, "A ramp needs at least 900 mm width and #{(RAMP_LANDING + 1500).round} mm length." if w < 900 || d < RAMP_LANDING + 1500
      runs = [((d - RAMP_LANDING + RAMP_LANDING) / (9000.0 + RAMP_LANDING)).ceil, 1].max
      run = (d - RAMP_LANDING * runs) / runs
      raise ArgumentError, "This ramp needs #{runs} landings; lengthen it so each slope is at least 1500 mm." if run < 1500
      p = [pen_rect(0, 0, w, d)]
      cx = w / 2.0
      runs.times do |i|
        y0 = i * (run + RAMP_LANDING); y1 = y0 + run
        p << pen_line(0, y1, w, y1)
        p << pen_line(75, y0, 75, y1, "thin") << pen_line(w - 75, y0, w - 75, y1, "thin")
        p << pen_circle(cx, y0 + 150, 30) << pen_line(cx, y0 + 180, cx, y1 - 150, "thin")
        p << pen_line(cx, y1 - 150, cx - 60, y1 - 300, "thin") << pen_line(cx, y1 - 150, cx + 60, y1 - 300, "thin")
        p << pen_line(0, y1 + RAMP_LANDING, w, y1 + RAMP_LANDING) if i < runs - 1
      end
      p
    end

    # Panel radiator along its wall: the casing, the line between its two
    # panels, and a valve at each end.
    def self.draft_radiator(w, d)
      raise ArgumentError, "A radiator needs at least 300 mm length and 50 mm depth." if w < 300 || d < 50
      v = [d * 0.3, 25.0].min
      [pen_round(60, 0, w - 120, d, [d * 0.3, 20.0].min), pen_line(75, d / 2.0, w - 75, d / 2.0, "thin"),
       pen_circle(30, d / 2.0, v, "thin"), pen_circle(w - 30, d / 2.0, v, "thin")]
    end

    def self.draft_towel_radiator(w, d)
      [pen_rect(0, 10, 40, d - 20), pen_rect(w - 40, 10, 40, d - 20),
       pen_line(40, d * 0.35, w - 40, d * 0.35), pen_line(40, d * 0.65, w - 40, d * 0.65)]
    end

    # Wall-hung boiler: casing, controls at the front, the front panel and
    # the flue behind it.
    def self.draft_boiler(w, d)
      [pen_round(0, 0, w, d, 20), pen_round(w * 0.2, 20, w * 0.6, 32, 8, "thin"),
       pen_round(30, 70, w - 60, d - 200, 12, "thin"), pen_circle(w / 2.0, d - 65, 40)]
    end

    def self.draft_furnace(w, d)
      [pen_rect(0, 0, w, d), pen_line(0, 40, w, 40, "thin"), pen_rect(40, d - 120, w - 80, 60, "thin"),
       pen_circle(w / 2.0, d * 0.45, [w, d].min * 0.28, "dashed")]
    end

    # ----- Outdoor -----------------------------------------------------

    def self.draft_garden_bench(w, d)
      arm = 70.0; back = 110.0; seat = d - back - 40
      p = [pen_round(0, 0, arm, d, 15), pen_round(w - arm, 0, arm, d, 15),
           pen_rect(arm, d - back, w - 2 * arm, back), pen_rect(arm, 40, w - 2 * arm, seat)]
      (1..4).each { |i| y = 40 + seat * i / 5.0; p << pen_line(arm, y, w - arm, y, "thin") }
      p
    end

    # Kettle-style barbecue cart: side shelves, the firebox with its grate
    # bars, and three burner knobs along the front.
    def self.draft_bbq(w, d)
      shelf = [w * 0.22, 300.0].min; box = w - 2 * shelf
      p = [pen_rect(0, 60, shelf, d - 120), pen_rect(w - shelf, 60, shelf, d - 120),
           pen_round(shelf, 0, box, d, 40), pen_round(shelf + 40, 90, box - 80, d - 170, 25, "thin")]
      bars = [((box - 120) / 45.0).floor, 1].max
      pitch = (box - 120) / bars.to_f
      bars.times { |i| x = shelf + 60 + pitch * (i + 0.5); p << pen_line(x, 110, x, d - 100, "thin") }
      [0.3, 0.5, 0.7].each { |f| p << pen_circle(shelf + box * f, 45, 18, "thin") }
      p
    end

    def self.draft_fire_pit(w, d)
      cx = w / 2.0; cy = d / 2.0; r = [w, d].min / 2.0 - 5
      p = [pen_circle(cx, cy, r), pen_circle(cx, cy, r * 0.68)]
      12.times do |i|
        a = 2 * Math::PI * i / 12
        p << pen_line(cx + r * 0.68 * Math.cos(a), cy + r * 0.68 * Math.sin(a), cx + r * Math.cos(a), cy + r * Math.sin(a), "thin")
      end
      p << pen_round(cx - r * 0.4, cy - r * 0.2, r * 0.8, r * 0.12, r * 0.05, "thin")
      p << pen_round(cx - r * 0.35, cy + r * 0.06, r * 0.7, r * 0.12, r * 0.05, "thin")
    end

    def self.draft_hedge(w, d)
      raise ArgumentError, "A hedge needs at least 300 mm length and 200 mm depth." if w < 300 || d < 200
      lobe = [[d * 0.35, 120.0].max, 400.0].min
      raise ArgumentError, "A hedge this long needs more than the drawing allows; split it into shorter runs." if w / lobe * 13 > GARDEN_SEGMENT_BUDGET
      draft_hedge_band(0, 0, w, d, lobe)
    end

    # Painted bay: side stripes, a wheel stop, and on an accessible bay a
    # hatched transfer zone beside the car.
    def self.draft_parking_bay(w, d, access = 0.0)
      raise ArgumentError, "A parking bay needs at least #{(2000 + access).round} × 4000 mm." if w < 2000 + access || d < 4000
      line = 100.0; cw = w - access
      p = [pen_rect(0, 0, line, d), pen_rect(cw - line, 0, line, d)]
      p << pen_round(cw / 2.0 - 750, d - 350, 1500, 150, 40, "thin")
      if access > 0
        p << pen_rect(w - line, 0, line, d)
        x0 = cw; x1 = w - line
        c = x0 - d
        while c < x1
          ya = [0.0, x0 - c].max; yb = [d.to_f, x1 - c].min
          p << pen_line(ya + c, ya, yb + c, yb, "thin") if yb - ya > 1
          c += 300.0
        end
      end
      p
    end

    def self.draft_ev_charger(w, d)
      ix = 40.0; iy = 40.0; iw = w - 80; ih = d - 80
      bolt = [[0.6, 0.92], [0.36, 0.48], [0.5, 0.48], [0.4, 0.08], [0.66, 0.54], [0.52, 0.54], [0.64, 0.92], [0.6, 0.92]]
      [pen_round(0, 0, w, d, 30), pen_round(ix, iy, iw, ih, 20, "thin")] +
        polyline_prims(bolt.map { |fx, fy| [ix + fx * iw, iy + fy * ih] }, "normal")
    end

    # Shed: walls with a door in the front, the leaf open inward with its
    # swing, and shelving along the back wall when there is room.
    def self.draft_shed(w, d)
      t = 60.0; door = [800.0, w - 2 * t - 200].min
      x0 = (w - door) / 2.0; x1 = x0 + door
      leaf = door - 20
      p = [pen_line(0, 0, x0, 0), pen_line(x1, 0, w, 0), pen_line(w, 0, w, d), pen_line(w, d, 0, d), pen_line(0, d, 0, 0),
           pen_line(t, t, x0, t), pen_line(x1, t, w - t, t), pen_line(w - t, t, w - t, d - t),
           pen_line(w - t, d - t, t, d - t), pen_line(t, d - t, t, t),
           pen_line(x0, 0, x0, t), pen_line(x1, 0, x1, t),
           pen_rect(x0, t, 40, leaf, "thin")]
      reach = Math.hypot(leaf, 40)
      p << pen_arc(x0, t, reach, 0, Math.atan2(leaf, 40) * 180 / Math::PI, "thin")
      p << pen_rect(t, d - t - 400, w - 2 * t, 400, "thin") if d - 2 * t - 400 > reach + 100
      p
    end

    def self.draft_trampoline(w, d)
      cx = w / 2.0; cy = d / 2.0; r = [w, d].min / 2.0 - 10; mat = r - 250
      p = [pen_circle(cx, cy, r), pen_circle(cx, cy, mat)]
      24.times do |i|
        a = 2 * Math::PI * i / 24
        p << pen_line(cx + mat * Math.cos(a), cy + mat * Math.sin(a), cx + r * Math.cos(a), cy + r * Math.sin(a), "thin")
      end
      p
    end

    # ----- Office --------------------------------------------------------

    def self.draft_lockers(w, d)
      raise ArgumentError, "Lockers need at least 250 mm width and 300 mm depth." if w < 250 || d < 300
      n = [(w / 300.0).round, 1].max; dw = w / n.to_f
      p = [pen_rect(0, 0, w, d), pen_line(0, 30, w, 30, "thin")]
      (1...n).each { |i| p << pen_line(dw * i, 30, dw * i, d) }
      n.times { |i| p << pen_round(dw * i + dw / 2.0 - 40, 8, 80, 14, 5, "thin") }
      p
    end

    def self.draft_phone_booth(w, d)
      t = 60.0
      [pen_rect(0, 0, w, d), pen_rect(t, t, w - 2 * t, d - 2 * t, "thin"),
       pen_line(w * 0.2, t / 2.0, w * 0.8, t / 2.0, "thin"),
       pen_rect(t, d - t - 300, w - 2 * t, 300), pen_circle(w / 2.0, d * 0.42, 170)]
    end

    def self.draft_server_rack(w, d)
      [pen_rect(0, 0, w, d), pen_rect(40, 40, w - 80, d - 80, "thin"),
       pen_line(100, 40, 100, d - 40, "thin"), pen_line(w - 100, 40, w - 100, d - 40, "thin"),
       pen_line(40, 40, w - 40, d - 40, "dashed"), pen_line(40, d - 40, w - 40, 40, "dashed")]
    end

    # ----- Dining --------------------------------------------------------

    # A padded seat with its back band along one long side (at the top when
    # `back_top`).
    def self.draft_booth_bench(x, y, w, d, back_top)
      back = 120.0
      if back_top
        [pen_round(x, y + d - back, w, back, 30), pen_round(x, y, w, d - back, 40)]
      else
        [pen_round(x, y, w, back, 30), pen_round(x, y + back, w, d - back, 40)]
      end
    end

    def self.draft_booth(w, d)
      bench = 550.0; table = d - 2 * bench
      draft_booth_bench(0, 0, w, bench, false) + draft_table(100, bench, w - 200, table, 30) +
        draft_booth_bench(0, d - bench, w, bench, true)
    end

    def self.draft_bench_dining(w, d)
      bench = 400.0
      moved(draft_bench(w, bench), 0, 0) + draft_table(0, bench, w, d - 2 * bench, 40) + moved(draft_bench(w, bench), 0, d - bench)
    end

    def self.draft_bench_chair_dining(w, d)
      bench_depth = 450
      chair_depth = 500
      gap = 75
      bench = draft_turn(draft_booth_bench(0, 0, d, bench_depth, true), d, bench_depth, 1)
      table = draft_table(bench_depth + gap, 0, w - bench_depth - chair_depth - 2 * gap, d, 30)
      chairs = 3.times.flat_map do |i|
        y = (i + 0.5) * d / 3.0 - 225
        draft_chair_sized(w - chair_depth, y, 450, chair_depth, "left")
      end
      bench + table + chairs
    end

    # Bar counter along its wall with stools set out in front, one per
    # 600 mm of counter.
    def self.draft_bar_counter(w, d)
      top = 550.0
      raise ArgumentError, "A bar counter needs at least 600 mm length and #{(top + 460).round} mm depth for its stools." if w < 600 || d < top + 460
      n = [(w / 600.0).floor, 1].max; pitch = w / n.to_f
      sy = d - top - 230
      p = [pen_rect(0, d - top, w, top), pen_line(0, d - top + 250, w, d - top + 250, "dashed")]
      n.times do |i|
        cx = pitch * (i + 0.5)
        p << pen_circle(cx, sy, 190) << pen_circle(cx, sy, 160, "thin") << pen_circle(cx, sy, 225, "dashed")
      end
      p
    end

    # ----- Fitness -------------------------------------------------------

    def self.draft_exercise_bike(w, d)
      cx = w / 2.0
      [pen_round(50, 80, w - 100, 80, 30), pen_round(50, d - 160, w - 100, 80, 30),
       pen_rect(cx - 40, 160, 80, 140), pen_round(cx - 110, 300, 220, 260, 90),
       pen_rect(cx - 40, 560, 80, d - 1120), pen_round(cx - 90, d - 560, 180, 400, 60),
       pen_round(cx - 250, d - 500, 150, 50, 20), pen_round(cx + 100, d - 500, 150, 50, 20)]
    end

    def self.draft_rowing_machine(w, d)
      cx = w / 2.0
      [pen_round(cx - 250, 60, 500, 140, 40), pen_rect(cx - 60, 200, 120, 500),
       pen_round(cx - 150, 700, 300, 280, 60), pen_rect(cx - 60, 980, 120, d - 1380),
       pen_round(cx - 260, d - 700, 180, 280, 30), pen_round(cx + 80, d - 700, 180, 280, 30),
       pen_round(cx - 200, d - 400, 400, 380, 120)]
    end

    def self.draft_weight_bench(w, d)
      cx = w / 2.0; by = d - 160
      [pen_round(cx - 150, 60, 300, d - 320, 60), pen_line(cx - 150, 480, cx + 150, 480, "thin"),
       pen_rect(cx - 400, by - 40, 80, 80), pen_rect(cx + 320, by - 40, 80, 80),
       pen_round(60, by - 140, 40, 280, 10), pen_round(w - 100, by - 140, 40, 280, 10),
       pen_line(100, by, cx - 400, by), pen_line(cx - 320, by, cx + 320, by), pen_line(cx + 400, by, w - 100, by)]
    end

    # ----- Openings ------------------------------------------------------

    # Offsets an open chain of points by `t` to its right-hand side, meeting
    # neighbouring offset segments at mitred corners.
    def self.offset_chain(points, t)
      lines = points.each_cons(2).map do |(x1, y1), (x2, y2)|
        len = Math.hypot(x2 - x1, y2 - y1)
        nx = (y2 - y1) / len; ny = -(x2 - x1) / len
        [[x1 + nx * t, y1 + ny * t], [x2 - x1, y2 - y1]]
      end
      out = [lines.first[0]]
      lines.each_cons(2) do |(p1, d1), (p2, d2)|
        den = d1[0] * d2[1] - d1[1] * d2[0]
        k = ((p2[0] - p1[0]) * d2[1] - (p2[1] - p1[1]) * d2[0]) / den
        out << [p1[0] + d1[0] * k, p1[1] + d1[1] * k]
      end
      last_p, last_d = lines.last
      out << [last_p[0] + last_d[0], last_p[1] + last_d[1]]
      out
    end

    # Bay window projecting from the wall line (y = 0): three glazed sides
    # at 45°, each with its frame and glass line, mullions at the corners.
    def self.draft_window_bay(w, d)
      raise ArgumentError, "A bay window #{d.round} mm deep needs at least #{(2 * d + 300).round} mm width." if w < 2 * d + 300 || d < 200
      t = 100.0
      outer = [[0.0, 0.0], [d, d], [w - d, d], [w.to_f, 0.0]]
      # Walking the chain left to right, its right-hand side is inside.
      inner = offset_chain(outer, t); glass = offset_chain(outer, t / 2.0)
      inner[0] = [t * Math.sqrt(2), 0.0]; inner[-1] = [w - t * Math.sqrt(2), 0.0]
      glass[0] = [t * Math.sqrt(2) / 2.0, 0.0]; glass[-1] = [w - t * Math.sqrt(2) / 2.0, 0.0]
      p = polyline_prims(outer, "normal") + polyline_prims(inner, "normal") + polyline_prims(glass, "thin")
      p << pen_line(0, 0, inner[0][0], 0) << pen_line(inner[-1][0], 0, w, 0)
      [1, 2].each { |i| p << pen_line(outer[i][0], outer[i][1], inner[i][0], inner[i][1]) }
      p
    end

    # Corner window: glazing turning the corner of two walls with no post.
    def self.draft_window_corner(w, d)
      t = OPENING_FRAME_DEPTH
      raise ArgumentError, "A corner window needs at least #{(t + 300).round} mm along each wall." if w < t + 300 || d < t + 300
      polyline_prims([[w, 0.0], [0.0, 0.0], [0.0, d]], "normal") + polyline_prims([[w, t], [t, t], [t, d]], "normal") +
        polyline_prims([[w, t / 2.0], [t / 2.0, t / 2.0], [t / 2.0, d]], "thin") +
        [pen_line(w, 0, w, t), pen_line(0, d, t, d)]
    end

    # An opening with cased jambs and no leaf; the head above it is dashed.
    def self.draft_opening_cased(w, d)
      raise ArgumentError, "An opening needs at least 400 mm width." if w < 400 || d < 50
      [pen_rect(0, 0, 50, d), pen_rect(w - 50, 0, 50, d),
       pen_line(50, 0, w - 50, 0, "dashed"), pen_line(50, d, w - 50, d, "dashed")]
    end

    # ----- Annotation ----------------------------------------------------

    def self.draft_north_arrow(w, d)
      cx = w / 2.0; r = [w / 2.0 - 20, (d - 220) / 2.0].min; cy = 20 + r
      tip = [cx, cy + r]; left = [cx - r * 0.4, cy - r * 0.7]; notch = [cx, cy - r * 0.3]; right = [cx + r * 0.4, cy - r * 0.7]
      ny = cy + r + 50; nh = [150.0, d - ny - 10].min
      [pen_circle(cx, cy, r)] + polyline_prims([tip, left, notch, right, tip], "normal") +
        [pen_line(tip[0], tip[1], notch[0], notch[1], "thin"),
         pen_line(cx - 60, ny, cx - 60, ny + nh), pen_line(cx - 60, ny + nh, cx + 60, ny), pen_line(cx + 60, ny, cx + 60, ny + nh)]
    end

    def self.draft_scale_bar(w, d)
      raise ArgumentError, "A scale bar needs at least 500 mm length." if w < 500 || d < 50
      step = w >= 2000 ? 1000.0 : (w >= 1000 ? 500.0 : 100.0)
      ticks = []
      x = step
      while x < w - 1.0
        ticks << x
        x += step
      end
      edges = [0.0] + ticks + [w.to_f]
      p = [pen_rect(0, 0, w, d)]
      ticks.each { |t| p << pen_line(t, 0, t, d) }
      (edges.length - 1).times { |i| p << pen_line(edges[i], d / 2.0, edges[i + 1], d / 2.0, "thin") if i.odd? }
      p
    end

    def self.draft_section_marker(w, d)
      cx = w / 2.0; r = [w / 2.0 - 50, (d - 100) / 3.4].min; cy = 50 + r
      bx = r * 0.5; by = cy + r * Math.sqrt(3) / 2.0; apex = cy + 2 * r
      [pen_circle(cx, cy, r), pen_line(cx - r, cy, cx + r, cy, "thin"),
       pen_line(cx - bx, by, cx + bx, by), pen_line(cx - bx, by, cx, apex), pen_line(cx + bx, by, cx, apex)]
    end

    # L-shaped stair turning on three winders instead of a landing: the
    # first flight up the left with its cut, the winders radiating from the
    # inner corner and the second flight, all beyond the cut hidden.
    def self.draft_stair_winder(w, d)
      b = [1000.0, [w, d].min * 0.36].min
      land = d - b
      if b < 600 || land < stair_minimum_length(b) - STAIR_GOING + 60 || w - b < 3 * STAIR_GOING
        raise ArgumentError, "A winder stair this size leaves no room for its flights; allow at least #{(stair_minimum_length(1000) + 1000).ceil} mm each way."
      end
      tan30 = Math.tan(Math::PI / 6)
      p = [pen_line(0, 0, b, 0), pen_line(b, 0, b, land), pen_line(b, land, w, land),
           pen_line(w, land, w, d), pen_line(w, d, 0, d), pen_line(0, d, 0, 0),
           pen_line(0, land, b, land, "dashed"), pen_line(b, land, b, d, "dashed"),
           pen_line(b, land, 0, land + b * tan30, "dashed"), pen_line(b, land, b - b * tan30, d, "dashed")]
      p += draft_stair_flight(b, land)
      going = stair_going(w - b)
      (1...((w - b) / going).round).each { |i| x = b + going * i; p << pen_line(x, land, x, d, "dashed") }
      p
    end

    # ----- Pool equipment ------------------------------------------------
    # Seen from above, with the pipe connections along the middle (y = d/2):
    # water enters on the left and leaves on the right of each unit.

    # Pump: strainer pot and lid, pump head, then the motor with its fins.
    def self.draft_pool_pump(x, y, w = 700.0, d = 350.0)
      cy = y + d / 2.0
      r = [d * 0.3, w * 0.15].min
      hx = x + 2 * r + 5; hw = w * 0.16; hh = d * 0.62
      mx = hx + hw; mw = x + w - mx; mh = d * 0.78
      p = [pen_circle(x + r + 5, cy, r), pen_circle(x + r + 5, cy, r * 0.65, "thin"), pen_circle(x + r + 5, cy, r * 0.18, "thin"),
           pen_round(hx, cy - hh / 2.0, hw, hh, [20.0, hw / 3.0].min),
           pen_round(mx, cy - mh / 2.0, mw, mh, [40.0, mh / 3.0].min)]
      4.times do |i|
        fx = mx + mw * (0.4 + 0.14 * i)
        p << pen_line(fx, cy - mh / 2.0 + 14, fx, cy + mh / 2.0 - 14, "thin")
      end
      p
    end

    # Sand filter: the tank, and the multiport valve on top with its handle
    # and the position marks around it.
    def self.draft_sand_filter(cx, cy, r)
      v = r * 0.32
      p = [pen_circle(cx, cy, r), pen_circle(cx, cy, v), pen_circle(cx, cy, r * 0.1, "thin"),
           pen_line(cx + r * 0.1, cy, cx + v, cy, "thin")]
      6.times do |i|
        a = Math::PI / 3 * i + Math::PI / 6
        p << pen_line(cx + v * Math.cos(a), cy + v * Math.sin(a), cx + r * 0.5 * Math.cos(a), cy + r * 0.5 * Math.sin(a), "thin")
      end
      p
    end

    # Cartridge filter: tank, clamp ring, lid and its air-release knob.
    def self.draft_cartridge_filter(cx, cy, r)
      [pen_circle(cx, cy, r), pen_circle(cx, cy, r * 0.85, "thin"), pen_circle(cx, cy, r * 0.55), pen_circle(cx, cy, r * 0.12, "thin")]
    end

    # Heat pump: casing, the fan grille to one side and the coil fins.
    def self.draft_pool_heat_pump(x, y, w = 1000.0, d = 450.0)
      r = [d * 0.4, w * 0.25].min
      cx = x + w * 0.3; cy = y + d / 2.0
      p = [pen_round(x, y, w, d, 30), pen_circle(cx, cy, r), pen_circle(cx, cy, r * 0.7, "thin"), pen_circle(cx, cy, r * 0.2)]
      fx = cx + r + 60
      while fx <= x + w - 60
        p << pen_line(fx, y + 40, fx, y + d - 40, "thin")
        fx += 50.0
      end
      p
    end

    # Gas heater: casing, service panel, controls at the front and the flue.
    def self.draft_pool_gas_heater(x, y, w = 650.0, d = 550.0)
      [pen_rect(x, y, w, d), pen_rect(x + 40, y + 40, w - 80, d - 80, "thin"),
       pen_round(x + w * 0.3, y + 8, w * 0.4, 24, 8, "thin"), pen_circle(x + w / 2.0, y + d * 0.6, [w, d].min * 0.14)]
    end

    # Salt chlorinator cell on the return pipe.
    def self.draft_chlorinator(x, y, w = 300.0, d = 120.0)
      [pen_round(x, y, w, d, d / 2.0), pen_round(x + 30, y + 25, w - 60, d - 50, (d - 50) / 2.0, "thin")]
    end

    POOL_PAD_DEFAULTS = {'pumps'=>1,'filter'=>'sand','heater'=>'heat_pump','chlorinator'=>'salt'}.freeze
    POOL_PAD_MARGIN = 150.0

    # The pad's units in flow order: [kind, width, height].
    def self.pool_pad_units(options)
      pumps = options['pumps'].to_i
      units = [['pumps', 700.0, pumps * 350.0 + (pumps - 1) * 100.0]]
      units << (options['filter'] == 'cartridge' ? ['cartridge', 500.0, 500.0] : ['sand', 600.0, 600.0])
      units << ['heat_pump', 1000.0, 450.0] if options['heater'] == 'heat_pump'
      units << ['gas', 650.0, 550.0] if options['heater'] == 'gas'
      units << ['chlorinator', 300.0, 120.0] if options['chlorinator'] == 'salt'
      units
    end

    # Pool equipment pad: the concrete pad with its pumps, filter, heater
    # and chlorinator spaced evenly in flow order, joined by dashed pipes
    # from the pool suction on the left to the return on the right.
    def self.draft_pool_pad(w, d, options = POOL_PAD_DEFAULTS)
      units = pool_pad_units(options)
      used = units.inject(0.0) { |sum, u| sum + u[1] }
      need_w = used + POOL_PAD_MARGIN * (units.length + 1)
      need_d = units.map { |u| u[2] }.max + 200
      if w < need_w || d < need_d
        raise ArgumentError, "This equipment needs a pad at least #{need_w.ceil} × #{need_d.ceil} mm."
      end
      space = (w - used) / (units.length + 1)
      cy = d / 2.0
      p = [pen_rect(0, 0, w, d)]
      x = space
      prev_right = [[0.0, cy]]
      units.each do |kind, uw, uh|
        ins = []
        case kind
        when 'pumps'
          count = options['pumps'].to_i
          top = cy - uh / 2.0
          count.times do |i|
            py = top + i * 450.0
            p.concat(draft_pool_pump(x, py))
            ins << [x, py + 175.0]
          end
          outs = ins.map { |_, py| [x + uw, py] }
        when 'sand' then p.concat(draft_sand_filter(x + uw / 2.0, cy, uw / 2.0))
        when 'cartridge' then p.concat(draft_cartridge_filter(x + uw / 2.0, cy, uw / 2.0))
        when 'heat_pump' then p.concat(draft_pool_heat_pump(x, cy - uh / 2.0))
        when 'gas' then p.concat(draft_pool_gas_heater(x, cy - uh / 2.0))
        when 'chlorinator' then p.concat(draft_chlorinator(x, cy - uh / 2.0))
        end
        ins = [[x, cy]] if ins.empty?
        outs ||= [[x + uw, cy]]
        # Pipes: each outlet of the previous unit runs to a manifold halfway
        # across the gap, which feeds every inlet of this one.
        mid = x - space / 2.0
        ys = (prev_right.map { |_, py| py } + ins.map { |_, py| py }).uniq
        prev_right.each { |px, py| p << pen_line(px, py, mid, py, "dashed") if mid - px > 0.5 }
        p << pen_line(mid, ys.min, mid, ys.max, "dashed") if ys.max - ys.min > 0.5
        ins.each { |ix, iy| p << pen_line(mid, iy, ix, iy, "dashed") if ix - mid > 0.5 }
        prev_right = outs
        outs = nil
        x += uw + space
      end
      prev_right.each { |px, py| p << pen_line(px, py, w, py, "dashed") }
      p
    end

    def self.draft_expansion_symbol(id, w, d)
      case id
      when "lift" then draft_lift(w, d)
      when "ramp" then draft_ramp(w, d)
      when "radiator" then draft_radiator(w, d)
      when "towel_radiator" then draft_towel_radiator(w, d)
      when "boiler" then draft_boiler(w, d)
      when "furnace" then draft_furnace(w, d)
      when "garden_bench" then draft_garden_bench(w, d)
      when "bbq_grill" then draft_bbq(w, d)
      when "fire_pit" then draft_fire_pit(w, d)
      when "shrub" then draft_shrub(w / 2.0, d / 2.0, [w, d].min * 0.47)
      when "hedge" then draft_hedge(w, d)
      when "parking_bay" then draft_parking_bay(w, d)
      when "parking_accessible" then draft_parking_bay(w, d, 1200.0)
      when "ev_charger" then draft_ev_charger(w, d)
      when "garden_shed" then draft_shed(w, d)
      when "trampoline" then draft_trampoline(w, d)
      when "lockers" then draft_lockers(w, d)
      when "storage_cabinet" then draft_casework(w, d, 2)
      when "phone_booth" then draft_phone_booth(w, d)
      when "server_rack" then draft_server_rack(w, d)
      when "booth_4" then draft_booth(w, d)
      when "dining_bench_6" then draft_bench_dining(w, d)
      when "dining_bench_chairs_6" then draft_bench_chair_dining(w, d)
      when "bar_counter_4" then draft_bar_counter(w, d)
      when "exercise_bike" then draft_exercise_bike(w, d)
      when "rowing_machine" then draft_rowing_machine(w, d)
      when "weight_bench" then draft_weight_bench(w, d)
      when "window_bay" then draft_window_bay(w, d)
      when "window_corner" then draft_window_corner(w, d)
      when "opening_cased" then draft_opening_cased(w, d)
      when "north_arrow" then draft_north_arrow(w, d)
      when "scale_bar" then draft_scale_bar(w, d)
      when "section_marker" then draft_section_marker(w, d)
      when "kitchen_l_3000", "kitchen_u_3000", "kitchen_galley_3000" then kitchen_prims(id, w, d, KITCHEN_DEFAULTS.fetch(id))
      when "wall" then smart_wall(w, d, WALL_DEFAULTS)
      when "pool_equipment_pad" then draft_pool_pad(w, d)
      when "bath_linear_3000", "bath_square_2000" then bath_room_prims(id, w, d, BATH_ROOM_DEFAULTS.fetch(id))
      when "pool_pump" then draft_pool_pump(0.0, 0.0, w, d)
      when "pool_filter_sand" then draft_sand_filter(w / 2.0, d / 2.0, [w, d].min / 2.0 - 5)
      when "pool_filter_cartridge" then draft_cartridge_filter(w / 2.0, d / 2.0, [w, d].min / 2.0 - 5)
      when "pool_heat_pump" then draft_pool_heat_pump(0.0, 0.0, w, d)
      when "pool_heater_gas" then draft_pool_gas_heater(0.0, 0.0, w, d)
      end
    end

    def self.catalog_generated(block)
      id = block["id"]
      if CATALOG_TABLES.key?(id)
        tw, td, seats, shape = CATALOG_TABLES[id]
        smart_table(block, tw, td, "seats" => seats, "spacing" => 0.0, "shape" => shape, "ends" => "off")
      elsif id == "workstation_pair"
        smart_desks(block, 1400, 700, "columns" => 2, "rows" => 2, "spacing" => 0.0)
      end
    end

    def self.draft_catalog_symbol(block)
      id, w, d = block.values_at("id", "w", "d")
      expansion = draft_expansion_symbol(id, w, d)
      return expansion if expansion
      case id
      when "bed_single", "bed_twin_us", "bed_single_eu", "bed_twin_xl" then draft_bed(w, d, 1)
      when "bed_queen", "bed_king", "bed_double", "bed_cal_king" then draft_bed(w, d, 2)
      when "bed_bunk" then draft_bunk(w, d)
      when "bed_toddler"
        draft_bed(w, d, 1) + [pen_line(12, d * 0.45, 12, d - 82, "thin"), pen_line(w - 12, d * 0.45, w - 12, d - 82, "thin")]
      when "bed_loft"
        stairs = [pen_rect(1000, 0, 500, 650)] + [130, 260, 390, 520].map { |y| pen_line(1000, y, 1500, y, "thin") }
        draft_bed(970, d, 1) + draft_table(1000, 700, 500, 1250, 20) + stairs
      when "crib" then draft_crib(w, d, block["interior_w"], block["interior_d"])
      when "daybed" then draft_daybed(w, d)
      when "murphy_bed"
        [pen_rect(0, 1900, w, 300), pen_rect(25, 1925, w - 50, 250, "thin")] + moved(draft_bed(1400, 1900, 2), 100, 0)
      when "trundle_bed" then moved(draft_bed(900, 1900, 1), 0, 100) + moved(draft_bed(700, 1800, 1, false), 900, 0)
      when "closet_walk_in_l" then draft_walk_in_l(w, d)
      when "closet_walk_in_u" then draft_walk_in_u(w, d)
      when "closet_walk_in_parallel" then draft_walk_in_parallel(w, d)
      when "closet_linen"
        # Two bays of shelving behind a pair of doors; each shelf carries two
        # folded stacks set back from the doors, their folds facing out.
        p = [pen_rect(0, 0, w, d), pen_line(0, 25, w, 25, "thin"), pen_line(w / 2.0, 25, w / 2.0, d)]
        bay = w / 2.0
        gap = 35.0
        sw = (bay - 3 * gap) / 2.0
        sd = [330.0, d - 170].min
        sy = d - 50 - sd
        2.times do |b|
          2.times do |i|
            x = b * bay + gap + i * (sw + gap)
            p << pen_round(x, sy, sw, sd, 15) << pen_line(x + 15, sy + 55, x + sw - 15, sy + 55, "thin")
          end
        end
        p
      when "closet_island" then draft_casework_unit("closet_island", w, d)
      when "shoe_rack" then draft_shoe_rack(w, d)
      when "closet_open_deep_500"
        [pen_rect(0, 0, w, d)] + rail_hangers_prims(45, w - 45, d * 0.55, 300, 4)
      when "closet_hinged_deep_1000"
        [pen_rect(0, 500, w, 580), pen_rect(0, 0, 30, 500), pen_rect(w - 30, 0, 30, 500),
         pen_arc(0, 500, 500, -90, 0, "dashed"), pen_arc(w, 500, 500, 180, 270, "dashed")] +
          rail_hangers_prims(45, w - 45, 790, 300, 9)
      when "closet_shallow_750"
        [pen_rect(0, 0, w, d)] + rail_hangers_prims(45, w - 45, d * 0.5, 200, 7)
      when "closet_drawer_module_750", "filing_cabinet" then draft_casework_unit("drawers", w, d)
      when "dresser" then draft_casework_unit("dresser", w, d)
      when "changing_table"
        draft_casework(w, d, 1) + [pen_round(60, 60, w - 120, d - 120, 60),
                                   pen_line(150, 60, 150, d - 60, "thin"), pen_line(w - 150, 60, w - 150, d - 60, "thin")]
      when "table_lamp" then draft_lamp(w, d)
      when "floor_lamp" then draft_floor_lamp(w, d)
      when "nightstand" then draft_nightstand_sized(w, d)

      when "sofa_2", "sofa_3", "sofa_4" then draft_sofa(w, d, id[-1].to_i)
      when "armchair" then draft_sofa(w, d, 1)
      when "sofa_l" then sectional_chaise_left_prims(w, d)
      when "sectional_right" then mirror_prims_x(sectional_chaise_left_prims(w, d), w)
      when "sectional_u" then sectional_u_prims(w, d)
      when "chaise" then draft_chaise(w, d)
      when "sofa_bed" then draft_sofa_bed(w, d)
      when "recliner" then draft_recliner(w, d)
      when "ottoman" then draft_ottoman(w, d)
      when "bench" then draft_bench(w, d)
      when "chair" then draft_chair_sized(0, 0, w, d, "down")
      when "coffee_table" then draft_table(0, 0, w, d)
      when "coffee_table_round" then draft_round_table(w / 2.0, d / 2.0, [w, d].min / 2.0)
      when "side_table" then [pen_round(0, 0, w, d, 30), pen_round(35, 35, w - 70, d - 70, 15, "thin")]
      when "console_table"
        raise ArgumentError, "Allow more than 50 mm for the console's width and depth." if w <= 50 || d <= 50
        [pen_rect(0, 0, w, d), pen_rect(25, 25, w - 50, d - 50, "thin")]
      when "rug_rect"
        # The rug is the object here, so its edge is the outline pen; the
        # woven border is thin detail, not a hidden line.
        p = [pen_rect(60, 0, w - 120, d), pen_rect(160, 100, w - 320, d - 200, "thin")]
        11.times do |i|
          y = 100 + i * (d - 200) / 10.0
          p << pen_line(0, y, 60, y, "thin") << pen_line(w - 60, y, w, y, "thin")
        end
        p
      when "fireplace"
        [pen_line(0, 350, 400, 350), pen_line(1200, 350, w, 350), pen_line(0, 350, 0, d),
         pen_line(0, d, w, d), pen_line(w, d, w, 350),
         pen_line(400, 350, 400, 520), pen_line(400, 520, 1200, 520), pen_line(1200, 520, 1200, 350),
         pen_rect(100, 0, 1400, 350),
         pen_round(520, 400, 560, 40, 20, "thin"), pen_round(560, 455, 480, 35, 17, "thin")]
      when "tv_unit" then draft_tv_unit(w, d)

      when "dining_chair" then draft_chair_sized(25, 25, 450, 500, "down")
      when "dining_table_oval"
        draft_capsule(50, 1750, 450, 400, "normal") + draft_capsule(100, 1700, 450, 350, "thin")
      when "bar_stool" then draft_stool(w, d, false)
      when "counter_stool" then draft_stool(w, d, true)

      when "desk"
        raise ArgumentError, "Allow at least 800 × 450 mm for the desk equipment." if w < 800 || d < 450
        cx = w / 2.0 - 30
        [pen_round(0, 0, w, d, 20), pen_rect(w - 350, 60, 300, d - 120, "dashed")] +
          draft_keyboard(cx - 215, d / 2.0 - 105) + [pen_ellipse(cx + 315, d / 2.0 - 30, 30, 47.5, "thin")] + draft_monitor(cx - 250, d - 110, 500)
      when "task_chair" then draft_task_chair(w, d)
      when "desk_l"
        raise ArgumentError, "The L-shaped desk needs at least 900 × 750 mm." if w < 900 || d < 750
        [pen_line(0, 0, w, 0), pen_line(w, 0, w, 700), pen_line(w, 700, 700, 700),
         pen_line(700, 700, 700, d), pen_line(700, d, 0, d), pen_line(0, d, 0, 0),
         pen_rect(100, d - 650, 480, 480, "dashed"),
         pen_round(w - 800, 80, 560, 40, 10)] + draft_keyboard(w - 770, 470) + [pen_ellipse(w - 270, 545, 30, 47.5, "thin")]
      when "reception_desk"
        raise ArgumentError, "The reception desk needs at least 1000 × 700 mm." if w < 1000 || d < 700
        cx = w / 2.0 + 150
        [pen_line(0, 0, w, 0), pen_line(w, 0, w, 650), pen_line(w, 650, 700, 650),
         pen_line(700, 650, 700, d), pen_line(700, d, 0, d), pen_line(0, d, 0, 0),
         pen_line(150, 150, w - 150, 150, "thin"), pen_line(150, 150, 150, d - 150, "thin"),
         pen_round(cx - 250, 200, 500, 40, 10)] + draft_keyboard(cx - 215, 400) + [pen_ellipse(cx + 300, 475, 30, 47.5, "thin")]
      when "office_printer"
        [pen_round(0, 0, w, d, 20), pen_round(85, 120, w - 170, 420, 15, "thin"),
         pen_round(w - 280, d - 140, 220, 90, 10, "thin"), pen_round(220, 20, w - 440, 80, 10, "thin")]

      when "toilet" then draft_wc(w, d, "close")
      when "toilet_round" then draft_wc(w, d, "round")
      when "toilet_wall" then draft_wc(w, d, "wall")
      when "toilet_squat" then draft_squat_wc(w, d)
      when "bidet"
        [pen_ellipse(200, 330, 175, 300), pen_ellipse(200, 320, 115, 200, "thin"),
         pen_circle(200, 560, 18, "thin"), pen_circle(200, 320, 15, "thin")]
      when "urinal"
        [pen_line(0, d, w, d), pen_line(50, d, 50, 250), pen_arc(225, 250, 175, 180, 360), pen_line(400, 250, 400, d),
         pen_line(95, d - 20, 95, 250, "thin"), pen_arc(225, 250, 130, 180, 360, "thin"),
         pen_line(355, 250, 355, d - 20, "thin"), pen_line(95, d - 20, 355, d - 20, "thin"),
         pen_circle(225, 230, 22, "thin")]
      when "shower", "shower_rect" then draft_shower_tray(w, d)
      when "shower_quadrant"
        # The tray's inner rim closes along both walls, as on the neo-angle.
        edge = Math.sqrt(840.0**2 - 60.0**2)
        rim = Math.asin(60.0 / 840) * 180 / Math::PI
        [pen_line(0, 0, w, 0), pen_line(0, 0, 0, d), pen_arc(0, 0, 900, 0, 90),
         pen_line(60, 60, edge, 60, "thin"), pen_line(60, 60, 60, edge, "thin"),
         pen_arc(0, 0, 840, rim, 90 - rim, "thin"),
         pen_circle(260, 260, 40), pen_circle(110, 110, 20, "thin")]
      when "shower_neo_angle"
        [pen_line(0, 0, 1000, 0), pen_line(1000, 0, 1000, 600), pen_line(1000, 600, 600, 1000),
         pen_line(600, 1000, 0, 1000), pen_line(0, 1000, 0, 0),
         pen_line(60, 60, 940, 60, "thin"), pen_line(940, 60, 940, 575, "thin"), pen_line(940, 575, 575, 940, "thin"),
         pen_line(575, 940, 60, 940, "thin"), pen_line(60, 940, 60, 60, "thin"),
         pen_circle(300, 300, 40), pen_circle(110, 110, 20, "thin")]
      when "shower_walk_in"
        [pen_line(0, 0, 0, d), pen_line(0, d, w, d), pen_line(w, d, w, 0),
         pen_rect(1040, 0, 20, 650), pen_round(150, 760, 700, 50, 10), pen_line(170, 785, 830, 785, "thin"),
         pen_circle(1250, 820, 30, "thin")]
      when "tub_shower_combo"
        draft_tub(w, d) + [pen_rect(w - 650, 0, 650, 20), pen_circle(w - w * 0.026, d / 2.0, 18, "thin")]
      when "bathtub" then draft_tub(w, d)
      when "bathtub_freestanding"
        draft_capsule(25, 1775, 425, 400, "normal") + draft_capsule(110, 1690, 425, 315, "thin") +
          [pen_circle(260, 425, 30, "thin")]
      when "bathtub_clawfoot"
        p = draft_capsule(100, 1700, 450, 350, "normal") + draft_capsule(180, 1620, 450, 270, "thin") +
            [pen_circle(350, 450, 30, "thin")]
        [230, 1570].each { |x| [105, 795].each { |y| p << pen_ellipse(x, y, 50, 30) } }
        p
      when "bathtub_soaking"
        [pen_circle(650, 650, 620), pen_circle(650, 650, 520, "thin"),
         pen_arc(650, 650, 420, 205, 335, "thin"), pen_circle(650, 350, 25, "thin")]
      when "bathtub_corner"
        [pen_line(0, 0, 1400, 0), pen_line(0, 0, 0, 1400), pen_arc(0, 0, 1400, 0, 90),
         pen_line(100, 100, 1200, 100, "thin"), pen_line(100, 100, 100, 1200, "thin"),
         pen_arc(100, 100, 1100, 0, 90, "thin"), pen_circle(270, 270, 30, "thin")]
      when "bathtub_drop_in"
        [pen_rect(0, 0, w, d)] + draft_capsule(250, 1550, 500, 320, "normal") +
          draft_capsule(320, 1480, 500, 250, "thin") +
          [pen_circle(420, 500, 30, "thin"), pen_circle(1500, 880, 20, "thin"), pen_circle(1570, 880, 20, "thin")]
      when "bathtub_spa"
        p = [pen_rect(0, 0, w, d)] + draft_capsule(180, 1820, 600, 450, "normal") +
            draft_capsule(260, 1740, 600, 370, "thin") + [pen_circle(350, 600, 30, "thin")]
        [600, 1000, 1400].each { |x| [330, 870].each { |y| p << pen_circle(x, y, 25, "thin") } }
        p
      when "vanity"
        [pen_rect(0, 0, w, d), pen_line(0, d - 20, w, d - 20, "thin")] + draft_basin(220, 70, 460, 400)
      when "vanity_double"
        [pen_rect(0, 0, w, d), pen_line(0, d - 20, w, d - 20, "thin")] +
          draft_basin(220, 70, 460, 400) + draft_basin(1120, 70, 460, 400)
      when "basin_pedestal" then draft_basin(30, 30, 540, 520)
      when "basin_wall" then [pen_line(0, d, w, d)] + draft_basin(50, 40, 500, 440)
      when "basin_double" then [pen_line(0, d, w, d)] + draft_basin(80, 50, 560, 500) + draft_basin(760, 50, 560, 500)

      when "sink_double" then draft_sink(w, d, 2)
      when "sink_single", "cabinet_sink_base_600" then draft_sink(w, d, 1)
      when "sink_utility" then draft_sink(w, d, 1, 2)
      when "cooktop" then draft_cooktop(w, d)
      when "range_oven" then draft_range(w, d)
      when "fridge", "fridge_side_by_side", "washer", "dryer", "washer_dryer_stack", "washer_top_load",
           "freezer", "microwave", "dishwasher", "dishwasher_compact_457", "beverage_cooler_600"
        draft_appliance(w, d, id)
      when "ironing_board"
        styled(vertical_capsule(225, 50, 1550, 200), "normal") +
          [pen_round(140, 1180, 170, 240, 60, "thin"),
           pen_line(80, 400, 370, 1100, "dashed"), pen_line(370, 400, 80, 1100, "dashed")]
      when "cabinet_wall_600"
        # Entirely above the cut plane, so the conventional cross is hidden too.
        [pen_rect(0, 0, w, d, "dashed"), pen_line(0, 0, w, d, "dashed"), pen_line(w, 0, 0, d, "dashed")]
      when "cabinet_drawer_base_600" then draft_counter(w, d)
      when "cabinet_tall_appliance_600", "wall_oven" then draft_tall_unit(w, d)
      when "kitchen_peninsula"
        [pen_rect(0, 0, w, d), pen_line(0, 25, w, 25, "thin"), pen_line(0, 250, w, 250, "dashed"),
         pen_line(600, 250, 600, d, "dashed"), pen_line(1200, 250, 1200, d, "dashed"), pen_line(1800, 250, 1800, d, "dashed")]
      when "kitchen_island" then draft_island(w, d)
      when "range_hood"
        [pen_rect(0, 0, w, d, "dashed"), pen_rect(300, 200, 300, 300, "dashed"),
         pen_circle(150, 150, 30, "dashed"), pen_circle(w - 150, 150, 30, "dashed")]
      when "cabinet_corner"
        [pen_line(0, 0, 1000, 0), pen_line(1000, 0, 1000, 600), pen_line(1000, 600, 600, 600),
         pen_line(600, 600, 600, 1000), pen_line(600, 1000, 0, 1000), pen_line(0, 1000, 0, 0),
         pen_line(1000, 575, 625, 575, "thin"), pen_line(625, 575, 625, 1000, "thin"),
         pen_circle(300, 300, 250, "dashed")]

      when "window_fixed" then draft_window(w, d, 1)
      when "window_double_hung"
        [pen_rect(0, 0, w, d), pen_line(40, 0, 40, d, "thin"), pen_line(w - 40, 0, w - 40, d, "thin"),
         pen_rect(40, 50, w - 80, 40, "thin"), pen_rect(40, 110, w - 80, 40, "thin"),
         pen_line(40, 70, w - 40, 70), pen_line(40, 130, w - 40, 130)]
      when "window_awning"
        f = OPENING_FRAME; fd = OPENING_FRAME_DEPTH
        draft_window(w, fd) + [pen_rect(f, fd, w - 2 * f, 400, "dashed"), pen_rect(f, fd + 320, w - 2 * f, 40)]
      when "window_casement"
        # Two sashes hinged on the frames, meeting at the centre mullion.
        f = OPENING_FRAME; fd = OPENING_FRAME_DEPTH
        leaf = (w - 2 * f) / 2.0; c = Math.cos(Math::PI / 4) * leaf; s = Math.sin(Math::PI / 4) * leaf
        [pen_rect(0, 0, w, fd), pen_line(f, 0, f, fd, "thin"), pen_line(w - f, 0, w - f, fd, "thin"),
         pen_line(w / 2.0, 0, w / 2.0, fd),
          pen_line(f, fd, f + c, fd + s), pen_arc(f, fd, leaf, 0, 45, "dashed"),
          pen_line(w - f, fd, w - f - c, fd + s), pen_arc(w - f, fd, leaf, 135, 180, "dashed")]
      when "window_slider" then draft_sliding(w, d)
      when "door_pivot"
        # Pivot a quarter of the clear width in from the frame, on the frame
        # centreline: the open leaf passes through it, three quarters
        # swinging one way and a quarter counter-swinging the other.
        f = OPENING_FRAME; fd = OPENING_FRAME_DEPTH
        clear = w - 2 * f
        px = f + clear / 4.0; py = clear / 4.0
        [pen_rect(px - 20, 0, 40, clear),
         pen_rect(0, py - fd / 2.0, f, fd), pen_rect(w - f, py - fd / 2.0, f, fd),
         pen_line(f, py, px - 20, py, "thin"), pen_line(px + 20, py, w - f, py, "thin"),
         pen_arc(px, py, clear / 4.0, 180, 270, "dashed"), pen_arc(px, py, clear * 0.75, 0, 90, "dashed"),
         pen_circle(px, py, 14)]
      when "door_french_glazed"
        # Glazed leaves are 50 mm thick, with the glass line down each one
        # and no lock-edge handle for it to cross.
        f = OPENING_FRAME; fd = OPENING_FRAME_DEPTH
        leaf = (w - 2 * f) / 2.0
        draft_hinged_door(w, 2, f, fd, 50, false) +
          [pen_line(f + 25, fd + 60, f + 25, fd + leaf - 60, "thin"),
           pen_line(w - f - 25, fd + 60, w - f - 25, fd + leaf - 60, "thin")]
      when "door_bifold"
        # Four leaves fold in pairs between the frames. Leaves meet the hinge
        # knuckles at their rims rather than crossing them.
        f = OPENING_FRAME; fd = OPENING_FRAME_DEPTH
        q = (w - 2 * f) / 4.0
        k = 18.0 / Math.hypot(q, 300)
        [pen_rect(0, 0, f, fd), pen_rect(w - f, 0, f, fd), pen_line(f, fd, w - f, fd, "dashed"),
         pen_line(f, 0, f + q - q * k, 300 - 300 * k), pen_line(f + q + q * k, 300 - 300 * k, w / 2.0, 0),
         pen_line(w / 2.0, 0, w - f - q - q * k, 300 - 300 * k), pen_line(w - f - q + q * k, 300 - 300 * k, w - f, 0),
         pen_circle(f + q, 300, 18, "thin"), pen_circle(w - f - q, 300, 18, "thin")]
      when "door_barn"
        # The leaf slides along the wall beside the opening it covers.
        f = OPENING_FRAME; fd = OPENING_FRAME_DEPTH
        [pen_rect(0, 30, 1200, 110), pen_round(1080, 60, 60, 50, 12, "thin"),
         pen_line(0, 190, w, 190, "dashed"), pen_circle(200, 170, 20, "thin"), pen_circle(1000, 170, 20, "thin"),
         pen_rect(1200, 0, f, fd), pen_rect(w - f, 0, f, fd),
         pen_line(1200 + f, fd / 2.0, w - f, fd / 2.0, "thin")] + draft_arrow(1800, 150, 300)

      when "car", "car_compact", "car_suv", "car_pickup", "car_panel_van", "car_sports" then draft_car(w, d, id)
      when "scooter", "motorcycle_standard", "motorcycle_touring", "motorcycle_sport" then draft_two_wheeler(w, d, id)
      when "bicycle" then draft_bicycle(w, d)
      when "plant", "tree_lobed", "tree_radial", "tree_segmented", "palm_plan" then draft_plant(w, d, id)
      when "dressing_table"
        [pen_rect(0, d - 450, w, 450), pen_rect(25, d - 425, w - 50, 400, "thin"),
         pen_round(w / 2.0 - 350, d - 60, 700, 30, 10, "thin"),
         pen_circle(w / 2.0, 235, 190), pen_circle(w / 2.0, 235, 160, "thin")]
      when "sideboard" then draft_casework_unit("dresser", w, d)
      when "rug_round"
        r = [w, d].min / 2.0
        [pen_circle(w / 2.0, d / 2.0, r), pen_circle(w / 2.0, d / 2.0, r - 100, "thin")]
      when "piano_upright" then draft_piano_upright(w, d)
      when "piano_grand" then draft_piano_grand(w, d)
      when "water_heater" then draft_water_heater(w, d)
      when "stair_straight", "stair_l", "stair_u", "stair_winder", "stair_spiral" then draft_stair(id, w, d)
      when "garage_door_2400", "garage_door_4800" then draft_garage_door(w, d)
      when "ac_condenser" then draft_ac_condenser(w, d)
      when "ac_wall_split" then draft_ac_wall(w, d)
      when "ac_cassette_4way", "ac_cassette_4way_mini" then draft_ac_cassette4(w, d)
      when "ac_cassette_1way" then draft_ac_cassette1(w, d)
      when "hot_tub" then draft_hot_tub(w, d)
      when "patio_umbrella" then draft_patio_umbrella(w, d)
      when "wheelie_bin" then draft_wheelie_bin(w, d)
      when "pool_table" then draft_pool_table(w, d)
      when "sun_lounger" then draft_sun_lounger(w, d)
      when "pool_rect" then draft_pool("rect", w, d)
      when "kitchen_linear_2400", "kitchen_linear_3000", "kitchen_linear_4200"
        smart_kitchen_linear(w, d, KITCHEN_DEFAULTS.fetch(id))
      when "pool_lap" then draft_pool("lap", w, d)
      when "pool_plunge" then draft_pool("plunge", w, d)
      when "pool_kidney" then draft_pool_kidney(w, d)
      when "garden_bed_linear" then draft_garden_bed(w, d)
      when "cocktail_table"
        # A standing table: the top, its edge, and the pedestal base hidden
        # beneath it.
        r = [w, d].min / 2.0
        [pen_circle(w / 2.0, d / 2.0, r), pen_circle(w / 2.0, d / 2.0, r - 35, "thin"),
         pen_circle(w / 2.0, d / 2.0, r * 0.62, "dashed"), pen_circle(w / 2.0, d / 2.0, r * 0.1)]
      when "sun_lounger_pair" then draft_sun_lounger_pair(w, d)
      when "table_tennis" then draft_table_tennis(w, d)
      when "treadmill" then draft_treadmill(w, d)
      else
        custom_symbol(block)
      end
    end

    # Width-generated families redraw from their generator width.
    def self.custom_symbol(block)
      id, w, d = block.values_at("id", "w", "d")
      case id
      when /\A(?:custom_)?door_double(?:_|\z)/ then draft_double_door(w, block["frame"], block["frame_depth"])
      when /\A(?:custom_)?door(?:_|\z)/ then draft_door(w, block["frame"], block["frame_depth"])
      when /\A(?:custom_)?window(?:_|\z)/ then draft_window(w, d, 2, block["frame"])
      when /\A(?:custom_)?sliding_door(?:_|\z)/ then draft_sliding(w, d, 2, block["frame"])
      when /\A(?:custom_)?pocket_door(?:_|\z)/ then draft_pocket(block["clear_w"], d, block["frame"])
      when /\A(?:custom_)?wardrobe(?:_|\z)/ then draft_wardrobe(w, d)
      when /\A(?:custom_)?closet_run(?:_|\z)/ then draft_closet_run(w, d)
      when /\A(?:custom_)?bookcase(?:_|\z)/ then draft_bookcase(w, d)
      when /\A(?:custom_)?base_cabinet(?:_|\z)/ then draft_base_run(w, d)
      when /\A(?:custom_)?pantry(?:_|\z)/ then draft_pantry(w, d)
      end
    end

    def self.draft_symbol(block)
      return block if block["design_edition"] == SYMBOL_DESIGN_EDITION
      id = block["id"]
      prims = if CLEARANCE_SYMBOLS.include?(id)
                block["prims"].map { |q| q.dup }
              elsif defined?(LAYOUT_PLANS) && LAYOUT_PLANS.key?(id)
                smart_layout(id, block["w"], block["d"], 0)[0]
              elsif (generated = catalog_generated(block))
                block = block.merge(generated.select { |k, _| %w[w d layout_width layout_depth component_dimensions].include?(k) })
                generated["prims"]
              else
                draft_catalog_symbol(block)
              end
      raise ArgumentError, "no drawing for built-in block #{id}" unless prims && !prims.empty?
      block.merge("prims" => prims, "design_edition" => SYMBOL_DESIGN_EDITION,
                  "design_family" => block["cat"])
    end

    # Explicit pen hierarchy is shared by dialog/ghost expansion. Every
    # redrawn primitive carries its pen; the fallback keeps clearance
    # templates reading as dashed planning aids.
    def self.draft_linework(block)
      p = block["prims"]
      areas = p.map { |q| %w[r rr].include?(q[0]) ? q[3] * q[4] : 0 }
      largest = areas.max || 0
      id = block["id"]
      result = p.each_with_index.map do |q, i|
        next q if q[-1].is_a?(String)
        style = "normal"
        if CLEARANCE_SYMBOLS.include?(id) && i == 0
          style = "dashed"
        elsif q[0] == "a" && block["cat"] == "openings"
          style = "dashed"
        elsif %w[r rr].include?(q[0]) && areas[i] >= largest * 0.9
          style = "thick"
        elsif q[0] == "l" || (q[0] == "c" && q[3] < 70)
          style = "thin"
          if q[0] == "l" && ((q[1] == q[3] && [0, block["w"]].include?(q[1])) ||
              (q[2] == q[4] && [0, block["d"]].include?(q[2])))
            style = "normal"
          end
        end
        q + [style]
      end
      block.merge("prims" => result.uniq)
    end
  end
end
