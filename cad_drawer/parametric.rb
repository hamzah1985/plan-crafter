# Original parametric plans; dimensions are millimetres. Ruby 2.2 compatible.
module Demchenko
  module CadDrawer
    LAYOUT_PLANS = {
  "living_set_sofa_loveseat" => {
    "w" => 3000, "d" => 4250,
    "parts" => [
      { "kind" => "lounge_sofa", "args" => [0, 950, 900, 2450, 3, true] },
      { "kind" => "lounge_sofa", "args" => [1150, 3350, 1850, 900, 2] },
      { "kind" => "lamp_table", "args" => [250, 250, 550, 550] },
      { "kind" => "lamp_table", "args" => [250, 3550, 550, 550] },
      { "kind" => "coffee_table", "args" => [1480, 1550, 1150, 1150] },
      { "kind" => "tub_chair", "args" => [1060, 0, 850, 850] },
      { "kind" => "chair", "args" => [2020, 0, 850, 850] }
    ]
  },
  "living_set_compact_loveseat" => {
    "w" => 2600,
    "d" => 3000,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          350,
          650,
          1900,
          1300
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          550,
          2100,
          1500,
          800,
          2
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          750,
          1100,
          1100,
          550
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          300,
          2450,
          200
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          2300,
          2450,
          200
        ]
      }
    ]
  },
  "living_set_family" => {
    "w" => 4400,
    "d" => 3600,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          700,
          650,
          3000,
          2000
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          1000,
          2650,
          2400,
          850,
          3
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          150,
          700
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          3450,
          700
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1550,
          1350,
          1300,
          650
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          650,
          3000,
          200
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          3750,
          3000,
          200
        ]
      }
    ]
  },
  "living_set_two_sofas" => {
    "w" => 4000,
    "d" => 4000,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          700,
          950,
          2600,
          2100
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          800,
          3050,
          2400,
          850,
          3
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          800,
          100,
          2400,
          850,
          3,
          false
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1250,
          1650,
          1500,
          700
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          450,
          2000,
          200
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          3550,
          2000,
          200
        ]
      }
    ]
  },
  "living_set_sectional" => {
    "w" => 4200,
    "d" => 3600,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          900,
          300,
          2800,
          1850
        ]
      },
      {
        "kind" => "sectional",
        "args" => [
          250,
          1550,
          3000,
          1850
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1500,
          1150,
          1400,
          700
        ]
      },
      {
        "kind" => "ottoman",
        "args" => [
          3320,
          2900,
          650,
          500
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          800,
          250,
          200
        ]
      }
    ]
  },
  "living_set_tv_lounge" => {
    "w" => 4200,
    "d" => 3700,
    "parts" => [
      {
        "kind" => "tv",
        "args" => [
          1000,
          100,
          2200,
          220
        ]
      },
      {
        "kind" => "rug",
        "args" => [
          700,
          700,
          2800,
          2100
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          900,
          2750,
          2400,
          850,
          3
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          100,
          1300
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          3300,
          1300
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1450,
          1450,
          1300,
          650
        ]
      }
    ]
  },
  "living_set_fireplace" => {
    "w" => 4400,
    "d" => 4400,
    "parts" => [
      {
        "kind" => "fireplace",
        "args" => [
          1300,
          4100,
          1800,
          300
        ]
      },
      {
        "kind" => "rug",
        "args" => [
          700,
          600,
          3000,
          2500
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          1000,
          2700,
          2400,
          850,
          3
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          150,
          750
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          3450,
          750
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1550,
          1450,
          1300,
          650
        ]
      }
    ]
  },
  "living_set_formal" => {
    "w" => 4800,
    "d" => 4400,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          700,
          700,
          3400,
          3000
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          1200,
          3450,
          2400,
          850,
          3
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          1200,
          150,
          2400,
          850,
          3,
          false
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          100,
          1800
        ]
      },
      {
        "kind" => "chair",
        "args" => [
          3900,
          1800
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1650,
          1850,
          1500,
          700
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          800,
          800,
          180
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          4000,
          800,
          180
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          800,
          3600,
          180
        ]
      },
      {
        "kind" => "side_table",
        "args" => [
          4000,
          3600,
          180
        ]
      }
    ]
  },
  "living_set_u_shaped" => {
    "w" => 5400,
    "d" => 4600,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          1000,
          700,
          3400,
          3000
        ]
      },
      {
        "kind" => "sofa",
        "args" => [
          1500,
          3650,
          2400,
          850,
          3
        ]
      },
      {
        "kind" => "sofa_vertical",
        "args" => [
          300,
          1100,
          850,
          2500,
          3,
          false
        ]
      },
      {
        "kind" => "sofa_vertical",
        "args" => [
          4250,
          1100,
          850,
          2500,
          3
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1950,
          1850,
          1500,
          800
        ]
      },
      {
        "kind" => "ottoman",
        "args" => [
          1500,
          500,
          700,
          500
        ]
      },
      {
        "kind" => "ottoman",
        "args" => [
          3200,
          500,
          700,
          500
        ]
      }
    ]
  },
  "living_set_corner_280" => {
    "w" => 2800,
    "d" => 2800,
    "parts" => [
      {
        "kind" => "rug",
        "args" => [
          750,
          150,
          1900,
          1550
        ]
      },
      {
        "kind" => "corner_sofa",
        "args" => [
          0,
          0,
          2800,
          2800
        ]
      },
      {
        "kind" => "coffee_table",
        "args" => [
          1250,
          650,
          1200,
          600
        ]
      }
    ]
  }
}.freeze

    def self.wall_piece_block(source, piece, len, t, options)
      prims, quad = wall_piece_prims(len, t, piece['side'], piece['m0'], piece['m1'], options['construction'], options['ends'])
      xs = quad.map { |q| q[0] }; ys = quad.map { |q| q[1] }
      ox = xs.min; oy = ys.min
      block = source.merge(
        'name' => "#{piece['label']} #{t.round}",
        'w' => [xs.max - ox, 1.0].max, 'd' => [ys.max - oy, 1.0].max,
        'prims' => prims.map { |q| translate_primitive(q, -ox, -oy) },
        'insert' => [-ox, -oy], 'configuration' => options,
        'wall_piece' => piece.merge('length' => len)
      )
      block.delete('detail_primitives')
      [block, [ox, oy]]
    end

    def self.wall_piece_prims(len, t, side, m0, m1, construction, ends)
      b0 = [m0 * t, side * t]; b1 = [len + m1 * t, side * t]
      if b1[0] - b0[0] < 1.0
        raise ArgumentError, 'This wall is too short for its thickness at its corners; lengthen it or make it thinner.'
      end
      quad = [[0.0, 0.0], [len, 0.0], b1, b0]
      prims = [pen_line(0, 0, len, 0), pen_line(b0[0], b0[1], b1[0], b1[1])]
      reach = WALL_FILL_REACH * t
      wall_fill(-reach, len + reach, 0.0, t, construction).each do |q|
        style = q[-1]
        lines = if q[0] == 'r'
                  x, y, w, h = q[1, 4]
                  [[x, y, x + w, y], [x + w, y, x + w, y + h], [x + w, y + h, x, y + h], [x, y + h, x, y]]
                else
                  [q[1, 4]]
                end
        lines.each do |x1, y1, x2, y2|
          cut = clip_to_convex([x1, side * y1], [x2, side * y2], quad)
          prims << pen_line(cut[0][0], cut[0][1], cut[1][0], cut[1][1], style) if cut
        end
      end
      prims << pen_line(0, 0, b0[0], b0[1]) if %w[both right].include?(ends)
      prims << pen_line(len, 0, b1[0], b1[1]) if %w[both left].include?(ends)
      raise ArgumentError, 'This wall is too long to draw in one block; split it into shorter runs.' if prims.length > WALL_SEGMENT_BUDGET
      [prims, quad]
    end

    WALL_FILL_REACH = 4.0
    WALL_MAX_TURN = 150.0

    def self.wall_run_outline(pts, t, side, closed)
      raise ArgumentError, 'A wall needs 50–1000 mm thickness.' if t < 50 || t > 1000
      n = pts.length
      raise ArgumentError, 'Click at least two points.' if n < 2 || (closed && n < 3)
      count = closed ? n : n - 1
      dirs = (0...count).map do |i|
        a = pts[i]; b = pts[(i + 1) % n]
        len = Math.hypot(b[0] - a[0], b[1] - a[1])
        raise ArgumentError, 'Two corners are in the same place; remove one.' if len < 1.0
        [(b[0] - a[0]) / len, (b[1] - a[1]) / len, len]
      end
      limit = Math.cos(WALL_MAX_TURN * Math::PI / 180.0)
      (closed ? (0...count) : (1...count)).each do |j|
        u1 = dirs[(j - 1) % count]; u2 = dirs[j]
        if u1[0] * u2[0] + u1[1] * u2[1] < limit
          raise ArgumentError, "A corner this sharp cannot be mitred; turn less than #{WALL_MAX_TURN.round}° or start a new wall."
        end
      end
      outer = offset_polyline(pts, side * t, closed)
      count.times do |i|
        u = dirs[i]; a0 = pts[i]
        b0 = outer[i]; b1 = outer[(i + 1) % n]
        along0 = (b0[0] - a0[0]) * u[0] + (b0[1] - a0[1]) * u[1]
        along1 = (b1[0] - a0[0]) * u[0] + (b1[1] - a0[1]) * u[1]
        if along1 - along0 < 1.0
          raise ArgumentError, 'A side is too short for this wall thickness at its corners; lengthen it or make the wall thinner.'
        end
      end
      outer
    end

    def self.smart_family(block)
      return nil if block['source'] && block['source'] != 'built_in'
      id = block['id'].to_s
      return 'table' if id =~ /\A(?:dining_(?:[2468]|round(?:_6)?)|conference_6|banquet_(?:round_(?:8|10)|rect_[68])|outdoor_dining_6|meeting_round_4)\z/
      return 'desks' if id == 'workstation_pair'
      return 'layout' if LAYOUT_PLANS.key?(id)
      return 'tv_unit' if id == 'tv_unit'
      return 'nightstand' if id == 'nightstand'
      return 'sectional' if %w[sofa_l sectional_right sectional_u].include?(id)
      return 'sofa' if id =~ /\Asofa_[234]\z/ || id == 'armchair'
      return 'casework' if id =~ /\A(?:custom_)?(?:wardrobe|closet_run|bookcase|pantry|base_cabinet)(?:_|\z)/ ||
        %w[dresser filing_cabinet closet_island closet_drawer_module_750 sideboard].include?(id)
      return 'stair' if %w[stair_straight stair_l stair_u stair_winder stair_spiral].include?(id)
      return 'pool' if %w[pool_rect pool_lap pool_plunge].include?(id)
      return 'garden' if id == 'garden_bed_linear'
      return 'wall' if WALL_IDS.include?(id)
      return 'pool_pad' if id == 'pool_equipment_pad'
      return 'bath_room' if BATH_ROOM_DEFAULTS.key?(id)
      return 'redrawn' if REDRAWN_SYMBOLS.include?(id)
      return 'sliding' if id == 'window_slider' || id =~ /\A(?:custom_)?sliding_door(?:_|\z)/
      return 'kitchen' if KITCHEN_DEFAULTS.key?(id)
      return 'bed' if id =~ /\Abed_(?:single|twin|queen|king|double|cal_king)/
      nil
    end

    # Width-generated openings whose frame width is an option. Sliding
    # openings are also the 'sliding' family; the others keep their
    # width-only size panel.
    def self.opening_kind(block)
      return nil if block['source'] && block['source'] != 'built_in'
      case block['id'].to_s
      when /\A(?:custom_)?door_double(?:_[\d_]+)?\z/ then 'door_double'
      when /\A(?:custom_)?door(?:_[\d_]+)?\z/ then 'door'
      when /\A(?:custom_)?window(?:_[\d_]+)?\z/ then 'window'
      when /\A(?:custom_)?pocket_door(?:_[\d_]+)?\z/ then 'pocket_door'
      when 'window_slider', /\A(?:custom_)?sliding_door(?:_[\d_]+)?\z/ then 'sliding'
      end
    end

    def self.hinged_opening?(kind)
      kind == 'door' || kind == 'door_double'
    end

    # The frame depth an opening was drawn with. Openings other than hinged
    # doors are exactly their frame depth deep.
    def self.opening_depth_of(block, kind)
      opening_frame_depth(block['frame_depth'] || (hinged_opening?(kind) ? nil : block['d']))
    end

    # Regenerates a width-generated opening at a new width, depth or frame.
    # The depth dimension and the frame-depth option describe the same frame:
    # a changed option wins, otherwise a changed depth sets the frame depth
    # (for a hinged door, what is left after the swing). The resolved value
    # is written back to the options so the sheet shows what was drawn.
    def self.regenerate_opening(block, kind, w, d, options)
      frame = opening_frame(options['frame'])
      base = opening_depth_of(block, kind)
      leaves = kind == 'door_double' ? 2 : 1
      depth = if (options['frame_depth'].to_f - base).abs > 1.0e-6
                options['frame_depth'].to_f
              elsif (d - block['d'].to_f).abs > 1.0e-6
                hinged_opening?(kind) ? d - (w - 2 * frame) / leaves.to_f : d
              else
                base
              end
      low, high = OPENING_FRAME_DEPTH_RANGE
      if depth < low - 1.0e-6 || depth > high + 1.0e-6
        if hinged_opening?(kind)
          raise ArgumentError, "Depth must be #{(d - depth + low).ceil}–#{(d - depth + high).floor} mm: the swing plus a #{low.round}–#{high.round} mm frame."
        end
        raise ArgumentError, "Frame depth must be #{low.round}–#{high.round} mm."
      end
      options['frame'] = frame
      options['frame_depth'] = depth
      generated = case kind
                  when 'door' then door_block(w, frame, depth)
                  when 'door_double' then double_door_block(w, frame, depth)
                  when 'window' then window_block(w, frame, depth)
                  when 'sliding'
                    { 'prims' => draft_sliding(w, depth, options['panels'].to_i, frame),
                      'w' => w, 'd' => depth, 'frame' => frame, 'frame_depth' => depth }
                  when 'pocket_door'
                    # A typed width is the overall width; otherwise the clear
                    # opening is kept and a new frame widens the assembly.
                    clear = if (w - block['w'].to_f).abs > 1.0e-6
                              (w - 2 * frame) / 2.0
                            else
                              block['clear_w'] || (block['w'] - 2 * opening_frame(block['frame'])) / 2.0
                            end
                    pocket_door_block(clear, frame, depth)
                  end
      result = block.dup
      result.delete('detail_primitives')
      result['prims'] = generated['prims']
      %w[w d frame frame_depth clear_w].each { |key| result[key] = generated[key] if generated.key?(key) }
      # Generators normalise their width; keep the size asked for when the
      # result agrees with it, so a resize reports exactly what was typed.
      result['w'] = w if (result['w'] - w).abs < 1.0e-6
      result['d'] = d if (result['d'] - d).abs < 1.0e-6
      result.delete('custom')
      result
    end

    def self.configuration_for(block)
      values = {'detail'=>'detailed','drawing_scale'=>'50','clearance'=>'off','clearance_size'=>900.0}
      case smart_family(block)
      when 'table'
        # Chairs are drawn flush with the table by default, as on the card.
        values['seats']=(block['set_items'] || {})['seats'] || 4; values['spacing']=0.0
        values['shape']=block['id'].to_s.include?('round') ? 'round' : 'rectangle'; values['ends']='off'
      when 'desks'
        # Benching by default: desks side by side and rows back to back.
        values['columns']=2; values['rows']=2; values['spacing']=0.0
      when 'sectional'
        values['seats'] = 2
        values['arms'] = 'standard'; values['cushions'] = 'split'; values['back'] = 'loose'
        values['chaise'] = block['id'] == 'sectional_right' ? 'right' : 'left' unless block['id'] == 'sectional_u'
      when 'sofa'
        values['seats'] = block['id'] == 'armchair' ? 1 : block['id'][-1].to_i
        values['arms'] = 'standard'; values['back'] = 'loose'
        values['cushions'] = 'split' unless block['id'] == 'armchair'
      when 'casework'
        values['bays'] = 0 # Automatic: regenerate roughly 600 mm modules.
        values['layout'] = block['id'] =~ /wardrobe|closet_run/ ? 'hanging' : 'plain'
        if counter_run?(block)
          values['sink'] = 'none'; values['hob'] = 'none'
        end
      when 'layout' then values['spacing'] = 0.0
      when 'sliding' then values['panels'] = '2'
      when 'kitchen' then values.merge!(KITCHEN_DEFAULTS.fetch(block['id']))
      when 'garden' then values.merge!(GARDEN_BED_DEFAULTS)
      when 'wall' then values.merge!(WALL_DEFAULTS)
      when 'pool_pad' then values.merge!(POOL_PAD_DEFAULTS)
      when 'bath_room' then values.merge!(BATH_ROOM_DEFAULTS.fetch(block['id']))
      when 'bed'
        values['headboard'] = 'panel'; values['pillows'] = 'auto'; values['nightstands'] = 'both'
      end
      values['tv_diagonal'] = DEFAULT_TV_DIAGONAL if tv_option?(block)
      if (kind = opening_kind(block))
        values['frame'] = opening_frame(block['frame'])
        values['frame_depth'] = opening_depth_of(block, kind)
      end
      saved = block['configuration']
      defaults = values.dup
      values.merge!(saved.select { |key, _| values.key?(key) }) if saved.is_a?(Hash)
      # Imported packs, personal presets and older builds store configuration
      # verbatim. The clearance guides, paper pens and chair counts read it
      # without passing valid_configuration, so an unusable stored value falls
      # back to the family default instead of crashing or drawing the wrong
      # symbol.
      configuration_schema(block).each do |field|
        key = field['key']
        if field['type'] == 'choice'
          values[key] = defaults[key] unless field['choices'].any? { |choice| choice[0] == values[key] }
          next
        end
        # Parsed without raising: a stored value that is not a plain number
        # is simply unusable here.
        raw = values[key]
        number = raw.is_a?(Numeric) ? raw.to_f : (raw.to_s.strip =~ /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/ ? raw.to_s.to_f : nil)
        if number.nil? || !number.finite? || number < field['min'] || number > field['max']
          values[key] = defaults[key]
        elsif field['type'] == 'count'
          values[key] = number.round
        end
      end
      values
    end

    def self.tv_option?(block)
      (!block['source'] || block['source'] == 'built_in') && %w[tv_unit living_set_tv_lounge].include?(block['id'])
    end

    def self.configuration_schema(block)
      fields = []
      if tv_option?(block)
        fields << {'key'=>'tv_diagonal','label'=>'TV diagonal (inches)','type'=>'count','min'=>24,'max'=>115}
      end
      drawing_fields = [{'key'=>'detail','label'=>'Drawing detail','type'=>'choice','choices'=>[['detailed','Detailed'],['simple','Simple']]},
        {'key'=>'drawing_scale','label'=>'Drawing scale / paper pens','type'=>'choice','choices'=>[['20','1:20 · detail'],['50','1:50 · standard'],['100','1:100 · simplified'],['200','1:200 · overview']]},
        {'key'=>'clearance','label'=>'Clearance guide (preview only)','type'=>'choice','choices'=>[['off','Off'],['walk','Walking perimeter'],['chair','Chair pull-out'],['access','Front access'],['swing','Door swings']]},
        {'key'=>'clearance_size','label'=>'Guide distance','type'=>'length','min'=>0,'max'=>5000}]
      case smart_family(block)
      when 'table'
        fields << {'key'=>'seats','label'=>'Chair count','type'=>'count','min'=>2,'max'=>16}
        fields << {'key'=>'spacing','label'=>'Chair-to-table gap','type'=>'length','min'=>0,'max'=>1500}
        fields << {'key'=>'shape','label'=>'Table shape','type'=>'choice','choices'=>[['rectangle','Rectangle'],['oval','Oval'],['round','Round']]}
        fields << {'key'=>'ends','label'=>'End chairs','type'=>'choice','choices'=>[['off','None'],['on','One each end']]}
      when 'desks'
        fields << {'key'=>'columns','label'=>'Desk columns','type'=>'count','min'=>1,'max'=>6}
        fields << {'key'=>'rows','label'=>'Desk rows','type'=>'count','min'=>1,'max'=>4}
        fields << {'key'=>'spacing','label'=>'Space between workstations','type'=>'length','min'=>0,'max'=>3000}
      when 'sectional'
        fields << {'key'=>'seats','label'=>'Seats between chaises / arms','type'=>'count','min'=>1,'max'=>6}
        unless block['id'] == 'sectional_u'
          fields << {'key'=>'chaise','label'=>'Chaise side','type'=>'choice','choices'=>[['left','Left'],['right','Right']]}
        end
        fields << {'key'=>'arms','label'=>'Arms','type'=>'choice','choices'=>[['standard','Standard'],['slim','Slim'],['rolled','Rolled']]}
        fields << {'key'=>'cushions','label'=>'Seat cushions','type'=>'choice','choices'=>[['split','Per seat'],['bench','Bench']]}
        fields << {'key'=>'back','label'=>'Back','type'=>'choice','choices'=>[['loose','Cushions'],['tight','Tight']]}
      when 'sofa'
        fields << {'key'=>'seats','label'=>'Seat count','type'=>'count','min'=>1,'max'=>8}
        fields << {'key'=>'arms','label'=>'Arms','type'=>'choice','choices'=>[['standard','Standard'],['slim','Slim'],['rolled','Rolled'],['none','None']]}
        unless block['id'] == 'armchair'
          fields << {'key'=>'cushions','label'=>'Seat cushions','type'=>'choice','choices'=>[['split','Per seat'],['bench','Bench']]}
        end
        fields << {'key'=>'back','label'=>'Back','type'=>'choice','choices'=>[['loose','Cushions'],['tight','Tight']]}
      when 'casework'
        fields << {'key'=>'bays','label'=>'Bays (0 = automatic)','type'=>'count','min'=>0,'max'=>12}
        if counter_run?(block)
          fields << {'key'=>'sink','label'=>'Sink','type'=>'choice','choices'=>[['none','None'],['left','Left'],['center','Centre'],['right','Right']]}
          fields << {'key'=>'hob','label'=>'Hob','type'=>'choice','choices'=>[['none','None'],['gas','Gas'],['induction','Induction']]}
        else
          fields << {'key'=>'layout','label'=>'Interior layout','type'=>'choice','choices'=>[['plain','Open bays'],['hanging','Hanging'],['drawers','Drawer banks'],['mixed','Hanging + drawers']]}
        end
      when 'layout'
        fields << {'key'=>'spacing','label'=>'Extra furniture spacing','type'=>'length','min'=>0,'max'=>3000}
      when 'kitchen'
        fields << {'key'=>'fridge','label'=>'Fridge column','type'=>'choice','choices'=>[['left','Left end'],['right','Right end'],['none','None']]}
        fields << {'key'=>'tall','label'=>'Tall unit','type'=>'choice','choices'=>[['none','None'],['oven','Oven tower'],['pantry','Pantry']]}
        fields << {'key'=>'sink','label'=>'Sink','type'=>'choice','choices'=>[['left','Left'],['center','Centre'],['right','Right']]}
        fields << {'key'=>'hob','label'=>'Hob','type'=>'choice','choices'=>[['gas','Gas'],['induction','Induction'],['none','None']]}
        fields << {'key'=>'dishwasher','label'=>'Dishwasher','type'=>'choice','choices'=>[['on','Beside the sink'],['off','None']]}
        fields << {'key'=>'wall','label'=>'Wall units and hood','type'=>'choice','choices'=>[['on','Shown'],['off','Hidden']]}
      when 'wall'
        fields << {'key'=>'construction','label'=>'Construction','type'=>'choice','choices'=>[['hatch','Hatched (masonry)'],['outline','Outline only'],['cavity','Cavity wall'],['stud','Stud partition']]}
        fields << {'key'=>'ends','label'=>'Ends','type'=>'choice','choices'=>[['both','Both closed'],['left','Left open'],['right','Right open'],['none','Both open']]}
      when 'bath_room'
        fields << {'key'=>'wc','label'=>'WC','type'=>'choice','choices'=>[['close','Close-coupled'],['wall','Wall-hung']]}
        fields << {'key'=>'basin','label'=>'Basin','type'=>'choice','choices'=>[['vanity','Vanity'],['wall','Wall basin']]}
        fields << {'key'=>'door','label'=>'Door','type'=>'choice','choices'=>[['left','Front wall, left'],['right','Front wall, right'],['none','None']]}
        fields << {'key'=>'hinge','label'=>'Door hinge','type'=>'choice','choices'=>[['left','Left'],['right','Right']]}
        fields << {'key'=>'door_width','label'=>'Door width','type'=>'length','min'=>600,'max'=>1000}
      when 'pool_pad'
        fields << {'key'=>'pumps','label'=>'Pumps','type'=>'count','min'=>1,'max'=>3}
        fields << {'key'=>'filter','label'=>'Filter','type'=>'choice','choices'=>[['sand','Sand filter'],['cartridge','Cartridge filter']]}
        fields << {'key'=>'heater','label'=>'Heater','type'=>'choice','choices'=>[['heat_pump','Heat pump'],['gas','Gas heater'],['none','None']]}
        fields << {'key'=>'chlorinator','label'=>'Chlorinator','type'=>'choice','choices'=>[['salt','Salt chlorinator'],['none','None']]}
      when 'garden'
        fields << {'key'=>'planting','label'=>'Planting','type'=>'choice','choices'=>[['mixed','Mixed border'],['shrubs','Shrubs'],['hedge','Clipped hedge'],['grasses','Ornamental grasses']]}
        fields << {'key'=>'edging','label'=>'Edging','type'=>'choice','choices'=>[['kerb','Kerb'],['raised','Raised bed wall'],['none','None']]}
        fields << {'key'=>'spacing','label'=>'Plant spacing (0 = automatic)','type'=>'length','min'=>0,'max'=>3000}
      when 'sliding'
        fields << {'key'=>'panels','label'=>'Panels','type'=>'choice','choices'=>[['2','2 panels · XO'],['3','3 panels · XOX'],['4','4 panels · OXXO']]}
      when 'bed'
        fields << {'key'=>'headboard','label'=>'Headboard','type'=>'choice','choices'=>[['panel','Panel'],['upholstered','Padded'],['none','None']]}
        fields << {'key'=>'pillows','label'=>'Pillows','type'=>'choice','choices'=>[['auto','Auto'],['1','1'],['2','2'],['3','3']]}
        fields << {'key'=>'nightstands','label'=>'Nightstands','type'=>'choice','choices'=>[['both','Both'],['left','Left'],['right','Right'],['none','None']]}
      end
      if opening_kind(block)
        fields << {'key'=>'frame','label'=>'Frame width','type'=>'length','min'=>OPENING_FRAME_RANGE[0],'max'=>OPENING_FRAME_RANGE[1]}
        fields << {'key'=>'frame_depth','label'=>'Frame depth','type'=>'length','min'=>OPENING_FRAME_DEPTH_RANGE[0],'max'=>OPENING_FRAME_DEPTH_RANGE[1]}
      end
      fields + drawing_fields
    end

    def self.valid_configuration(block, changes)
      raise ArgumentError, 'Options must be an object.' unless changes.is_a?(Hash)
      values = configuration_for(block)
      raise ArgumentError, 'Unknown block option.' unless (changes.keys-values.keys).empty?
      values.merge!(changes)
      if !changes.key?('detail') && changes.key?('drawing_scale') && changes['drawing_scale'] != configuration_for(block)['drawing_scale']
        values['detail']=%w[100 200].include?(changes['drawing_scale']) ? 'simple' : 'detailed'
      end
      configuration_schema(block).each do |field|
        key = field['key']; value = values[key]
        if field['type'] == 'choice'
          raise ArgumentError, "Choose a valid #{field['label'].downcase}." unless field['choices'].any? { |c| c[0] == value }
        else
          # A blank or missing value gets the field's own message, not a raw
          # Float() error (and never a TypeError the draw tool cannot word).
          number = begin
            Float(value)
          rescue ArgumentError, TypeError
            nil
          end
          unless number && number.finite? && number >= field['min'] && number <= field['max'] &&
              (field['type'] != 'count' || number == number.to_i)
            raise ArgumentError, "#{field['label']} must be #{field['min']}–#{field['max']}."
          end
          values[key] = field['type'] == 'count' ? number.to_i : number
        end
      end
      values
    end

    def self.smart_nightstand(w, d)
      raise ArgumentError, 'Nightstands need at least 250 × 250 mm.' if w < 250 || d < 250
      draft_nightstand_sized(w, d)
    end

    def self.counter_run?(block)
      !!(block['id'].to_s =~ /\A(?:custom_)?base_cabinet(?:_|\z)/)
    end

    # A base-cabinet run in plan is its worktop: nosing, hidden module joints,
    # and an optional sink and hob, each one bay wide. The hob takes the bay
    # farthest from the sink.
    def self.smart_counter_run(w,d,options)
      bays = options['bays'] == 0 ? [[(w/600.0).ceil,1].max,12].min : options['bays']
      if options['bays'] == 0 && (options['sink'] != 'none' || options['hob'] != 'none')
        bays = [bays, [(w/450.0).floor,1].max].min
      end
      raise ArgumentError, 'Each bay needs at least 200 mm width and 450 mm depth.' if w/bays < 200 || d < 450
      bay = w/bays.to_f
      p = [pen_rect(0,0,w,d), pen_line(0,25,w,25,'thin')]
      (1...bays).each { |i| p << pen_line(bay*i,25,bay*i,d,'dashed') }
      wants = (options['sink']=='none' ? 0 : 1) + (options['hob']=='none' ? 0 : 1)
      raise ArgumentError, 'A sink and a hob need two bays; add a bay or widen the run.' if wants > bays
      raise ArgumentError, "A #{options['sink']=='none' ? 'hob' : 'sink'} needs a bay at least 450 mm wide." if wants > 0 && bay < 450
      sink_bay = { 'left'=>0, 'center'=>(bays-1)/2, 'right'=>bays-1 }[options['sink']]
      p.concat(counter_sink(bay*sink_bay,bay,d)) if sink_bay
      unless options['hob']=='none'
        hob_bay = sink_bay.nil? ? (bays-1)/2 : (sink_bay >= bays/2.0 ? 0 : bays-1)
        p.concat(counter_hob(bay*hob_bay,bay,d,options['hob']))
      end
      p
    end

    # A sink set into one worktop bay starting at x.
    def self.counter_sink(x,bay,d)
      cx = x + bay / 2.0
      y = (d - 390) / 2.0
      [pen_round(cx-210,y,420,310,40), pen_round(cx-190,y+20,380,270,30,'thin'),
       pen_circle(cx,y+155,24,'thin'), pen_circle(cx,y+375,22),
       pen_line(cx,y+353,cx,y+325)]
    end

    # A gas or induction hob in one worktop bay starting at x. Each hob keeps
    # its controls at the front, as the standalone cooktop does: a row of gas
    # knobs, or an induction touch strip on the glass.
    def self.counter_hob(x,bay,d,kind)
      p = []
      cx = x + bay / 2.0
      y = (d - 390) / 2.0
      cx1 = cx-100; cx2 = cx+100; y1 = y+135; y2 = y+295
      r = 72
      if kind=='gas'
        [[cx1,y1,r],[cx2,y1,r*0.8],[cx1,y2,r*0.8],[cx2,y2,r]].each { |cx,cy,rr| p << pen_circle(cx,cy,rr) << pen_circle(cx,cy,rr*0.55,'thin') }
        [-75,-25,25,75].each { |dx| p << pen_circle(cx+dx,y+32,12,'thin') }
      else
        p << pen_round(cx-210,y,420,390,20)
        [[cx1,y1,r],[cx2,y1,r*0.8],[cx1,y2,r*0.8],[cx2,y2,r]].each { |cx,cy,rr| p << pen_circle(cx,cy,rr,'thin') }
        p << pen_round(cx-90,y+18,180,26,8,'thin')
      end
      p
    end

    # Single-wall kitchens. Each card's defaults; the sheet can change them.
    KITCHEN_DEFAULTS = {
      'kitchen_linear_2400' => {'fridge'=>'right','tall'=>'none','sink'=>'left','hob'=>'induction','dishwasher'=>'on','wall'=>'on'},
      'kitchen_linear_3000' => {'fridge'=>'left','tall'=>'none','sink'=>'right','hob'=>'gas','dishwasher'=>'on','wall'=>'on'},
      'kitchen_linear_4200' => {'fridge'=>'left','tall'=>'oven','sink'=>'center','hob'=>'induction','dishwasher'=>'on','wall'=>'on'},
      'kitchen_l_3000' => {'fridge'=>'left','tall'=>'oven','sink'=>'center','hob'=>'induction','dishwasher'=>'on','wall'=>'on'},
      'kitchen_u_3000' => {'fridge'=>'left','tall'=>'pantry','sink'=>'center','hob'=>'gas','dishwasher'=>'on','wall'=>'on'},
      'kitchen_galley_3000' => {'fridge'=>'left','tall'=>'oven','sink'=>'center','hob'=>'induction','dishwasher'=>'on','wall'=>'on'}
    }.freeze

    # A single-wall kitchen: a tall fridge column and a tall oven or pantry
    # unit at the ends, and between them a worktop run with its sink, hob
    # and a dishwasher in the bay beside the sink. Wall units and the cooker
    # hood are above the cut, so they are hidden; the sink bay is left open
    # for a window.
    def self.smart_kitchen_linear(w,d,options)
      raise ArgumentError, 'A kitchen run needs at least 550 mm depth.' if d < 550
      tall = options['tall']=='none' ? nil : options['tall']
      left, right = case options['fridge']
                    when 'left' then ['fridge',tall]
                    when 'right' then [tall,'fridge']
                    else [nil,tall]
                    end
      col = 600.0
      run_x = left ? col : 0.0
      run_w = w-(left ? col : 0)-(right ? col : 0)
      raise ArgumentError, "Allow at least #{((left ? col : 0)+(right ? col : 0)+900).round} mm for the tall units and a 900 mm worktop run." if run_w < 900
      bays = [[(run_w/600.0).ceil,(run_w/450.0).floor,12].min,1].max
      p = moved(smart_counter_run(run_w,d,'bays'=>bays,'sink'=>options['sink'],'hob'=>options['hob']),run_x,0)
      bay = run_w/bays
      sink_bay = { 'left'=>0, 'center'=>(bays-1)/2, 'right'=>bays-1 }[options['sink']]
      hob_bay = options['hob']=='none' ? nil : (sink_bay >= bays/2.0 ? 0 : bays-1)
      if options['dishwasher']=='on'
        dw = [sink_bay-1,sink_bay+1].find { |b| b >= 0 && b < bays && b != hob_bay }
        raise ArgumentError, 'A dishwasher needs a bay beside the sink; widen the run.' unless dw
        # Marked by its front handle; the dashed layer is kept for what is
        # overhead, so the appliance under the worktop is not dashed too.
        p << pen_round(run_x+bay*dw+bay/2.0-60,32,120,20,8,'thin')
      end
      if options['wall']=='on'
        bays.times do |i|
          next if i == sink_bay
          x = run_x+bay*i
          p << (i == hob_bay ? pen_rect(x+bay/2.0-210,d-500,420,500,'dashed') : pen_rect(x,d-350,bay,350,'dashed'))
        end
      end
      [[left,0.0],[right,w-col]].each do |unit,x|
        next unless unit
        drawn = case unit
                when 'fridge' then draft_appliance(col,d,'fridge')
                when 'oven' then draft_tall_unit(col,d) + [pen_round(col*0.3,5,col*0.4,15,5,"thin")]
                else draft_casework_unit('pantry',col,d)
                end
        p.concat(moved(drawn,x,0))
      end
      p
    end

    # L-shaped, U-shaped and galley kitchens share the linear kitchen's
    # options. Runs are 600 mm deep; a corner bay where two runs meet stays
    # blind, so no sink, hob or dishwasher lands in it.
    KITCHEN_RUN_DEPTH = 600.0

    # One worktop run from x = 0 to len with its wall at y = d: optional tall
    # units at either end, then equal bays of about 600 mm. `sink` and
    # `hob_at` pick a bay among the usable ones ('left', 'center', 'right').
    def self.kitchen_run(len,d,spec)
      col = 600.0
      left = spec['left']; right = spec['right']
      run_x = left ? col : 0.0
      run_w = len.to_f-(left ? col : 0)-(right ? col : 0)
      need = (spec['blind_left'] ? 1 : 0)+(spec['blind_right'] ? 1 : 0)+((spec['sink'] || spec['hob']) ? 1 : 0)
      raise ArgumentError, "A #{spec['name']} run of #{len.round} mm is too short for its tall units and worktop; lengthen it." if run_w < [need,1].max*450
      bays = [[(run_w/600.0).ceil,need,1].max,12].min
      bay = run_w/bays
      usable = (0...bays).to_a
      usable.shift if spec['blind_left']
      usable.pop if spec['blind_right']
      p = [pen_rect(run_x,0,run_w,d), pen_line(run_x,25,run_x+run_w,25,'thin')]
      (1...bays).each { |i| p << pen_line(run_x+bay*i,25,run_x+bay*i,d,'dashed') }
      pick = lambda do |where, taken|
        free = usable-[taken]
        case where
        when 'left' then free.first
        when 'right' then free.last
        when 'center' then free[free.length/2]
        end
      end
      sink_bay = spec['sink'] ? pick.call(spec['sink'],nil) : nil
      hob_bay = nil
      if spec['hob']
        free = usable-[sink_bay]
        hob_bay = sink_bay ? free.max_by { |b| (b-sink_bay).abs } : pick.call(spec['hob_at'] || 'center',nil)
      end
      raise ArgumentError, "The #{spec['name']} run needs a free bay for the #{spec['sink'] ? 'sink' : 'hob'}; lengthen it." if (spec['sink'] && sink_bay.nil?) || (spec['hob'] && hob_bay.nil?)
      raise ArgumentError, "A sink or hob needs a bay at least 450 mm wide; lengthen the #{spec['name']} run." if (sink_bay || hob_bay) && bay < 450
      p.concat(counter_sink(run_x+bay*sink_bay,bay,d)) if sink_bay
      p.concat(counter_hob(run_x+bay*hob_bay,bay,d,spec['hob'])) if hob_bay
      if spec['dishwasher'] && sink_bay
        dw = [sink_bay-1,sink_bay+1].find { |b| usable.include?(b) && b != hob_bay }
        raise ArgumentError, 'A dishwasher needs a bay beside the sink; lengthen the run or choose None.' unless dw
        p << pen_round(run_x+bay*dw+bay/2.0-60,32,120,20,8,'thin')
      end
      if spec['wall']
        bays.times do |i|
          next if i == sink_bay
          x = run_x+bay*i
          p << (i == hob_bay ? pen_rect(x+bay/2.0-210,d-500,420,500,'dashed') : pen_rect(x,d-350,bay,350,'dashed'))
        end
      end
      [[left,0.0],[right,len-col]].each do |unit,x|
        next unless unit
        drawn = case unit
                when 'fridge' then draft_appliance(col,d,'fridge')
                when 'oven' then draft_tall_unit(col,d) + [pen_round(col*0.3,5,col*0.4,15,5,"thin")]
                else draft_casework_unit('pantry',col,d)
                end
        p.concat(moved(drawn,x,0))
      end
      p
    end

    # Ends of an L or U: 'left' is the free end of the left-hand run, 'right'
    # the free end of the right-hand one (the back run's right end on an L).
    def self.kitchen_end_units(options)
      tall = options['tall']=='none' ? nil : options['tall']
      case options['fridge']
      when 'left' then ['fridge',tall]
      when 'right' then [tall,'fridge']
      else [nil,tall]
      end
    end

    def self.smart_kitchen_shape(id,w,d,options)
      kd = KITCHEN_RUN_DEPTH
      left_end, right_end = kitchen_end_units(options)
      hob = options['hob']=='none' ? nil : options['hob']
      base = {'dishwasher'=>options['dishwasher']=='on','wall'=>options['wall']=='on'}
      sink = options['sink']
      case id
      when /\Akitchen_l_/
        raise ArgumentError, 'An L-shaped kitchen needs at least 2100 × 1800 mm.' if w < 2100 || d < 1800
        on_leg = sink=='left'
        back = kitchen_run(w,kd,base.merge('name'=>'back','right'=>right_end,'blind_left'=>true,
          'sink'=>on_leg ? nil : sink,'hob'=>on_leg ? hob : nil))
        leg = kitchen_run(d-kd,kd,base.merge('name'=>'side','left'=>left_end,
          'sink'=>on_leg ? 'center' : nil,'hob'=>on_leg ? nil : hob))
        moved(back,0,d-kd)+draft_turn(leg,d-kd,kd,1)
      when /\Akitchen_u_/
        raise ArgumentError, 'A U-shaped kitchen needs at least 2400 × 1800 mm.' if w < 2400 || d < 1800
        raise ArgumentError, 'Leave at least 900 mm between the side runs.' if w-2*kd < 900
        back = kitchen_run(w,kd,base.merge('name'=>'back','blind_left'=>true,'blind_right'=>true,
          'sink'=>sink=='center' ? 'center' : nil,'hob'=>sink=='center' ? nil : hob))
        left_leg = kitchen_run(d-kd,kd,base.merge('name'=>'left','left'=>left_end,'sink'=>sink=='left' ? 'center' : nil))
        right_leg = kitchen_run(d-kd,kd,base.merge('name'=>'right','right'=>right_end,
          'sink'=>sink=='right' ? 'center' : nil,'hob'=>sink=='center' ? hob : nil))
        moved(back,0,d-kd)+draft_turn(left_leg,d-kd,kd,1)+moved(draft_turn(right_leg,d-kd,kd,3),w-kd,0)
      else
        raise ArgumentError, 'Leave at least 900 mm between the two runs (2100 mm overall depth).' if d-2*kd < 900
        sink_run = kitchen_run(w,kd,base.merge('name'=>'sink','sink'=>sink))
        # The opposite run is turned half round, so its local left is the
        # plan's right.
        cook_run = kitchen_run(w,kd,base.merge('name'=>'cooking','left'=>right_end,'right'=>left_end,'hob'=>hob,'hob_at'=>'center'))
        moved(sink_run,0,d-kd)+draft_turn(cook_run,w,kd,2)
      end
    end

    def self.kitchen_prims(id,w,d,options)
      id.to_s.start_with?('kitchen_linear') ? smart_kitchen_linear(w,d,options) : smart_kitchen_shape(id.to_s,w,d,options)
    end

    # ------------------------------------------------------------------
    # Wall: a straight run `w` long and `t` thick, drawn as its two faces
    # with an optional hatch, cavity or stud build-up and closed or open
    # ends (open ends butt into the next wall). Doors and windows are their
    # own blocks, drawn into the gap between two walls.
    # ------------------------------------------------------------------

    WALL_DEFAULTS = {'construction'=>'hatch','ends'=>'both'}.freeze
    WALL_IDS = %w[wall].freeze
    WALL_THICKNESSES = [100.0, 150.0, 200.0].freeze
    WALL_SEGMENT_BUDGET = 4500

    def self.smart_wall(w,t,options)
      raise ArgumentError, 'A wall needs at least 100 mm length and 50–1000 mm thickness.' if w < 100 || t < 50 || t > 1000
      p = [pen_line(0,0,w,0), pen_line(0,t,w,t)]
      p.concat(wall_fill(0.0,w.to_f,0.0,t,options['construction']))
      ends = options['ends']
      p << pen_line(0,0,0,t) if %w[both right].include?(ends)
      p << pen_line(w,0,w,t) if %w[both left].include?(ends)
      raise ArgumentError, 'This wall is too long to draw in one block; split it into shorter runs.' if p.length > WALL_SEGMENT_BUDGET
      p
    end

    # ------------------------------------------------------------------
    # Wall runs: a wall drawn corner by corner. `pts` is the clicked face as
    # [x, y] points in mm; the thickness `t` lies on `side` (+1 left of the
    # direction of travel, -1 right). Corners are mitred, so each segment's
    # faces meet the next one's exactly, and each segment's build-up is
    # clipped to its own mitred outline. A closed run joins its last point
    # back to the first.
    # ------------------------------------------------------------------

    WALL_RUN_MIN = 50.0

    def self.offset_polyline(pts, dist, closed)
      n = pts.length
      edges = (closed ? n : n - 1).times.map do |i|
        a = pts[i]; b = pts[(i + 1) % n]
        len = Math.hypot(b[0] - a[0], b[1] - a[1])
        u = [(b[0] - a[0]) / len, (b[1] - a[1]) / len]
        off = [-u[1] * dist, u[0] * dist]
        [[a[0] + off[0], a[1] + off[1]], u]
      end
      (0...n).map do |j|
        if !closed && j == 0
          edges[0][0]
        elsif !closed && j == n - 1
          p0, u = edges[-1]
          len = Math.hypot(pts[j][0] - pts[j - 1][0], pts[j][1] - pts[j - 1][1])
          [p0[0] + u[0] * len, p0[1] + u[1] * len]
        else
          (p1, d1) = edges[(j - 1) % edges.length]
          (p2, d2) = edges[j % edges.length]
          den = d1[0] * d2[1] - d1[1] * d2[0]
          if den.abs < 1.0e-9
            p2
          else
            k = ((p2[0] - p1[0]) * d2[1] - (p2[1] - p1[1]) * d2[0]) / den
            [p1[0] + d1[0] * k, p1[1] + d1[1] * k]
          end
        end
      end
    end

    # The part of segment p-q inside the convex polygon `poly` (Cyrus-Beck),
    # or nil.
    def self.clip_to_convex(p, q, poly)
      area = 0.0
      poly.each_with_index { |a, i| b = poly[(i + 1) % poly.length]; area += a[0] * b[1] - b[0] * a[1] }
      orient = area >= 0 ? 1.0 : -1.0
      dx = q[0] - p[0]; dy = q[1] - p[1]
      t0 = 0.0; t1 = 1.0
      poly.each_with_index do |a, i|
        b = poly[(i + 1) % poly.length]
        nx = -(b[1] - a[1]) * orient; ny = (b[0] - a[0]) * orient
        num = nx * (p[0] - a[0]) + ny * (p[1] - a[1])
        den = nx * dx + ny * dy
        if den.abs < 1.0e-12
          return nil if num < 0
          next
        end
        t = -num / den
        if den > 0 then t0 = [t0, t].max else t1 = [t1, t].min end
        return nil if t0 > t1
      end
      a = [p[0] + dx * t0, p[1] + dy * t0]; b = [p[0] + dx * t1, p[1] + dy * t1]
      Math.hypot(b[0] - a[0], b[1] - a[1]) > 0.5 ? [a, b] : nil
    end

    def self.wall_run_prims(pts, t, side, construction, ends, closed)
      outer = wall_run_outline(pts, t, side, closed)
      n = pts.length
      p = []
      (closed ? n : n - 1).times do |i|
        a0 = pts[i]; a1 = pts[(i + 1) % n]; b0 = outer[i]; b1 = outer[(i + 1) % n]
        p << pen_line(a0[0], a0[1], a1[0], a1[1]) << pen_line(b0[0], b0[1], b1[0], b1[1])
        len = Math.hypot(a1[0] - a0[0], a1[1] - a0[1])
        u = [(a1[0] - a0[0]) / len, (a1[1] - a0[1]) / len]
        nrm = [-u[1] * side, u[0] * side]
        to_world = lambda { |x, y| [a0[0] + u[0] * x + nrm[0] * y, a0[1] + u[1] * x + nrm[1] * y] }
        quad = [a0, a1, b1, b0]
        reach = WALL_FILL_REACH * t
        wall_fill(-reach, len + reach, 0.0, t, construction).each do |q|
          style = q[-1]
          lines = if q[0] == 'r'
                    x, y, w, h = q[1, 4]
                    [[x, y, x + w, y], [x + w, y, x + w, y + h], [x + w, y + h, x, y + h], [x, y + h, x, y]]
                  else
                    [q[1, 4]]
                  end
          lines.each do |x1, y1, x2, y2|
            cut = clip_to_convex(to_world.call(x1, y1), to_world.call(x2, y2), quad)
            p << pen_line(cut[0][0], cut[0][1], cut[1][0], cut[1][1], style) if cut
          end
        end
      end
      unless closed
        p << pen_line(pts[0][0], pts[0][1], outer[0][0], outer[0][1]) if %w[both right].include?(ends)
        p << pen_line(pts[-1][0], pts[-1][1], outer[-1][0], outer[-1][1]) if %w[both left].include?(ends)
      end
      raise ArgumentError, 'This wall is too long to draw in one block; finish it and start another.' if p.length > WALL_SEGMENT_BUDGET
      [p, outer]
    end

    # A drawn wall run as a block: its primitives moved so the bounding box
    # starts at (0, 0), and that offset from the first clicked point.
    def self.wall_run_block(source, pts, side, options, closed, thickness)
      prims, outer = wall_run_prims(pts, thickness, side, options['construction'], options['ends'], closed)
      xs = (pts + outer).map { |q| q[0] }; ys = (pts + outer).map { |q| q[1] }
      ox = xs.min; oy = ys.min
      segments = closed ? pts.length : pts.length - 1
      block = {
        'id' => "#{source['id']}_run_#{(prims.hash & 0xffffff).to_s(16)}",
        'name' => "#{source['name']} — #{segments} segment#{segments == 1 ? '' : 's'}#{closed ? ', closed' : ''}",
        'cat' => source['cat'], 'w' => [xs.max - ox, 1.0].max, 'd' => [ys.max - oy, 1.0].max,
        'prims' => prims.map { |q| translate_primitive(q, -ox, -oy) },
        'tags' => (source['tags'] || []) + ['wall run'], 'configuration' => options
      }
      [apply_drawing_detail(block, options['detail']), [ox, oy]]
    end

    # A drawn run as separate straight walls, one per segment. Each piece is
    # drawn in its own frame (x along the segment from its first corner, y
    # to the left) with its ends cut on the mitres, so neighbouring pieces
    # meet exactly; the mitre itself is not drawn. Returns [block, [x, y]
    # corner in mm, angle in degrees, [dx, dy] shift of the block origin in
    # the segment frame] for each piece.
    def self.wall_segment_blocks(source, pts, side, options, closed, t)
      outer = wall_run_outline(pts, t, side, closed)
      n = pts.length
      count = closed ? n : n - 1
      run_ends = options['ends']
      (0...count).map do |i|
        a0 = pts[i]; a1 = pts[(i + 1) % n]
        len = Math.hypot(a1[0] - a0[0], a1[1] - a0[1])
        u = [(a1[0] - a0[0]) / len, (a1[1] - a0[1]) / len]
        local = lambda { |q| [(q[0] - a0[0]) * u[0] + (q[1] - a0[1]) * u[1], -(q[0] - a0[0]) * u[1] + (q[1] - a0[1]) * u[0]] }
        b0 = local.call(outer[i]); b1 = local.call(outer[(i + 1) % n])
        start_cap = !closed && i == 0 && %w[both right].include?(run_ends)
        end_cap = !closed && i == count - 1 && %w[both left].include?(run_ends)
        ends = start_cap ? (end_cap ? 'both' : 'right') : (end_cap ? 'left' : 'none')
        piece = { 'side' => side, 'm0' => b0[0] / t, 'm1' => (b1[0] - len) / t, 'label' => source['name'] }
        block, shift = wall_piece_block({ 'id' => source['id'], 'cat' => source['cat'], 'tags' => source['tags'] || [] },
                                        piece, len, t, options.merge('ends' => ends))
        [apply_drawing_detail(block, options['detail']), a0, Math.atan2(u[1], u[0]) * 180.0 / Math::PI, shift]
      end
    end

    # The build-up between a wall piece's faces from x = a to b.
    def self.wall_fill(a,b,y0,t,construction)
      p = []
      case construction
      when 'hatch'
        # 45° hatch clipped to the piece, about 100 mm apart.
        step = [100.0,t*0.5].max
        c = a-t
        while c < b
          ya = [0.0,a-c].max; yb = [t.to_f,b-c].min
          p << pen_line(c+ya,y0+ya,c+yb,y0+yb,'thin') if yb-ya > 1
          c += step
        end
      when 'cavity'
        raise ArgumentError, 'A cavity wall needs at least 250 mm thickness.' if t < 250
        leaf = 100.0; lo = y0+leaf; hi = y0+t-leaf
        p << pen_line(a,lo,b,lo) << pen_line(a,hi,b,hi)
        # Insulation in the cavity as a zigzag, one tooth per cavity width.
        tooth = [hi-lo,50.0].max
        n = [((b-a)/tooth).floor,1].max; step = (b-a)/n
        pts = (0..n).map { |i| [a+step*i, i.even? ? lo+5 : hi-5] }
        pts.each_cons(2) { |(xa,ya),(xb,yb)| p << pen_line(xa,ya,xb,yb,'thin') }
      when 'stud'
        raise ArgumentError, 'A stud partition needs at least 70 mm thickness.' if t < 70
        board = 15.0
        p << pen_line(a,y0+board,b,y0+board,'thin') << pen_line(a,y0+t-board,b,y0+t-board,'thin')
        first = (a/600.0).ceil*600.0
        first = a+22.5 if first-22.5 < a
        x = first
        while x+22.5 <= b
          p << pen_rect(x-22.5,y0+board,45,t-2*board,'thin')
          x += 600.0
        end
      end
      p
    end

    # ------------------------------------------------------------------
    # Bathroom layouts: a room w × d with its fittings in fixed places and
    # a door in the front wall (y = 0) opening inward. Fittings keep their
    # wall side against the room's walls; a door whose swing would reach a
    # fitting is refused rather than drawn through it.
    # ------------------------------------------------------------------

    BATH_ROOM_DEFAULTS = {
      'bath_linear_3000' => {'wc'=>'close','basin'=>'vanity','door'=>'left','hinge'=>'left','door_width'=>800.0},
      'bath_square_2000' => {'wc'=>'close','basin'=>'vanity','door'=>'right','hinge'=>'left','door_width'=>800.0}
    }.freeze

    # [width along its wall, depth, drawing] with the wall side at y = d. A
    # vanity takes `room` mm of wall when it can (600–900 mm).
    def self.bath_room_fixture(kind, options, room = 900.0)
      case kind
      when 'wc' then options['wc']=='wall' ? [400.0,600.0,draft_wc(400.0,600.0,'wall')] : [400.0,700.0,draft_wc(400.0,700.0,'close')]
      else
        return [600.0,500.0,draft_catalog_symbol('id'=>'basin_wall','w'=>600,'d'=>500)] if options['basin']=='wall'
        vw = [[room,900.0].min,600.0].max
        [vw,550.0,[pen_rect(0,0,vw,550), pen_line(0,530,vw,530,'thin')] + draft_basin((vw-460)/2.0,70,460,400)]
      end
    end

    # The room is laid out in its own frame and turned when it stands the
    # other way round, so a 1500 × 2700 room keeps the 2700 × 1500 layout
    # with its fittings along the long wall.
    def self.bath_room_prims(id,w,d,options)
      w = w.to_f; d = d.to_f
      if id == 'bath_linear_3000' && d > w
        return draft_turn(bath_room_frame(id,d,w,options),d,w,1)
      end
      bath_room_frame(id,w,d,options)
    end

    def self.bath_room_frame(id,w,d,options)
      p = []
      boxes = [] # [label, x0, y0, x1, y1] of each fitting, for the door check
      wc_w, wc_d, wc = bath_room_fixture('wc',options)
      if id == 'bath_linear_3000'
        # Basin, WC and shower in a row along the back wall; the shower takes
        # what the basin and WC leave, from 800 mm.
        wc_zone = 800.0
        bs_w, bs_d, basin = bath_room_fixture('basin',options,w-wc_zone-900-100)
        basin_zone = bs_w+100
        shower_w = [w-basin_zone-wc_zone,1000.0].min
        if shower_w < 800 || d < 1400
          raise ArgumentError, "This layout needs at least #{(basin_zone+wc_zone+800).round} mm along its long wall and 1400 mm across."
        end
        p.concat(moved(basin,(basin_zone-bs_w)/2.0,d-bs_d)); boxes << ['basin',(basin_zone-bs_w)/2.0,d-bs_d,(basin_zone+bs_w)/2.0,d]
        p.concat(moved(wc,basin_zone+(wc_zone-wc_w)/2.0,d-wc_d)); boxes << ['WC',basin_zone+(wc_zone-wc_w)/2.0,d-wc_d,basin_zone+(wc_zone+wc_w)/2.0,d]
        p.concat(moved(draft_shower_tray(shower_w,900.0),basin_zone+wc_zone,d-900)); boxes << ['shower',basin_zone+wc_zone,d-900,basin_zone+wc_zone+shower_w,d]
      else
        # Shower in the back-left corner, basin in the back-right corner and
        # the WC against the left wall near the front.
        sh = [[[w,d].min*0.45,800.0].max,1000.0].min
        bs_w, bs_d, basin = bath_room_fixture('basin',options,w-sh-100)
        if w < sh+bs_w || d < sh+wc_w+450
          raise ArgumentError, "This layout needs at least #{(sh+bs_w).round} mm width and #{(sh+wc_w+450).round} mm depth."
        end
        p.concat(moved(draft_shower_tray(sh,sh),0,d-sh)); boxes << ['shower',0,d-sh,sh,d]
        p.concat(moved(basin,w-bs_w,d-bs_d)); boxes << ['basin',w-bs_w,d-bs_d,w,d]
        wy = 150.0
        p.concat(moved(draft_turn(wc,wc_w,wc_d,1),0,wy)); boxes << ['WC',0,wy,wc_d,wy+wc_w]
      end
      door = options['door']
      if door == 'none'
        p.unshift(pen_rect(0,0,w,d,'normal'))
        return p
      end
      dw = options['door_width'].to_f
      x0 = door == 'left' ? 100.0 : w-100-dw
      x1 = x0+dw
      raise ArgumentError, "A #{dw.round} mm door does not fit in the #{w.round} mm front wall." if x0 < 0 || x1 > w
      left = options['hinge'] != 'right'
      hx = left ? x0 : x1
      boxes.each do |label, bx0, by0, bx1, by1|
        # The swing's quarter-circle, taken as its square, must stay 50 mm
        # clear of every fitting.
        dx = left ? [bx0-hx,0].max : [hx-bx1,0].max
        intersects_side = left ? bx1 >= hx-50 : bx0 <= hx+50
        if intersects_side && dx*dx + by0*by0 < (dw+50)**2
          raise ArgumentError, "The door swing reaches the #{label}; move the door or make the room larger."
        end
      end
      p.unshift(pen_line(0,0,x0,0), pen_line(x1,0,w,0), pen_line(w,0,w,d),
                pen_line(w,d,0,d), pen_line(0,d,0,0))
      p << pen_rect(left ? hx : hx-40, 0, 40, dw) << pen_arc(hx, 0, dw, left ? 0 : 90, left ? 90 : 180, 'dashed')
      p
    end

    def self.bath_room_set_items(options)
      items = {'basin'=>1,'toilet'=>1,'shower'=>1}
      items['door'] = 1 unless options['door']=='none'
      items
    end

    def self.bed_type_name(bw,bd)
      match=BED_STANDARD_SIZES.find { |_,w,d| (w-bw).abs < 0.5 && (d-bd).abs < 0.5 }
      return "Bed #{dimension_label(bw)} x #{dimension_label(bd)}" unless match
      match[0].split(' ').map { |word| word =~ /\A[A-Z]{2}\z/ || word == 'XL' ? word : word.capitalize }.join(' ')+' Bed'
    end

    def self.pool_pad_set_items(options)
      items = {'pool_pump'=>options['pumps'].to_i,'filter'=>1}
      items['heater'] = 1 unless options['heater']=='none'
      items['chlorinator'] = 1 if options['chlorinator']=='salt'
      items
    end

    def self.kitchen_set_items(options, id = nil)
      runs = id.to_s.start_with?('kitchen_u_') ? 3 : (id.to_s =~ /\Akitchen_(?:l|galley)_/ ? 2 : 1)
      items = {'worktop_run'=>runs,'sink'=>1}
      items['fridge'] = 1 unless options['fridge']=='none'
      items['hob'] = 1 unless options['hob']=='none'
      items['dishwasher'] = 1 if options['dishwasher']=='on'
      unless options['tall']=='none'
        item = runs == 1 ? 'tall_unit' : (options['tall']=='oven' ? 'oven_tower' : 'pantry')
        items[item] = 1
      end
      items
    end

    def self.smart_casework(w,d,options,id=nil)
      return smart_counter_run(w,d,options) if options.key?('sink')
      kind = casework_kind(id)
      bays = options['bays'] == 0 ? casework_auto_bays(kind,w) : options['bays']
      raise ArgumentError, 'Each bay needs at least 200 mm width and 150 mm depth.' if w/bays < 200 || d < 150
      draft_casework_unit(kind,w,d,bays,options['layout'])
    end

    # Subtract rectangular upholstery footprints and round side-table tops
    # (cx, cy, r) from rug edges. Lines outside the furniture remain; the
    # drawing has no visible rug through a seat or a table.
    def self.clip_rug_segment(segment, boxes, circles = [])
      parts = [segment]
      boxes.each do |box|
        parts = parts.each_with_object([]) do |s, out|
          x1,y1,x2,y2 = s; lo=0.0; hi=1.0
          [[x1,x2-x1,box[0],box[2]],[y1,y2-y1,box[1],box[3]]].each do |origin,delta,min,max|
            if delta.abs < 1.0e-9
              hi = -1 if origin < min || origin > max
            else
              a=(min-origin)/delta.to_f; b=(max-origin)/delta.to_f
              a,b=b,a if a>b
              lo=[lo,a].max; hi=[hi,b].min
            end
          end
          if hi <= lo
            out << s
          else
            out << [x1,y1,x1+(x2-x1)*lo,y1+(y2-y1)*lo] if lo > 1.0e-8
            out << [x1+(x2-x1)*hi,y1+(y2-y1)*hi,x2,y2] if hi < 1-1.0e-8
          end
        end
      end
      circles.each do |cx,cy,r|
        parts = parts.each_with_object([]) do |s, out|
          x1,y1,x2,y2 = s; dx=x2-x1; dy=y2-y1
          a=dx*dx+dy*dy; b=2*(dx*(x1-cx)+dy*(y1-cy)); c=(x1-cx)**2+(y1-cy)**2-r*r
          disc=b*b-4*a*c
          if a < 1.0e-12 || disc <= 0
            out << s
            next
          end
          root=Math.sqrt(disc); lo=(-b-root)/(2*a); hi=(-b+root)/(2*a)
          if hi <= 0 || lo >= 1
            out << s
          else
            out << [x1,y1,x1+dx*lo,y1+dy*lo] if lo > 1.0e-8
            out << [x1+dx*hi,y1+dy*hi,x2,y2] if hi < 1-1.0e-8
          end
        end
      end
      parts
    end

    def self.smart_layout(id,w,d,spacing,tv_diagonal = DEFAULT_TV_DIAGONAL)
      plan = LAYOUT_PLANS.fetch(id)
      # Parts keep their own footprints and only shift apart, so a request
      # smaller than the authored arrangement would overlap them.
      if w < plan['w'] - 1 || d < plan['d'] - 1
        raise ArgumentError, "This arrangement needs at least #{plan['w']} × #{plan['d']} mm."
      end
      boxes=[]; circles=[]; objects=[]; rugs=[]; labels=[]
      # Overall width/depth reposition objects; individual sizes stay fixed.
      plan['parts'].each do |part|
        kind=part['kind']; a=part['args'].dup
        x,y=a[0,2]
        if kind == 'side_table'
          pw=pd=(a[2] || 200)*2; x-=pw/2; y-=pd/2
        else
          pw=a[2] || 800; pd=a[3] || 850
        end
        cx=x+pw/2.0; cy=y+pd/2.0
        # A part set against an edge of the arrangement (a sofa on the wall
        # it is placed against) stays on that edge; the others spread out in
        # proportion. Only free parts move apart by the extra spacing.
        flush=lambda do |lo,size,total,grow,centre|
          if lo <= 1 then [0.0,true]
          elsif lo+size >= total-1 then [grow,true]
          else [grow*(centre/total),false]
          end
        end
        dx,pin_x=flush.call(x,pw,plan['w'],w-plan['w'],cx)
        dy,pin_y=flush.call(y,pd,plan['d'],d-plan['d'],cy)
        unless kind == 'rug' || kind == 'coffee_table'
          dx += cx < plan['w']*0.45 ? -spacing/2 : (cx > plan['w']*0.55 ? spacing/2 : 0) unless pin_x
          dy += cy < plan['d']*0.45 ? -spacing/2 : (cy > plan['d']*0.55 ? spacing/2 : 0) unless pin_y
        end
        a[0]+=dx; a[1]+=dy
        facing = nil
        if kind == 'chair'
          # Armchairs turn to face the middle of the arrangement.
          ox_c = cx-plan['w']/2.0; oy_c = cy-plan['d']/2.0
          facing = ox_c.abs > oy_c.abs ? (ox_c < 0 ? 'right' : 'left') : (oy_c < 0 ? 'up' : 'down')
          prims = living_chair_primitives(a[0],a[1],pw,pd,facing)
        elsif kind == 'tv'
          prims = living_tv_primitives(a[0],a[1],pw,pd,tv_diagonal)
        else
          prims = send('living_'+kind+'_primitives',*a)
        end
        if kind == 'rug'
          rugs.concat(prims)
        else
          objects.concat(prims)
          bx=x+dx; by=y+dy
          if kind == 'sectional'
            cw=[1000.0,pw*0.42].min
            boxes << [bx,by,bx+cw,by+pd] << [bx+cw,by+pd-sectional_depth(pd),bx+pw,by+pd]
          elsif kind == 'corner_sofa'
            sd=sectional_depth([pw,pd].min)
            boxes << [bx,by,bx+sd,by+pd] << [bx+sd,by+pd-sd,bx+pw,by+pd]
          elsif kind == 'chair' && %w[left right].include?(facing)
            boxes << [bx+pw/2.0-pd/2.0,by+pd/2.0-pw/2.0,bx+pw/2.0+pd/2.0,by+pd/2.0+pw/2.0]
          elsif %w[sofa sofa_vertical chair ottoman].include?(kind)
            boxes << [bx,by,bx+pw,by+pd]
          elsif kind == 'side_table'
            circles << [a[0],a[1],a[2] || 200]
          end
          labels << {'label'=>kind.tr('_',' ').capitalize,'width'=>pw,'depth'=>pd}
        end
      end
      rugs.each do |r|
        x,y,rw,rd=r[1,4]
        pen=r[5].is_a?(String) ? r[5] : 'thin'
        [[x,y,x+rw,y],[x+rw,y,x+rw,y+rd],[x+rw,y+rd,x,y+rd],[x,y+rd,x,y]].each do |line|
          clip_rug_segment(line,boxes,circles).each { |s| objects << ['l']+s+[pen] }
        end
      end
      # Spacing may enlarge the actual envelope. Shift the whole arrangement
      # together so its insertion bounds stay nonnegative without deformation.
      points=objects.flat_map do |p|
        case p[0]
        when 'l' then [[p[1],p[2]],[p[3],p[4]]]
        when 'r','rr' then [[p[1],p[2]],[p[1]+p[3],p[2]+p[4]]]
        when 'b' then [[p[1],p[2]],[p[3],p[4]],[p[5],p[6]],[p[7],p[8]]]
        when 'c','e' then [[p[1]-p[3],p[2]-(p[0]=='e' ? p[4] : p[3])],[p[1]+p[3],p[2]+(p[0]=='e' ? p[4] : p[3])]]
        when 'a' then (0..48).map { |i| a=(p[4]+(p[5]-p[4])*i/48.0)*Math::PI/180; [p[1]+p[3]*Math.cos(a),p[2]+p[3]*Math.sin(a)] }
        end
      end
      xs=points.map { |p| p[0] }; ys=points.map { |p| p[1] }
      ox=[xs.min,0].min; oy=[ys.min,0].min
      objects=objects.map { |p| translate_primitive(p,-ox,-oy) }
      [objects,[w,xs.max].max-ox,[d,ys.max].max-oy,labels]
    end

    def self.regenerate_block(block, dimensions, options)
      result=block.dup
      result.delete('detail_primitives')
      family=smart_family(block)
      w=dimensions['width']; d=dimensions['depth']
      case family
      when 'tv_unit'
        result['prims']=draft_tv_unit(w,d,options['tv_diagonal'])
      when 'table'
        return smart_table(result,w,d,options)
      when 'desks'
        return smart_desks(result,w,d,options)
      when 'nightstand'
        result['prims']=smart_nightstand(w,d)
      when 'sectional'
        arm = sectional_arm(options)
        side = block['id'] == 'sectional_u' ? w*0.56 : [1000.0,w*0.42].min+arm
        raise ArgumentError, 'Allow at least 350 mm per seat between the chaise and arms, and 1000 mm depth.' if w-side < options['seats']*350 || d<1000
        if block['id'] == 'sectional_u'
          raise ArgumentError, 'Allow at least 350 mm of cushion width inside each chaise arm.' if w * 0.28 - arm < 350
          result['prims'] = sectional_u_prims(w,d,options['seats'],options)
        else
          result['prims'] = sectional_chaise_left_prims(w,d,options['seats'],options)
          result['prims'] = mirror_prims_x(result['prims'],w) if options['chaise'] == 'right'
          result['name'] = 'Sectional — '+options['chaise'].capitalize+' Chaise'
        end
      when 'sofa'
        arm=sofa_arm(w,options['arms'])
        need=(options['seats']*350+2*arm).ceil
        if w < need || d < 450
          raise ArgumentError, "Allow at least 350 mm per seat#{arm > 0 ? ' plus the arms' : ''} (#{need} mm for #{options['seats']} seat#{options['seats']==1 ? '' : 's'}) and 450 mm depth."
        end
        result['prims']=draft_sofa(w,d,options['seats'],0,0,options)
        result['name']=options['seats']==1 ? 'Armchair' : 'Sofa '+options['seats'].to_s+'-Seat'
      when 'casework'
        result['prims']=smart_casework(w,d,options,block['id'])
      when 'sliding'
        return regenerate_opening(block, 'sliding', w, d, options)
      when 'kitchen'
        result['prims']=kitchen_prims(block['id'],w,d,options)
        result['set_items']=kitchen_set_items(options,block['id'])
      when 'pool'
        # Steps, lane line and ladder are regenerated at their true sizes.
        result['prims']=draft_pool(block['id'].sub('pool_',''),w,d)
      when 'wall'
        return wall_piece_block(result,block['wall_piece'],w,d,options)[0] if block['wall_piece']
        result['prims']=smart_wall(w,d,options)
      when 'bath_room'
        # The fittings keep their places; the room and door follow the size.
        result['prims']=bath_room_prims(block['id'],w,d,options)
        result['set_items']=bath_room_set_items(options)
      when 'pool_pad'
        # Units are spaced again across the pad and joined by fresh pipes.
        result['prims']=draft_pool_pad(w,d,options)
        result['set_items']=pool_pad_set_items(options)
      when 'redrawn'
        # Drawn again at the new size, so repeated parts (fins, bays, bays of
        # lockers, landings) are added rather than stretched.
        result['prims']=draft_catalog_symbol(block.merge('w'=>w,'d'=>d))
        if block['id']=='bar_counter_4'
          stools=[(w/600.0).floor,1].max
          result['name'] = "Bar Counter + #{stools} #{stools == 1 ? 'Stool' : 'Stools'}"
          result['set_items']={'bar_counter'=>1,'bar_stool'=>stools,'seats'=>stools}
        end
      when 'garden'
        # Plants are re-spaced along the new length rather than stretched.
        result['prims']=draft_garden_bed(w,d,options)
      when 'stair'
        # Whole treads refill the new run; a spiral stays round in its well.
        result['prims']=draft_stair(block['id'],w,d)
      when 'bed'
        bw=dimensions['bed_width']; bd=dimensions['bed_length']; nw=dimensions['nightstand_width']; nd=dimensions['nightstand_depth']; gap=dimensions['gap']
        raise ArgumentError, 'Beds need at least 600 × 1200 mm.' if bw<600 || bd<1200
        stands=options['nightstands']; left_on=%w[both left].include?(stands); right_on=%w[both right].include?(stands)
        pillows=options['pillows']=='auto' ? (bw>=1200 ? 2 : 1) : options['pillows'].to_i
        raise ArgumentError, "#{pillows} pillows need a bed at least #{(pillows*190+90).ceil} mm wide." if (bw-50-40*(pillows+1))/pillows < 150
        lx=left_on ? nw+gap : 0.0
        w=lx+bw+(right_on ? gap+nw : 0.0); d=left_on || right_on ? [bd,nd].max : bd
        bed=draft_bed(bw,bd,pillows,options['headboard']).map { |p| translate_primitive(p,lx,d-bd) }
        left=left_on ? smart_nightstand(nw,nd).map { |p| translate_primitive(p,0,d-nd) } : []
        right=right_on ? smart_nightstand(nw,nd).map { |p| translate_primitive(p,lx+bw+gap,d-nd) } : []
        count=(left_on ? 1 : 0)+(right_on ? 1 : 0)
        result['prims']=left+bed+right
        result.merge!('sleep_w'=>bw,'sleep_d'=>bd,'nightstand_width'=>nw,'nightstand_depth'=>nd,'nightstand_gap'=>gap,
                      'nightstand_count'=>count,'bed_x'=>lx)
        result['set_items']=(block['set_items'] || {}).merge('nightstand'=>count) if block['set_items']
        base_name=block['name'].to_s.sub(/ \+ Nightstands?\z/,'')
        # The one Bed card is named after the size it is set to, so a placed
        # bed still reads "King Bed" in the model.
        base_name=bed_type_name(bw,bd) if block['id'].to_s=='bed_queen' || block['bed_card']
        result['name']=base_name+(count==2 ? ' + Nightstands' : (count==1 ? ' + Nightstand' : ''))
      when 'layout'
        result['prims'],w,d,result['component_dimensions']=smart_layout(block['id'],w,d,options['spacing'],options['tv_diagonal'])
        result['layout_width']=dimensions['width']; result['layout_depth']=dimensions['depth']
      else
        kind = opening_kind(block)
        return nil unless kind
        return regenerate_opening(block, kind, w, d, options)
      end
      result['name']=scale_bar_name(w) if block['id']=='scale_bar'
      result['w']=w; result['d']=d
      result.delete('custom')
      result
    end

    def self.apply_drawing_detail(block, detail)
      full = block['detail_primitives'] || block['prims']
      result=block.merge('detail_primitives'=>full)
      result['prims'] = if detail == 'simple'
        max_area=full.map { |p| %w[r rr].include?(p[0]) ? p[3]*p[4] : 0 }.max || 0
        basic=full.reject { |p| style_for_primitive(p,block,max_area) == 'thin' }
        basic.empty? ? [full.first] : basic
      else
        full
      end
      result
    end
  end
end
