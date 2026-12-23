# Plan Crafter editing and drawing workflows. by Bogdan Demchenko
module Demchenko
  module CadDrawer
    DRAWING_SCALES = {'20'=>[0.5,0.25,0.13], '50'=>[0.35,0.18,0.10],
                      '100'=>[0.25,0.13,0.09], '200'=>[0.18,0.10,0.07]}.freeze

    def self.with_card_size(sizes, card, label)
      base = block_by_id(card['id'].to_s) || card
      dims = edit_dimensions(base)
      seats = configuration_for(base)['seats']
      own = {'width'=>dims['width'],'depth'=>dims['depth']}
      matched = sizes.any? do |s|
        own.all? { |k, v| (s['dimensions'][k].to_f - v.to_f).abs < 0.5 } && (s['options']['seats'].nil? || s['options']['seats'] == seats)
      end
      matched ? sizes : [standard_size(label.call(seats), own, seats ? {'seats'=>seats} : {})] + sizes
    end

    def self.numeric_size(dimensions, options = {}, suffix = nil)
      label = dimensions.values.map { |v| dimension_label(v) }.join(' × ')
      standard_size(suffix ? "#{label} #{suffix}" : label, dimensions, options, true, suffix)
    end

    def self.clearance_coords(block)
      options=configuration_for(block); mode=options['clearance']; gap=options['clearance_size'].to_f
      return [] if mode=='off'
      w=block['w']; d=block['d']
      if mode=='swing'
        result=[]
        # Swings are the dashed arcs; solid arcs are cushions, bowls and
        # rounded corners, and dashed lines are hidden edges or travel.
        (block['detail_primitives'] || block['prims']).each do |p|
          append_primitive_coords(result,p,0,0) if p[0]=='a' && p[-1]=='dashed'
        end
        return result
      end
      side_clearance = mode=='walk' || (mode=='chair' && (options['ends']=='on' || options['shape']=='round'))
      x=side_clearance ? -gap : 0; y=-gap
      right=side_clearance ? w+gap : w
      top=mode=='walk' || mode=='chair' ? d+gap : 0
      [[x,y,right,y],[right,y,right,top],[right,top,x,top],[x,top,x,y]]
    end

    # Dining and conference sets: a rectangular, oval or round table with
    # complete 450 x 400 mm chairs, optionally one at each end.
    def self.smart_table(block,w,d,options)
      n=options['seats']; gap=options['spacing']
      shape=options['shape'] || (block['id'].include?('round') ? 'round' : 'rectangle')
      raise ArgumentError,'Table width and depth must be at least 600 mm.' if w<600 || d<600
      margin=400+gap; p=[]
      # Chairs along the sides stay within the table's length, so a table
      # without end chairs needs no margin at its ends.
      # Two chairs can sit one at each end with none along the sides.
      ends=shape != 'round' && options['ends']=='on' && n>=2 ? 2 : 0
      mx=shape == 'round' || ends==2 ? margin : 0
      if shape == 'round'
        # Elliptical table; distribute complete chairs about its perimeter.
        rx=w/2.0; ry=d/2.0
        # Neighbouring chairs must clear each other at the table edge: the
        # chord between their centrelines has to exceed a chair's width.
        raise ArgumentError,'Increase the table size or reduce the chair count.' if n.times.any? { |i|
          a = 2 * Math::PI * i / n
          b = 2 * Math::PI * (i + 1) / n
          Math.hypot(rx * (Math.sin(b) - Math.sin(a)), ry * (Math.cos(b) - Math.cos(a))) < 460
        }
        # A round table is a true circle; only an oval one needs an ellipse.
        if (rx-ry).abs < 1.0e-9
          p.concat(draft_round_table(margin+rx,margin+ry,rx))
        else
          p << ['e',margin+rx,margin+ry,rx,ry,'normal']
          p << ['e',margin+rx,margin+ry,rx-40,ry-40,'thin']
        end
        n.times do |i|
          # Each chair faces along the table edge's normal and is set out
          # from it until no part of the chair enters the table, so chairs
          # meet an oval as flush as they meet a circle. Its corners stay
          # curves when it is turned.
          t=i*2*Math::PI/n
          px=margin+rx+rx*Math.sin(t); py=margin+ry-ry*Math.cos(t)
          nx=Math.sin(t)/rx; ny=-Math.cos(t)/ry; len=Math.sqrt(nx*nx+ny*ny); nx/=len; ny/=len
          turn=Math.atan2(nx,-ny)
          chair=nil
          push=0.0
          loop do
            dist=gap+200+push
            chair=rotated_primitives(draft_chair(0,0,'up'),225,200,turn,px+nx*dist,py+ny*dist)
            inside=sample_points(chair).any? { |x,y| ((x-margin-rx)/rx)**2+((y-margin-ry)/ry)**2 < 0.9999 }
            break unless inside
            # A chair that cannot clear the table within 600 mm would be
            # drawn overlapping it; say so rather than place that.
            raise ArgumentError,'Increase the table size or reduce the chair count.' if push >= 600
            push+=5
          end
          p.concat(chair)
        end
        # Turned chairs can project beyond the axis-aligned margin; measure
        # how far, so the set is only as large as its drawing.
        xs, ys = sample_points(p).transpose
        left, right = xs.minmax
        bottom_edge, top_edge = ys.minmax
        if n > 2
          # Multi-chair sets keep their catalog planning envelope.
          overflow = [-left, right - w - 2 * margin, -bottom_edge, top_edge - d - 2 * margin].max
          extra = [(overflow - 0.01).ceil, 0].max
          left = bottom_edge = -extra
          right = w + 2 * margin + extra
          top_edge = d + 2 * margin + extra
        end
        p = p.map { |primitive| translate_primitive(primitive, -left, -bottom_edge) }
        total_width = right - left
        total_depth = top_edge - bottom_edge
      else
        sides=n-ends; top=(sides/2.0).ceil; bottom=sides-top
        # An oval is a stadium: its straight run needs it longer than deep.
        raise ArgumentError,'Make an oval table longer than it is deep, or choose Round.' if shape=='oval' && w<=d
        # Chairs along an oval stay on its straight run.
        span=shape=='oval' ? w-d*0.6 : w
        start=mx+(w-span)/2.0
        per_chair=shape=='oval' ? 480 : 500
        if top>0 && span/top < per_chair
          raise ArgumentError,"Allow at least #{per_chair} mm of table length per chair on each side."
        end
        if shape=='oval'
          r=d/2.0
          p += styled(horizontal_capsule(mx,mx+w,margin+r,r),'normal')
          p += styled(horizontal_capsule(mx+40,mx+w-40,margin+r,r-40),'thin')
        else
          p += draft_table(mx,margin,w,d,40)
        end
        [[top,margin+d+gap,'down'],[bottom,0,'up']].each do |count,y,facing|
          count.times { |i| p.concat(draft_chair(start+(i+0.5)*span/count-225,y,facing)) }
        end
        if ends==2
          p.concat(draft_chair(0,margin+d/2.0-225,'right'))
          p.concat(draft_chair(mx+w+gap,margin+d/2.0-225,'left'))
        end
        total_width = w + 2 * mx
        total_depth = d + 2 * margin
      end
      inventory = (block['set_items'] || {'table'=>1,'chair'=>n}).dup
      inventory[inventory.keys.find { |key| key.end_with?('chair') } || 'chair'] = n
      inventory['seats'] = n
      family = (block['catalog_id'] || block['id']).split('_').first
      title = {'meeting'=>'Meeting Table', 'outdoor'=>'Outdoor Dining Set', 'conference'=>'Conference Set',
               'banquet'=>'Banquet Set'}.fetch(family, 'Dining Set')
      block.merge('prims'=>p,'w'=>total_width,'d'=>total_depth,
        'layout_width'=>w,'layout_depth'=>d,
        'name'=>title+' - '+n.to_s+' Seats',
        'set_items'=>inventory,
        'component_dimensions'=>[{'label'=>'Table','width'=>w,'depth'=>d},{'label'=>n.to_s+' chairs','width'=>450,'depth'=>400}])
    end

    def self.smart_desks(block,w,d,options)
      cols=options['columns']; rows=options['rows']; gap=options['spacing']
      raise ArgumentError,'Each desk needs at least 800 × 500 mm.' if w<800 || d<500
      p=[]
      rows.times do |row|
        cols.times do |col|
          x=col*(w+gap); y=row*(d+600+gap)
          # Square-cornered peripherals keep a 24-desk cluster inside the
          # segment budget; the chair keeps its full outline. Odd rows turn
          # round, so each pair of rows is a face-to-face bench across the
          # spine, as on the catalog card.
          if row.odd?
            p << ['r',x,y,w,d,'normal']
            p << ['r',x+w/2-220,y+70,440,40,'normal'] << ['r',x+w/2-60,y+20,120,50,'thin']
            p << ['r',x+w/2-215,y+d-200,430,150,'thin']
            p.concat(draft_chair(x+w/2-225,y+d+100,'down'))
          else
            p << ['r',x,y+600,w,d,'normal']
            p << ['r',x+w/2-220,y+600+d-110,440,40,'normal'] << ['r',x+w/2-60,y+600+d-70,120,50,'thin']
            p << ['r',x+w/2-215,y+650,430,150,'thin']
            p.concat(draft_chair(x+w/2-225,y+100,'up'))
          end
        end
      end
      block.merge('prims'=>p,'w'=>cols*w+(cols-1)*gap,'d'=>rows*(d+600)+(rows-1)*gap,
        'layout_width'=>w,'layout_depth'=>d,'name'=>'Desk Cluster - '+(rows*cols).to_s+' Workstations',
        'set_items'=>{'desk'=>rows*cols,'task_chair'=>rows*cols,'monitor'=>rows*cols,'seats'=>rows*cols},
        'component_dimensions'=>[{'label'=>'Each desk','width'=>w,'depth'=>d},{'label'=>'Each chair','width'=>450,'depth'=>400}])
    end

    # One-click sizes for the dialog's size chips. Values are millimetres;
    # options (seat counts) travel with the size that implies them.
    BED_STANDARD_SIZES = [['UK single',900,1900],['EU single',900,2000],['Double',1350,1900],['King',1500,2000],['Super king',1800,2000],
                          ['US twin',965,1905],['US twin XL',965,2030],['US full',1370,1905],['US queen',1530,2030],
                          ['US king',1930,2030],['Cal king',1830,2130]].freeze
    CASEWORK_STANDARD_SIZES = {
      # Listed before 'wardrobe', which would otherwise claim these ids.
      'wardrobe_shallow'=>[[1000,440],[1500,440],[2000,440],[2500,440]],
      'wardrobe'=>[[1000,600],[1500,600],[2000,600],[2400,600]], 'closet_run'=>[[1200,650],[1800,650],[2400,650]],
      'bookcase'=>[[800,350],[1200,350],[1600,350]], 'base_cabinet'=>[[1800,600],[2400,600],[3000,600],[3600,600]],
      'pantry'=>[[600,600],[900,600],[1200,600]], 'dresser'=>[[900,500],[1200,500],[1600,500]]
    }.freeze
    OPENING_STANDARD_WIDTHS = {
      'door'=>[600,700,800,900,1000], 'door_double'=>[1200,1500,1800], 'window'=>[600,900,1200,1500,1800],
      'sliding_door'=>[1800,2400,3000], 'pocket_door'=>[700,800,900]
    }.freeze
    SCALED_STANDARD_SIZES = {
      'bathtub'=>[[1500,700],[1700,750],[1800,800]], 'shower'=>[[800,800],[900,900],[1000,1000]],
      'shower_rect'=>[[1200,800],[1200,900],[1400,900]], 'coffee_table'=>[[1000,500],[1200,600],[1400,700]],
      'desk'=>[[1200,600],[1400,700],[1600,800]], 'dining_table_oval'=>[[1600,900],[1800,900],[2200,1000]],
      'garden_bed_linear'=>[[2000,600],[3000,1000],[4000,1000],[6000,1000]],
      'radiator'=>[[600,100],[800,100],[1000,100],[1200,100],[1600,100]],
      'lift'=>[[1600,1900],[1700,2000],[2000,2300]], 'ramp'=>[[1000,6000],[1200,7500],[1500,12000]],
      'parking_bay'=>[[2400,4800],[2500,5000],[2700,5500]], 'parking_accessible'=>[[3600,5000],[3900,5500]],
      'hedge'=>[[2000,500],[3000,600],[6000,800]], 'lockers'=>[[900,500],[1200,500],[1800,500]],
      'window_bay'=>[[1800,500],[2400,600],[3000,700]], 'bar_counter_4'=>[[1800,1050],[2400,1050],[3000,1050]],
      'pool_filter_sand'=>[[500,500],[600,600],[750,750]], 'pool_heat_pump'=>[[800,400],[1000,450],[1200,500]]
    }.freeze

    def self.standard_size(label, dimensions, options = {}, numeric = false, suffix = nil)
      size = {'label'=>label,'dimensions'=>dimensions,'options'=>options}
      size['numeric'] = true if numeric
      size['suffix'] = suffix if suffix
      size
    end

    def self.standard_sizes(block, card = block)
      id=card['id'].to_s.sub(/\Acustom_/,''); family=smart_family(block)
      widths=OPENING_STANDARD_WIDTHS[id]
      if (card['custom'] && family.nil?) || (widths && (card['custom'] || id=='window_slider'))
        return (widths || []).map { |w| numeric_size({'width'=>w}) }
      end
      dims=edit_dimensions(block)
      # Mattress sizes suit beds; cribs, bunks, daybeds and sofa beds also
      # carry sleeping dimensions but none of these sizes.
      if dims.key?('bed_width')
        return family=='bed' ? BED_STANDARD_SIZES.map { |label,w,d| standard_size(label,{'bed_width'=>w,'bed_length'=>d}) } : []
      end
      case family
      when 'sofa'
        return [] if block['id']=='armchair'
        sizes=[[2,1600],[3,2100],[4,2700]].map { |n,w| standard_size("#{n}-seat",{'width'=>w,'depth'=>900},{'seats'=>n}) }
        with_card_size(sizes, card, lambda { |n| "#{n}-seat" })
      when 'table'
        sizes = if block['id'].to_s.start_with?('conference')
          [[6,2400,1000],[8,3000,1200],[10,3600,1200]]
        elsif block['id'].to_s.include?('round')
          [[4,1100,1100],[6,1400,1400],[8,1700,1700]]
        else
          [[2,800,800],[4,1200,800],[6,1800,900],[8,2400,1000]]
        end
        with_card_size(sizes.map { |n,w,d| standard_size("#{n} seats",{'width'=>w,'depth'=>d},{'seats'=>n}) }, card, lambda { |n| "#{n} seats" })
      when 'bath_room'
        sizes = block['id']=='bath_linear_3000' ? [[2600,1500],[3000,1500],[3300,1700]] : [[1900,1900],[2000,2000],[2200,2200]]
        sizes.map { |w,d| numeric_size({'width'=>w,'depth'=>d}) }
      when 'pool_pad'
        [['Compact',1800,800,{'pumps'=>1,'heater'=>'none','chlorinator'=>'none'}],['With salt',2300,900,{'pumps'=>1,'heater'=>'none','chlorinator'=>'salt'}],
         ['Full',3400,1200,{'pumps'=>1,'heater'=>'heat_pump','chlorinator'=>'salt'}],['Twin pump',3400,1200,{'pumps'=>2,'heater'=>'heat_pump','chlorinator'=>'salt'}]].map { |label,w,d,opts| standard_size(label,{'width'=>w,'depth'=>d},opts) }
      when 'wall'
        # Plain thicknesses keep the chosen construction; the two build-ups
        # a thickness alone cannot reach set theirs.
        WALL_THICKNESSES.map { |t| numeric_size({'depth'=>t}, {}, 'thick') }
      when 'desks'
        [['Compact',1200,600],['Standard',1400,700],['Wide',1600,800]].map { |label,w,d| standard_size(label,{'width'=>w,'depth'=>d}) }
      when 'casework'
        key=CASEWORK_STANDARD_SIZES.keys.find { |k| id==k || id.start_with?(k+'_') }
        (CASEWORK_STANDARD_SIZES[key] || []).map { |w,d| numeric_size({'width'=>w,'depth'=>d}) }
      else
        (SCALED_STANDARD_SIZES[block['id'].to_s] || []).map { |w,d| numeric_size({'width'=>w,'depth'=>d}) }
      end
    end

    def self.personal_presets
      data=read_json_default('personal_presets',[])
      data.is_a?(Array) ? data.select { |p| p.is_a?(Hash) && p['block'].is_a?(Hash) && p['name'].is_a?(String) }[0,100] : []
    end

    def self.preset_action(action,raw)
      request=callback_data(raw); values=personal_presets
      case action
      when 'save'
        block=dimension_request(request)
        answer=UI.inputbox(['Preset name'],[block['name']], 'Save Personal Preset')
        return unless answer
        name=answer[0].to_s.strip[0,100]
        raise ArgumentError,'Enter a preset name.' if name.empty?
        raise ArgumentError,'Delete a preset before adding more (maximum 100).' if values.size>=100
        values << {'id'=>Digest::SHA256.hexdigest(name+Time.now.to_f.to_s)[0,16],'name'=>name,'block'=>persistable_block(block)}
        write_json_default('personal_presets',values)
      when 'load'
        preset=values.find { |p| p['id']==request['preset_id'] }
        raise ArgumentError,'Preset is unavailable.' unless preset
        block=preset['block']; validate_block!(block)
        @preset_block=block
        execute_dialog_script("CD.presetLoaded(#{json_for_script(dialog_block(block))})")
      when 'delete'
        values.reject! { |p| p['id']==request['preset_id'] }
        write_json_default('personal_presets',values)
      else
        raise ArgumentError,'Unknown preset action.'
      end
      execute_dialog_script("CD.presetsReady(#{json_for_script(personal_presets.map { |p| {'id'=>p['id'],'name'=>p['name']} })})")
    rescue StandardError => e
      log_error('personal preset',e); UI.messagebox(e.message)
    end

    def self.drawing_svg(block)
      scale=configuration_for(block)['drawing_scale']; denominator=scale.to_i
      weights=DRAWING_SCALES.fetch(scale); coords,styles=expanded_coords_and_styles(block)
      padding=denominator*2.0; w=block['w']+padding*2; d=block['d']+padding*2
      # A segment continuing the previous one in the same pen extends its
      # path, so a tessellated swing carries one dash pattern on paper.
      runs=[]
      coords.each_with_index do |s,i|
        run=runs.last
        if run && run[0]==styles[i] && run[1]==[s[0],s[1]]
          run[2] << 'L'+s[2].to_s+' '+(-s[3]).to_s
        else
          runs << [styles[i],nil,'M'+s[0].to_s+' '+(-s[1]).to_s+'L'+s[2].to_s+' '+(-s[3]).to_s]
        end
        runs.last[1]=[s[2],s[3]]
      end
      paths=runs.map do |style,_,data|
        weight=style=='thick' ? weights[0] : (style=='thin' ? weights[2] : weights[1])
        dash=style=='dashed' ? ' stroke-dasharray="'+(denominator*2).to_s+' '+denominator.to_s+'"' : ''
        '<path d="'+data+'" stroke-width="'+(weight*denominator).to_s+'"'+dash+'/>'
      end
      '<svg xmlns="http://www.w3.org/2000/svg" width="'+(w/denominator).to_s+'mm" height="'+(d/denominator).to_s+'mm" viewBox="'+[-padding,-block['d']-padding,w,d].join(' ')+'"><g fill="none" stroke="#111111">'+paths.join+'</g></svg>'
    end

    def self.export_drawing(request)
      block=dimension_request(request)
      path=UI.savepanel('Export Scaled SVG',nil,safe_slug(block['name'],'drawing')+'.svg')
      # The dialog blocks both actions while a request is in flight, so a
      # cancelled picker has to release them or the panel stays stuck.
      return execute_dialog_script("CD.dimensionStatus('Export cancelled.')") unless path
      path += '.svg' unless File.extname(path).downcase=='.svg'
      File.open(path,'wb') { |file| file.write(drawing_svg(block)) }
      execute_dialog_script("CD.dimensionStatus('Scaled SVG exported.')")
    end
  end
end
