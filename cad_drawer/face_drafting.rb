# Face-based CAD linework. Kept separate from catalog component geometry.
module Demchenko
  module CadDrawer
    FACE_DRAFT_MODES = %w[single double boards tiles hatch window].freeze
    FACE_DRAFT_LIMIT = 12000
    FACE_DRAFT_MAX_FACES = 100
    FACE_DRAFT_EPS = 0.001 # mm
    FACE_WINDOW_NAMES = {'window'=>'Window', 'fixed'=>'Fixed Window', 'slider'=>'Sliding Window',
      'casement'=>'Casement Window', 'awning'=>'Awning Window', 'double_hung'=>'Double-Hung Window',
      'bay'=>'Bay Window', 'corner'=>'Corner Window'}.freeze

    def self.face_window_type(block)
      return nil unless block && (!block['source'] || block['source'] == 'built_in')
      id = block['id'].to_s
      return 'window' if id =~ /\A(?:custom_)?window(?:_[\d_]+)?\z/
      type = id.sub(/\Awindow_/, '')
      FACE_WINDOW_NAMES.key?(type) && id == 'window_' + type ? type : nil
    end

    FACE_DOOR_NAMES = {'door'=>'Door', 'door_double'=>'Double Door', 'sliding'=>'Sliding Door'}.freeze

    # Hinged, double and sliding doors, which are rebuilt to the opening
    # exactly as when their gap is clicked in the model.
    def self.face_door_kind(block)
      return nil unless block && (!block['source'] || block['source'] == 'built_in')
      kind = opening_kind(block)
      return nil unless FACE_DOOR_NAMES.key?(kind)
      kind == 'sliding' && !block['id'].to_s.include?('sliding_door') ? nil : kind
    end

    def self.face_window_source(options)
      source = catalog_block_by_id(options['window_id'] || 'custom_window')
      raise ArgumentError, 'Choose a window or door from the built-in catalog.' unless face_window_type(source) || face_door_kind(source)
      return source if face_door_kind(source)
      source['custom'] ? custom_block('window', CUSTOM_BASES['window']['default']) : source
    end

    def self.face_opening_name(source)
      door = face_door_kind(source)
      door ? FACE_DOOR_NAMES[door] : FACE_WINDOW_NAMES[face_window_type(source)]
    end

    def self.draft_face?(item)
      defined?(Sketchup::Face) && item.is_a?(Sketchup::Face) && item.valid?
    end

    # Edges may accompany faces in a SketchUp window selection. Other objects
    # are refused so a mixed selection cannot silently draft only part of it.
    def self.draft_faces(model)
      items = model.selection.to_a
      faces = items.select { |item| draft_face?(item) }
      unless !faces.empty? && faces.length <= FACE_DRAFT_MAX_FACES &&
             items.all? { |item| draft_face?(item) || (defined?(Sketchup::Edge) && item.is_a?(Sketchup::Edge)) } &&
             faces.all? { |face| in_active_context?(face, model) }
        raise ArgumentError, 'Select up to 100 wall, floor or window-opening faces in the current editing context (edges may also be selected).'
      end
      faces
    end

    def self.face_draft_options(raw)
      options = raw.is_a?(String) ? JSON.parse(raw) : raw
      raise ArgumentError, 'Choose a wall, floor or window drawing style.' unless options.is_a?(Hash) && FACE_DRAFT_MODES.include?(options['mode'])
      result = { 'mode' => options['mode'] }
      if options['mode'] == 'window'
        result['window_id'] = options['window_id'].to_s if options.key?('window_id')
        source = face_window_source(result)
        if options.key?('window_configuration')
          changes = options['window_configuration']
          raise ArgumentError, 'Window settings must be an object.' unless changes.is_a?(Hash)
          changes = changes.dup
          LENGTH_OPTION_KEYS.each do |key|
            changes[key] = parse_display_length(changes[key]) if changes[key].is_a?(String)
          end
          result['window_configuration'] = valid_configuration(source, changes)
        end
        if options.key?('window_depth')
          depth = Float(options['window_depth'])
          raise ArgumentError, 'Enter a valid bay-window projection depth.' unless depth.finite? && depth >= 200 && depth <= MAX_BLOCK_DIMENSION_MM
          result['window_depth'] = depth
        end
        if options.key?('window_flip')
          raise ArgumentError, 'Window side must be on or off.' unless [true,false].include?(options['window_flip'])
          result['window_flip'] = options['window_flip']
        end
        return result
      end
      {'spacing'=>[80, 5, 10000], 'length'=>[1200, 5, 100000],
       'leaf'=>[70, 5, 500], 'angle'=>[0, -360, 360]}.each do |key, range|
        value = Float(options.key?(key) ? options[key] : range[0])
        unless value.finite? && value >= range[1] && value <= range[2]
          raise ArgumentError, "#{key.capitalize} must be between #{range[1]} and #{range[2]}#{key == 'angle' ? ' degrees' : ' mm'}."
        end
        result[key] = value
      end
      result
    end

    def self.face_draft_area(poly)
      poly.each_with_index.inject(0.0) do |area, (a, i)|
        b = poly[(i + 1) % poly.length]
        area + a[0] * b[1] - b[0] * a[1]
      end * 0.5
    end

    def self.face_draft_edges(loops)
      loops.flat_map { |poly| poly.each_with_index.map { |p, i| [p, poly[(i + 1) % poly.length]] } }
    end

    def self.face_draft_inside?(point, loops)
      x, y = point; inside = false
      loops.each do |poly|
        poly.each_with_index do |a, i|
          b = poly[(i + 1) % poly.length]
          if (a[1] > y) != (b[1] > y) && x < a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1])
            inside = !inside
          end
        end
      end
      inside
    end

    # Even/odd scan conversion clips to concave boundaries and every hole.
    # Half-open edge crossings avoid counting a shared vertex twice.
    def self.face_draft_scan(loops, y)
      crossings = []
      face_draft_edges(loops).each do |a, b|
        next unless (a[1] > y) != (b[1] > y)
        crossings << a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1])
      end
      crossings.sort.each_slice(2).map { |a, b| [a, b] if b && b - a > FACE_DRAFT_EPS }.compact
    end

    def self.face_draft_rotate(loops, angle)
      c = Math.cos(angle); s = Math.sin(angle)
      loops.map { |poly| poly.map { |x, y| [c * x - s * y, s * x + c * y] } }
    end

    def self.face_draft_append(lines, a, b, style)
      return if Math.hypot(b[0] - a[0], b[1] - a[1]) < FACE_DRAFT_EPS
      raise ArgumentError, 'This pattern is too dense. Increase the spacing or select fewer faces.' if lines.length >= FACE_DRAFT_LIMIT
      lines << [a, b, style]
    end

    # Parallel rows, optionally subtracting the cavity intervals from each row.
    def self.face_draft_rows(lines, loops, spacing, angle, cavity = [])
      rotated = face_draft_rotate(loops, -angle)
      inner = face_draft_rotate(cavity, -angle)
      ys = rotated.flatten(1).map { |p| p[1] }
      first = (ys.min / spacing).ceil; last = (ys.max / spacing).floor
      raise ArgumentError, 'This pattern is too dense. Increase the spacing.' if last - first > FACE_DRAFT_LIMIT
      c = Math.cos(angle); s = Math.sin(angle)
      (first..last).each do |row|
        y = row * spacing
        intervals = face_draft_scan(rotated, y)
        face_draft_scan(inner, y).each do |lo, hi|
          intervals = intervals.flat_map do |a, b|
            if hi <= a || lo >= b then [[a, b]]
            else [[a, [lo, b].min], [[hi, a].max, b]].select { |l, r| r - l > FACE_DRAFT_EPS }
            end
          end
        end
        intervals.each do |a, b|
          face_draft_append(lines, [c * a - s * y, s * a + c * y], [c * b - s * y, s * b + c * y], 'thin')
        end
      end
    end

    def self.face_draft_distance(point, loops)
      face_draft_edges(loops).map do |a, b|
        dx = b[0] - a[0]; dy = b[1] - a[1]
        t = [[((point[0] - a[0]) * dx + (point[1] - a[1]) * dy) / (dx * dx + dy * dy), 0.0].max, 1.0].min
        Math.hypot(point[0] - a[0] - t * dx, point[1] - a[1] - t * dy)
      end.min
    end

    def self.face_draft_cross(a, b, c)
      (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    end

    # A double wall is the selected footprint minus an inset cavity. Refuse
    # offsets that collapse or intersect rather than guessing a new topology.
    def self.face_draft_cavity(loops, leaf)
      inset = loops.map { |poly| offset_polyline(poly, leaf, true) }
      fail_message = 'The double-wall leaves do not fit this footprint. Reduce Leaf thickness or split the face into simpler wall runs.'
      loops.each_with_index do |poly, i|
        raise ArgumentError, fail_message if face_draft_area(poly) * face_draft_area(inset[i]) <= 0
        poly.each_with_index do |a, j|
          b = poly[(j + 1) % poly.length]; p = inset[i][j]; q = inset[i][(j + 1) % poly.length]
          raise ArgumentError, fail_message if (b[0] - a[0]) * (q[0] - p[0]) + (b[1] - a[1]) * (q[1] - p[1]) <= 0
        end
      end
      edges = face_draft_edges(inset)
      edges.each_with_index do |(a, b), i|
        [a, [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]].each do |p|
          unless face_draft_inside?(p, loops) && face_draft_distance(p, loops) >= leaf - 0.01
            raise ArgumentError, fail_message
          end
        end
        edges[(i + 1)..-1].each do |c, d|
          next if [a, b].any? { |p| [c, d].any? { |q| Math.hypot(p[0] - q[0], p[1] - q[1]) < FACE_DRAFT_EPS } }
          if face_draft_cross(a, b, c) * face_draft_cross(a, b, d) <= 0 && face_draft_cross(c, d, a) * face_draft_cross(c, d, b) <= 0 &&
             [a[0], b[0]].min <= [c[0], d[0]].max && [c[0], d[0]].min <= [a[0], b[0]].max &&
             [a[1], b[1]].min <= [c[1], d[1]].max && [c[1], d[1]].min <= [a[1], b[1]].max
            raise ArgumentError, fail_message
          end
        end
      end
      inset
    end

    # Regenerate catalog types without flattening sashes or operating arcs into
    # the wall thickness. A bay keeps its projection; a corner uses the whole
    # selected rectangle as its plan extent.
    def self.face_window_geometry(source, width, depth, options)
      type = face_window_type(source)
      config = valid_configuration(source, options['window_configuration'] || {})
      if type == 'window' || type == 'slider'
        block = resized_block(source, {'width'=>width, 'depth'=>depth}, config.merge('frame_depth'=>depth))
      elsif type == 'bay' || type == 'corner'
        target_depth = type == 'bay' ? (options['window_depth'] || source['d']) : depth
        block = resized_block(source, {'width'=>width, 'depth'=>target_depth}, config)
      else
        # Regenerate the width first, keeping the catalog's frame construction.
        # Double-hung sash offsets occupy a 200 mm frame; awning and casement
        # operate from a 100 mm frame, with their projection drawn beyond it.
        base_depth = type == 'double_hung' ? 200.0 : (type == 'fixed' ? depth : OPENING_FRAME_DEPTH)
        block = source.merge('w'=>width, 'd'=>base_depth,
          'prims'=>draft_catalog_symbol(source.merge('w'=>width, 'd'=>base_depth)))
        block.delete('detail_primitives')
        block = apply_drawing_detail(block, config['detail'])
      end
      coords, styles = expanded_coords_and_styles(block)
      if %w[double_hung casement awning].include?(type)
        frame_depth = type == 'double_hung' ? 200.0 : OPENING_FRAME_DEPTH
        return [coords, styles] if (depth - frame_depth).abs < 1.0e-9
        coords = coords.map do |segment|
          copy = segment.dup
          [1,3].each do |i|
            y = copy[i]
            copy[i] = y <= frame_depth ? y * depth / frame_depth : y + depth - frame_depth
          end
          copy
        end
      end
      [coords, styles]
    end

    # Origin, leg directions and leg lengths of a six-vertex L-shaped loop, or
    # nil unless it is a right-angled L. The origin is the outer corner,
    # opposite the single reflex vertex.
    def self.face_corner_frame(poly, tolerance)
      reflex = (0...6).select { |i| face_draft_cross(poly[(i-1)%6], poly[i], poly[(i+1)%6]) < 0 }
      return nil unless reflex.length == 1
      o = (reflex.first + 3) % 6
      a = poly[o]; p = poly[(o+1)%6]; q = poly[(o-1)%6]
      width = Math.hypot(p[0]-a[0], p[1]-a[1]); depth = Math.hypot(q[0]-a[0], q[1]-a[1])
      return nil if width < FACE_DRAFT_EPS || depth < FACE_DRAFT_EPS
      u = [(p[0]-a[0])/width, (p[1]-a[1])/width]; v = [(q[0]-a[0])/depth, (q[1]-a[1])/depth]
      return nil if (u[0]*v[0] + u[1]*v[1]).abs > 1.0e-3
      local = poly.map { |pt| dx=pt[0]-a[0]; dy=pt[1]-a[1]; [dx*u[0]+dy*u[1], dx*v[0]+dy*v[1]] }
      return nil unless local.all? { |x,y| x > -tolerance && y > -tolerance && x < width+tolerance && y < depth+tolerance }
      [a, u, v, width, depth]
    end

    # Reuse the catalog window generator, fitted to a rectangular plan opening.
    # The longest side is the opening width; no bounding-box approximation is
    # allowed, because that could silently draw across an angled jamb or hole.
    def self.face_draft_window_lines(loops, options = {})
      source = face_window_source(options)
      type = face_window_type(source)
      door = face_door_kind(source)
      message = "For a #{door ? 'door' : 'window'}, select a rectangular plan face filling the opening between its jambs, without holes."
      tolerance = 0.05 # mm, to allow rounding in imported rectangular outlines
      if type == 'corner' && loops.length == 1 && loops.first.length == 6
        # An L-shaped face (two wall legs meeting at a corner): the window
        # turns the corner, its legs running along the L's two outer edges.
        a, u, v, width, depth = face_corner_frame(loops.first, tolerance)
        raise ArgumentError, 'For a corner window, select an L-shaped face with square legs, or a rectangle covering both window legs.' unless a
      else
        raise ArgumentError, message unless loops.length == 1 && loops.first.length == 4
        poly = loops.first
        index = (0...4).max_by { |i| a=poly[i]; b=poly[(i+1)%4]; Math.hypot(b[0]-a[0], b[1]-a[1]) }
        a = poly[index]; b = poly[(index+1)%4]
        width = Math.hypot(b[0]-a[0], b[1]-a[1])
        raise ArgumentError, message if width < FACE_DRAFT_EPS
        u = [(b[0]-a[0])/width, (b[1]-a[1])/width]; v = [-u[1], u[0]]
        local = poly.map { |p| dx=p[0]-a[0]; dy=p[1]-a[1]; [dx*u[0]+dy*u[1], dx*v[0]+dy*v[1]] }
        depth = local.map { |p| p[1] }.max
        unless depth > 0 && local.all? { |x,y| [x.abs, (x-width).abs].min < tolerance && [y.abs, (y-depth).abs].min < tolerance }
          raise ArgumentError, message
        end
      end
      epsilon = 1.0e-6
      if door
        unless depth >= OPENING_FRAME_DEPTH_RANGE[0]-epsilon && depth <= OPENING_FRAME_DEPTH_RANGE[1]+epsilon
          raise ArgumentError, "A door opening must be #{OPENING_FRAME_DEPTH_RANGE[0].round}–#{OPENING_FRAME_DEPTH_RANGE[1].round} mm deep. Select its plan footprint, rather than its elevation."
        end
        block = drawn_opening_block(source, width, options['window_configuration'], depth)
        coords, styles = expanded_coords_and_styles(block)
        return coords.each_with_index.map do |segment, i|
          points = [[segment[0],segment[1]],[segment[2],segment[3]]].map do |x,y|
            y = depth - y if options['window_flip']
            [a[0]+u[0]*x+v[0]*y, a[1]+u[1]*x+v[1]*y]
          end
          [points[0], points[1], styles[i]]
        end
      end
      spec = CUSTOM_BASES['window']
      max_depth = type == 'corner' ? spec['max'] : OPENING_FRAME_DEPTH_RANGE[1]
      unless width >= spec['min']-epsilon && width <= spec['max']+epsilon && depth >= OPENING_FRAME_DEPTH_RANGE[0]-epsilon && depth <= max_depth+epsilon
        if type == 'corner'
          raise ArgumentError, 'For a corner window, select a rectangle covering both window legs (400–4000 mm along each wall).'
        end
        raise ArgumentError, "A window opening must be #{spec['min']}–#{spec['max']} mm wide and #{OPENING_FRAME_DEPTH_RANGE[0].round}–#{OPENING_FRAME_DEPTH_RANGE[1].round} mm deep. Select its plan footprint, rather than its elevation."
      end
      width = [[width, spec['min'].to_f].max, spec['max'].to_f].min
      depth = [[depth, OPENING_FRAME_DEPTH_RANGE[0]].max, max_depth.to_f].min
      coords, styles = face_window_geometry(source, width, depth, options)
      coords.each_with_index.map do |segment, i|
        points = [[segment[0],segment[1]],[segment[2],segment[3]]].map do |x,y|
          y = depth - y if options['window_flip']
          [a[0]+u[0]*x+v[0]*y, a[1]+u[1]*x+v[1]*y]
        end
        [points[0], points[1], styles[i]]
      end
    end

    # All inputs and output are in mm in the face's plane. Outer loops are CCW
    # and holes CW. Patterns share the editing axes, so adjacent floors align.
    def self.face_draft_lines(loops, options)
      return face_draft_window_lines(loops, options) if options['mode'] == 'window'
      lines = []; mode = options['mode']; angle = options['angle'] * Math::PI / 180
      face_draft_edges(loops).each { |a, b| face_draft_append(lines, a, b, 'normal') }
      if mode == 'single' || mode == 'double'
        cavity = mode == 'double' ? face_draft_cavity(loops, options['leaf']) : []
        face_draft_edges(cavity).each { |a, b| face_draft_append(lines, a, b, 'normal') }
        face_draft_rows(lines, loops, options['spacing'], angle + Math::PI / 4, cavity)
      elsif mode == 'hatch'
        face_draft_rows(lines, loops, options['spacing'], angle + Math::PI / 4)
      else
        face_draft_rows(lines, loops, options['spacing'], angle)
        if mode == 'tiles'
          face_draft_rows(lines, loops, options['length'], angle + Math::PI / 2)
        else
          # Stagger the board end joints by half a board on alternate rows.
          rotated = face_draft_rotate(loops, -angle)
          xs = rotated.flatten(1).map { |p| p[0] }; ys = rotated.flatten(1).map { |p| p[1] }
          first = (ys.min / options['spacing']).floor; last = (ys.max / options['spacing']).ceil - 1
          cols = ((xs.max - xs.min) / options['length']).ceil + 2
          raise ArgumentError, 'This pattern is too dense. Increase board width or length.' if (last - first + 1) * cols > FACE_DRAFT_LIMIT
          vertical = face_draft_rotate(rotated, -Math::PI / 2)
          c = Math.cos(angle); s = Math.sin(angle)
          (first..last).each do |row|
            low = row * options['spacing']; high = low + options['spacing']
            shift = row.odd? ? options['length'] / 2 : 0
            (( (xs.min - shift) / options['length']).ceil..((xs.max - shift) / options['length']).floor).each do |col|
              x = col * options['length'] + shift
              face_draft_scan(vertical, -x).each do |a, b|
                a = [a, low].max; b = [b, high].min
                next if b - a < FACE_DRAFT_EPS
                face_draft_append(lines, [c * x - s * a, s * x + c * a], [c * x - s * b, s * x + c * b], 'thin')
              end
            end
          end
        end
      end
      lines
    end

    def self.face_draft_plane(face)
      n = [face.normal.x.to_f, face.normal.y.to_f, face.normal.z.to_f]
      major = (0..2).max_by { |i| n[i].abs }; n = n.map { |v| -v } if n[major] < 0
      axis = n[0].abs < 0.9 ? [1.0, 0, 0] : [0, 1.0, 0]
      dot = (0..2).inject(0.0) { |t, i| t + axis[i] * n[i] }
      x = (0..2).map { |i| axis[i] - dot * n[i] }; len = Math.sqrt(x.inject(0.0) { |t, v| t + v * v }); x = x.map { |v| v / len }
      y = [n[1]*x[2]-n[2]*x[1], n[2]*x[0]-n[0]*x[2], n[0]*x[1]-n[1]*x[0]]
      p = face.outer_loop.vertices.first.position
      height = p.x * n[0] + p.y * n[1] + p.z * n[2]
      loops = face.loops.sort_by { |loop| loop == face.outer_loop ? 0 : 1 }.each_with_index.map do |loop, index|
        poly = loop.vertices.map do |vertex|
          p = vertex.position
          [(p.x*x[0]+p.y*x[1]+p.z*x[2])/MM, (p.x*y[0]+p.y*y[1]+p.z*y[2])/MM]
        end
        # Ignore redundant collinear vertices (common on imported outlines).
        poly = poly.each_with_index.reject { |a, i| face_draft_cross(poly[(i-1)%poly.length], a, poly[(i+1)%poly.length]).abs < 1.0e-7 }.map(&:first)
        raise ArgumentError, 'A selected face has a degenerate boundary.' if poly.length < 3
        poly.reverse! if (face_draft_area(poly) > 0) != (index == 0)
        poly
      end
      raise ArgumentError, 'A selected face is too complex. Simplify its boundary.' if loops.inject(0) { |t, p2| t + p2.length } > 500
      [loops, x, y, n, height]
    end

    def self.apply_face_drafting(raw, model = Sketchup.active_model)
      options = face_draft_options(raw)
      faces = draft_faces(model)
      # Validate all geometry before opening an undo operation.
      total = 0
      plans = faces.each_with_index.map do |face, number|
        loops, x, y, n, height = face_draft_plane(face)
        begin
          lines = face_draft_lines(loops, options)
        rescue ArgumentError => e
          raise ArgumentError, "Face #{number + 1} of #{faces.length}: #{e.message}" if faces.length > 1
          raise
        end
        total += lines.length
        raise ArgumentError, 'This selection creates too many lines. Increase spacing or select fewer faces.' if total > FACE_DRAFT_LIMIT
        [face, lines, x, y, n, height]
      end
      ids = faces.map { |face| face.respond_to?(:persistent_id) ? face.persistent_id : face.entityID }
      previous = model.active_entities.select do |item|
        item.is_a?(Sketchup::Group) && ids.include?(item.get_attribute(PREF_KEY, 'draft_face_id'))
      end
      raise ArgumentError, 'An existing face drawing is locked. Unlock it before updating.' if previous.any? { |g| g.locked? }
      operation = false
      begin
        model.start_operation('Draw CAD from Faces', true); operation = true
        previous.each(&:erase!)
        plans.each_with_index do |(face, lines, x, y, n, height), index|
          group = model.active_entities.add_group
          group.name = 'CAD ' + {'single'=>'Single Wall','double'=>'Double Wall','boards'=>'Floor Boards','tiles'=>'Floor Tiles','hatch'=>'Hatch','window'=>'Window'}[options['mode']]
          group.name = 'CAD ' + face_opening_name(face_window_source(options)) if options['mode'] == 'window'
          group.layer = tag_for(model)
          group.set_attribute(PREF_KEY, 'draft_face_id', ids[index])
          group.set_attribute(PREF_KEY, 'face_draft', JSON.generate(options))
          lines.each do |a, b, style|
            points = [a, b].map do |u, v|
              coords = (0..2).map { |i| x[i] * u * MM + y[i] * v * MM + n[i] * (height + 0.2 * MM) }
              Geom::Point3d.new(*coords)
            end
            edge = group.entities.add_line(*points)
            edge.set_attribute(PREF_KEY, 'line_style', style) if edge
          end
        end
        model.commit_operation; operation = false
      rescue StandardError
        model.abort_operation if operation
        raise
      end
      faces.length
    end

    def self.face_draft_request(raw)
      count = apply_face_drafting(raw)
      execute_dialog_script("CD.faceDraftStatus(#{json_for_script("Applied CAD drawing to #{count} face#{count == 1 ? '' : 's'}. One Undo reverts it.")}, false)")
      count
    rescue StandardError => e
      log_error('face drawing', e)
      execute_dialog_script("CD.faceDraftStatus(#{json_for_script(e.message)}, true)")
      nil
    end
  end
end
