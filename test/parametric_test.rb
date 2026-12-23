require_relative 'test_helper'

class ParametricTest < Minitest::Test
  CD=Demchenko::CadDrawer
  def setup
    Sketchup.reset_runtime!
    Sketchup.active_model=Sketchup::Test::Model.new
  end
  def test_casework_regenerates_modules_without_stretching_panel_thickness
    block=CD.block_by_id('dresser')
    result=CD.resized_block(block,{'width'=>2400,'depth'=>750},{'layout'=>'mixed'})
    # Dividers stay single thin lines inside a 25 mm top edge at any width.
    partitions=result['prims'].select { |p| p[0]=='l' && p[1]==p[3] && p[2]==25 && p[4]==725 && p[-1]=='thin' }
    assert_equal 3,partitions.length
    assert_includes result['prims'],['r',25,25,2350.0,700.0,'thin']
    assert_equal 2,result['prims'].count { |p| p[0]=='rr' && p[-1]=='thin' }, 'drawer banks'
    assert result['prims'].any? { |p| p[0]=='l' && p[1]!=p[3] && p[2]!=p[4] }, 'hanger strokes'
    assert CD.definition_geometry_matches?(CD.definition_for(result),result)
    assert_raises(ArgumentError) { CD.resized_block(block,{'width'=>500},{'bays'=>8}) }
  end
  # Every resizable card is its own default regeneration: opening Adjust
  # changes neither the drawing nor the footprint until a value does.
  def test_every_resizable_card_is_its_own_default_regeneration
    norm=lambda { |prims| prims.map { |p| p.map { |v| v.is_a?(Numeric) ? v.to_f.round(6) : v } } }
    families=CD::BLOCKS.select { |b| CD.smart_family(b) }
    assert_operator families.length,:>=,40
    families.each do |block|
      sheet=CD.resized_block(block,{}, {})
      assert_equal [block['w'].to_f,block['d'].to_f],[sheet['w'].to_f,sheet['d'].to_f],block['id']
      assert_equal norm.call(block['prims']),norm.call(sheet['prims']),block['id']
    end
  end
  # The card and the Adjust sheet draw the same casework: wardrobes keep their
  # sliding doors, pantries their cross, drawer modules their pull.
  def test_casework_cards_match_their_default_regeneration
    norm=lambda { |prims| prims.map { |p| p.map { |v| v.is_a?(Numeric) ? v.to_f.round(6) : v } } }
    CD::BLOCKS.select { |b| CD.smart_family(b)=='casework' }.each do |block|
      assert_equal norm.call(block['prims']),norm.call(CD.resized_block(block,{}, {})['prims']),block['id']
    end
    %w[wardrobe closet_run bookcase pantry base_cabinet].each do |base|
      spec=CD::CUSTOM_BASES[base]
      [spec['min'],spec['default'],spec['max']].each do |width|
        card=CD.custom_block(base,width)
        assert_equal norm.call(card['prims']),norm.call(CD.resized_block(card,{}, {})['prims']),"#{base} #{width}"
      end
    end
    wardrobe=CD.block_by_id('custom_wardrobe')['prims']
    assert_equal 2,wardrobe.count { |p| p[0]=='r' && p[4]==18 && p[-1]=='thin' },'two bypass door panels'
    pantry=CD.resized_block(CD.block_by_id('custom_pantry'),{'width'=>1800},{})['prims']
    assert_equal 8,pantry.count { |p| p[0]=='l' && p[1]!=p[3] && p[2]!=p[4] },'one four-armed cross per pantry bay'
  end
  # Stairs regenerate whole treads rather than stretching them: a longer
  # flight gains treads, a spiral stays round in a wider well, and a run too
  # short for the cut line is refused.
  def test_stairs_regenerate_whole_treads
    base=CD.block_by_id('stair_straight')
    nosings=lambda { |b| b['prims'].count { |p| p[0]=='l' && p[2]==p[4] && p[1]==0 } }
    longer=CD.resized_block(base,{'width'=>1200,'depth'=>5200},{})
    assert_equal [1200,5200],[longer['w'],longer['d']]
    assert_operator nosings.call(longer),:>,nosings.call(base)
    assert CD.definition_geometry_matches?(CD.definition_for(longer),longer)
    spiral=CD.resized_block(CD.block_by_id('stair_spiral'),{'width'=>2000,'depth'=>1800},{})
    assert_equal [2000,1800],[spiral['w'],spiral['d']]
    assert_equal 1,spiral['prims'].count { |p| p[0]=='c' && p[3]==880 },'the stair fits the narrower side'
    assert_raises(ArgumentError) { CD.resized_block(base,{'depth'=>1500},{}) }
    assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id('stair_spiral'),{'width'=>900,'depth'=>900},{}) }
    assert CD.definition_geometry_matches?(CD.definition_for(CD.resized_block(CD.block_by_id('stair_l'),{'width'=>3400},{})),CD.resized_block(CD.block_by_id('stair_l'),{'width'=>3400},{}))
    u=CD.block_by_id('stair_u')
    deeper=CD.resized_block(u,{'width'=>2600,'depth'=>3600},{})
    assert_equal [2600,3600],[deeper['w'],deeper['d']]
    assert_operator deeper['prims'].count { |p| p[-1]=='dashed' },:>,u['prims'].count { |p| p[-1]=='dashed' },'the return flight gains treads'
    assert CD.definition_geometry_matches?(CD.definition_for(deeper),deeper)
    assert_raises(ArgumentError) { CD.resized_block(u,{'width'=>1200},{}) }
    assert_raises(ArgumentError) { CD.resized_block(u,{'depth'=>2000},{}) }
  end
  # L, U and galley kitchens take the linear kitchen's options; corner bays
  # stay blind and each run is drawn at 600 mm depth.
  def test_shaped_kitchens_take_the_linear_kitchen_options
    %w[kitchen_l_3000 kitchen_u_3000 kitchen_galley_3000].each do |id|
      block=CD.block_by_id(id)
      assert_equal CD.configuration_schema(CD.block_by_id('kitchen_linear_3000')).map { |f| f['key'] },
                   CD.configuration_schema(block).map { |f| f['key'] },id
      moved=CD.resized_block(block,{'width'=>3600},{'sink'=>'left','fridge'=>'right','hob'=>'gas','wall'=>'off'})
      assert_equal 3600,moved['w'],id
      refute moved['prims'].any? { |p| p[-1]=='dashed' && p[0]=='r' },"#{id}: wall units hidden"
      assert CD.definition_geometry_matches?(CD.definition_for(moved),moved),id
    end
    assert_equal 3,CD.block_by_id('kitchen_u_3000')['set_items']['worktop_run']
    assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id('kitchen_galley_3000'),{'depth'=>1800},{}) }
  end

  # A linear garden bed re-spaces its plants along any length, and refuses a
  # spacing that would exceed the drawing budget rather than truncate it.
  def test_garden_bed_respaces_plants_along_its_length
    bed=CD.block_by_id('garden_bed_linear')
    assert_equal [4000,1000],[bed['w'],bed['d']]
    short=CD.resized_block(bed,{'width'=>2000},{'planting'=>'shrubs'})
    long=CD.resized_block(bed,{'width'=>8000},{'planting'=>'shrubs'})
    assert_operator long['prims'].length,:>,short['prims'].length
    %w[mixed shrubs hedge grasses].product(%w[kerb raised none]).each do |planting,edging|
      drawn=CD.resized_block(bed,{},{'planting'=>planting,'edging'=>edging})
      assert CD.definition_geometry_matches?(CD.definition_for(drawn),drawn),"#{planting} #{edging}"
    end
    assert_raises(ArgumentError) { CD.resized_block(bed,{'width'=>20000},{'spacing'=>300}) }
    assert_raises(ArgumentError) { CD.resized_block(bed,{'depth'=>150},{}) }
  end

  # Redrawn symbols add their repeated parts instead of stretching them.
  def test_redrawn_symbols_add_parts_when_resized
    lockers=CD.block_by_id('lockers')
    doors=lambda { |b| b['prims'].count { |p| p[0]=='rr' && p[-1]=='thin' } }
    assert_equal 4,doors.call(lockers)
    assert_equal 6,doors.call(CD.resized_block(lockers,{'width'=>1800},{}))
    ramp=CD.block_by_id('ramp')
    arrows=lambda { |b| b['prims'].count { |p| p[0]=='c' } }
    assert_equal 1,arrows.call(ramp)
    assert_equal 2,arrows.call(CD.resized_block(ramp,{'depth'=>14000},{}))
    bar=CD.resized_block(CD.block_by_id('bar_counter_4'),{'width'=>3000},{})
    assert_equal 5,bar['set_items']['bar_stool']
    CD::REDRAWN_SYMBOLS.each do |id|
      block=CD.block_by_id(id)
      sheet=CD.resized_block(block,{'width'=>block['w']*1.25},{})
      assert CD.definition_geometry_matches?(CD.definition_for(sheet),sheet),id
    end
  end

  # A wall is drawn to any length and thickness with its build-up and open
  # or closed ends; doors and windows are separate blocks.
  def test_walls_draw_their_construction_and_ends
    wall=CD.block_by_id('wall')
    assert_equal [3000,200],[wall['w'],wall['d']]
    assert_equal %w[construction ends],CD.configuration_schema(wall).map { |f| f['key'] }-%w[detail drawing_scale clearance clearance_size]
    longer=CD.resized_block(wall,{'width'=>4500,'depth'=>150},{})
    assert_equal [4500,150],[longer['w'],longer['d']]
    assert CD.definition_geometry_matches?(CD.definition_for(longer),longer)
    open=CD.resized_block(wall,{},{'ends'=>'none','construction'=>'outline'})
    assert_equal 2,open['prims'].length,'two faces and no end caps'
    studs=CD.resized_block(wall,{'width'=>3000,'depth'=>100},{'construction'=>'stud'})
    assert_equal 5,studs['prims'].count { |p| p[0]=='r' }
    assert_raises(ArgumentError) { CD.resized_block(wall,{},{'construction'=>'cavity'}) }
    assert_raises(ArgumentError) { CD.resized_block(wall,{},{'opening'=>'door'}) }
    assert_equal [100,150,200],CD.standard_sizes(wall).map { |s| s['dimensions']['depth'].round }
  end

  # The two bathroom layouts keep their fittings in place at any size, with
  # the door in the front wall; a door swing that reaches a fitting is
  # refused.
  def test_saved_beds_retain_editable_mattress_dimensions_with_optional_nightstands
    %w[left right none].each do |side|
      bed = CD.resized_block(CD.block_by_id('bed_queen'), {}, {'nightstands'=>side})
      saved = JSON.parse(JSON.generate(CD.persistable_block(bed)))
      assert_equal bed['bed_x'], saved['bed_x']
      saved.delete('bed_x') # Earlier presets stored only the nightstand count and options.
      resized = CD.resized_block(saved, {'bed_width'=>1750})
      assert_equal 1750, resized['sleep_w']
      assert_equal side, resized['configuration']['nightstands']
    end
  end

  def test_linear_bath_accepts_a_clear_wall_basin_and_caps_the_shower_tray
    source = CD.block_by_id('bath_linear_3000')
    assert CD.resized_block(source, {}, {'basin'=>'wall'})
    [3000,3300].each do |width|
      room = CD.resized_block(source, {'width'=>width}, {})
      assert room['prims'].any? { |p| p[0]=='r' && p[3]==1000 && p[4]==900 }
    end
  end

  def test_simple_bathroom_retains_its_closed_perimeter
    room = CD.resized_block(CD.block_by_id('bath_linear_3000'), {}, {'door'=>'none', 'detail'=>'simple'})
    assert room['prims'].any? { |p| p[0,5]==['r',0,0,3000,1500] }
  end

  def test_oven_towers_and_pantries_have_distinct_placed_geometry
    %w[kitchen_l_3000 kitchen_u_3000 kitchen_galley_3000].each do |id|
      kitchen = CD.block_by_id(id)
      oven = CD.resized_block(kitchen, {}, {'tall'=>'oven'})
      pantry = CD.resized_block(kitchen, {}, {'tall'=>'pantry'})
      assert_equal 1, oven['set_items']['oven_tower']
      assert_equal 1, pantry['set_items']['pantry']
      refute_equal CD.segment_set(oven['prims']), CD.segment_set(pantry['prims']), id
      [oven, pantry].each { |b| assert CD.definition_geometry_matches?(CD.definition_for(b), b) }
    end
  end

  def test_end_chairs_have_pullout_clearance_at_both_ends
    table = CD.resized_block(CD.block_by_id('dining_4'), {}, {'ends'=>'on', 'clearance'=>'chair', 'clearance_size'=>900})
    xs = CD.clearance_coords(table).flat_map { |x1, _, x2, _| [x1, x2] }
    assert_equal [-900, table['w']+900], xs.minmax
  end

  def test_automatic_bays_fit_a_sink_in_a_650_mm_cabinet
    cabinet = CD.custom_block('base_cabinet', 650)
    automatic = CD.resized_block(cabinet, {}, {'sink'=>'left', 'bays'=>0})
    one_bay = CD.resized_block(cabinet, {}, {'sink'=>'left', 'bays'=>1})
    assert_equal one_bay['prims'], automatic['prims']
  end

  def test_bathroom_layouts_keep_their_fittings_and_door
    linear=CD.block_by_id('bath_linear_3000')
    square=CD.block_by_id('bath_square_2000')
    assert_equal [[3000,1500],[2000,2000]],[[linear['w'],linear['d']],[square['w'],square['d']]]
    assert_equal({'basin'=>1,'toilet'=>1,'shower'=>1,'door'=>1},square['set_items'])
    %w[wc basin door hinge door_width].each { |k| assert_includes CD.configuration_schema(square).map { |f| f['key'] },k }
    # 2 x 2: the door's swing is in the front-right corner, hinged on the WC side.
    arc=square['prims'].find { |p| p[0]=='a' }
    assert_operator arc[1],:>,1000,'door on the right'
    assert_equal [0,90],[arc[4],arc[5]],'hinged on its left, towards the WC'
    no_door=CD.resized_block(square,{},{'door'=>'none'})
    refute no_door['prims'].any? { |p| p[0]=='a' }
    refute no_door['set_items'].key?('door')
    bigger=CD.resized_block(square,{'width'=>2200,'depth'=>2200},{'wc'=>'wall','basin'=>'wall'})
    assert CD.definition_geometry_matches?(CD.definition_for(bigger),bigger)
    error=assert_raises(ArgumentError) { CD.resized_block(linear,{},{'door'=>'right'}) }
    assert_match(/swing reaches the shower/,error.message)
    assert CD.resized_block(linear,{'depth'=>1750},{'door'=>'right'})
    assert_raises(ArgumentError) { CD.resized_block(linear,{'width'=>2000},{}) }
    # A room standing the other way keeps the same row, along its long wall.
    tall=CD.resized_block(linear,{'width'=>1500,'depth'=>2700},{})
    assert_equal [1500,2700],[tall['w'],tall['d']]
    assert CD.definition_geometry_matches?(CD.definition_for(tall),tall)
    assert CD.resized_block(linear,{'width'=>2700,'depth'=>1500},{})
    assert CD.resized_block(linear,{'width'=>2300,'depth'=>1600},{'basin'=>'wall'})
    %w[1800x1800 1700x2000 2400x2000 2600x2600].each do |size|
      sw,sd=size.split('x').map(&:to_i)
      assert CD.resized_block(square,{'width'=>sw,'depth'=>sd},{}),size
    end
  end

  # The shallow wardrobe (a 35 cm frame behind sliding doors, 44 cm overall)
  # regenerates its bays like the other wardrobes and offers 44 cm sizes.
  def test_shallow_wardrobe_keeps_its_depth_presets
    shallow=CD.block_by_id('wardrobe_shallow_2000')
    assert_equal [2000,440],[shallow['w'],shallow['d']]
    assert_equal 'casework',CD.smart_family(shallow)
    assert_equal [[1000,440],[1500,440],[2000,440],[2500,440]],CD.standard_sizes(shallow).map { |s| s['dimensions'].values_at('width','depth') }
    wider=CD.resized_block(shallow,{'width'=>2500},{})
    assert_equal [2500,440],[wider['w'],wider['d']]
    assert_equal 440.0,CD.resized_block(CD.block_by_id('custom_wardrobe'),{'width'=>2000,'depth'=>440},{})['d']
  end

  # The pool equipment pad spaces its pumps, filter, heater and chlorinator
  # across any pad large enough, joined by dashed pipes.
  def test_pool_equipment_pad_lays_out_its_units
    pad=CD.block_by_id('pool_equipment_pad')
    assert_equal [3400,1200],[pad['w'],pad['d']]
    assert_equal({'pool_pump'=>1,'filter'=>1,'heater'=>1,'chlorinator'=>1},pad['set_items'])
    twin=CD.resized_block(pad,{},{'pumps'=>2,'heater'=>'gas','filter'=>'cartridge'})
    assert_equal 2,twin['set_items']['pool_pump']
    assert twin['prims'].count { |p| p[-1]=='dashed' } > pad['prims'].count { |p| p[-1]=='dashed' },'a manifold joins the pumps'
    assert CD.definition_geometry_matches?(CD.definition_for(twin),twin)
    compact=CD.resized_block(pad,{'width'=>1800,'depth'=>800},{'heater'=>'none','chlorinator'=>'none'})
    assert_equal({'pool_pump'=>1,'filter'=>1},compact['set_items'])
    error=assert_raises(ArgumentError) { CD.resized_block(pad,{'width'=>1800,'depth'=>800},{}) }
    assert_match(/at least 3350 × 800 mm/,error.message)
    assert_equal ['Compact','With salt','Full','Twin pump'],CD.standard_sizes(pad).map { |s| s['label'] }
  end

  # Sliding windows and doors offer XO, XOX and OXXO: fixed panels on the
  # outer track, sliding ones on the inner, an arrow beside each slider.
  def test_sliding_panel_types
    panels=lambda { |b| b['prims'].count { |p| p[0]=='r' && p[3]>100 && p[4]==b['d']*0.24 } }
    arrows=lambda { |b| b['prims'].count { |p| p[0]=='l' && p[2]==p[4] && p[2]==b['d']*0.9 } }
    base=CD.block_by_id('window_slider')
    { '2'=>[2,1], '3'=>[3,2], '4'=>[4,2] }.each do |count,(expected,sliders)|
      b=CD.resized_block(base,{'width'=>3000},{'panels'=>count})
      assert_equal expected,panels.call(b),"#{count} panels"
      assert_equal sliders,arrows.call(b),"#{count}: one arrow per sliding panel"
      assert CD.definition_geometry_matches?(CD.definition_for(b),b)
    end
    door=CD.custom_block_options(CD.custom_block('sliding_door',2400),'panels'=>'4')
    assert_equal 4,panels.call(door),'the sliding door card takes the same types'
    assert_raises(ArgumentError) { CD.resized_block(base,{'width'=>1000},{'panels'=>'4'}) }
  end
  # Linear kitchens place the fridge and tall unit at the ends, keep the
  # sink and hob apart with a dishwasher beside the sink, and list what the
  # run contains.
  def test_linear_kitchens_follow_their_options
    base=CD.block_by_id('kitchen_linear_3000')
    # The fridge column is found by its door handle, 225 mm in from its side.
    fridge=lambda { |b| b['prims'].find { |p| p[0]=='rr' && p[3]==150 && p[4]==20 }[1]-225 }
    left=CD.resized_block(base,{}, {})
    assert_equal 0.0,fridge.call(left).to_f
    right=CD.resized_block(base,{'width'=>3600},{'fridge'=>'right','tall'=>'oven','dishwasher'=>'off'})
    assert_equal 3000.0,fridge.call(right).to_f
    assert_equal 4,right['prims'].count { |p| p[0]=='l' && p[1]<600 && p[3]<600 && p[-1]=='normal' && p[1]!=p[3] },'the oven tower keeps its cross at the other end'
    assert_equal({'worktop_run'=>1,'sink'=>1,'fridge'=>1,'hob'=>1,'tall_unit'=>1},right['set_items'])
    bare=CD.resized_block(base,{}, {'wall'=>'off','hob'=>'none','fridge'=>'none'})
    assert_empty bare['prims'].select { |p| p[-1]=='dashed' && p[0]=='r' },'no wall units when hidden'
    assert_raises(ArgumentError) { CD.resized_block(base,{'width'=>1400},{}) }
    assert CD.definition_geometry_matches?(CD.definition_for(right),right)
  end
  # Banquet tables regenerate as banquet sets; a 72-inch round takes twelve.
  def test_banquet_sets_seat_to_event_standards
    twelve=CD.resized_block(CD.block_by_id('banquet_round_10'),{}, {'seats'=>12})
    assert_equal 'Banquet Set - 12 Seats',twelve['name']
    assert_equal 12,twelve['set_items']['seats']
    assert CD.resized_block(CD.block_by_id('banquet_round_8'),{}, {'seats'=>10})
    pool=CD.resized_block(CD.block_by_id('pool_rect'),{'width'=>10000,'depth'=>5000},{})
    assert_equal [10000,5000],[pool['w'],pool['d']]
    assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id('pool_plunge'),{'width'=>1500,'depth'=>1500},{}) }
  end
  def test_seat_counts_are_real_geometry_and_arms_keep_fixed_width
    block=CD.block_by_id('sofa_3')
    [2,4,6].each do |count|
      result=CD.resized_block(block,{'width'=>count*600+250,'depth'=>1000},{'seats'=>count})
      assert_equal count,result['prims'].count { |p| p[0]=='rr' && p[-1]=='normal' }, 'seat cushions'
      assert_equal count,result['prims'].count { |p| p[0]=='rr' && p[-1]=='thin' }, 'back cushions'
      arm=CD.sofa_arm(result['w'])
      assert_operator arm,:<=,200
      assert_includes result['prims'],['l',arm,0,arm,1000,'normal']
      assert_includes result['prims'],['l',result['w']-arm,1000,result['w']-arm,0,'normal']
      assert CD.definition_geometry_matches?(CD.definition_for(result),result)
    end
    assert_raises(ArgumentError) { CD.resized_block(block,{}, {'seats'=>2.5}) }
    assert_raises(ArgumentError) { CD.resized_block(block,{}, {'seats'=>8}) }
  end
  def test_sofa_arms_cushions_and_back_are_real_geometry
    block=CD.block_by_id('sofa_3')
    config=CD.configuration_for(block)
    assert_equal({'arms'=>'standard','cushions'=>'split','back'=>'loose'},config.select { |k,_| %w[arms cushions back].include?(k) })
    keys=CD.configuration_schema(block).map { |f| f['key'] }
    assert_equal %w[seats arms cushions back],keys.first(4)
    refute_includes CD.configuration_schema(CD.block_by_id('armchair')).map { |f| f['key'] },'cushions'
    widths={}
    %w[slim standard rolled].each do |arms|
      result=CD.resized_block(block,{},{'arms'=>arms})
      arm=CD.sofa_arm(2100,arms)
      widths[arms]=arm
      assert_includes result['prims'],['l',arm,0,arm,900,'normal'],arms
      assert CD.definition_geometry_matches?(CD.definition_for(result),result),arms
    end
    assert_operator widths['slim'],:<,widths['standard']
    assert_operator widths['standard'],:<,widths['rolled']
    armless=CD.resized_block(block,{},{'arms'=>'none'})
    assert_equal 4,armless['prims'].count { |p| p[0]=='a' },'armless frame rounds all four corners'
    bench=CD.resized_block(block,{},{'cushions'=>'bench'})
    assert_equal 1,bench['prims'].count { |p| p[0]=='rr' && p[-1]=='normal' },'one bench cushion'
    assert_equal 3,bench['prims'].count { |p| p[0]=='rr' && p[-1]=='thin' },'back cushions stay per seat'
    tight=CD.resized_block(block,{},{'back'=>'tight'})
    assert_equal 0,tight['prims'].count { |p| p[0]=='rr' && p[-1]=='thin' },'a tight back has no loose cushions'
    assert_equal 3,tight['prims'].count { |p| p[0]=='rr' && p[-1]=='normal' }
    # Wider arms need more width for the same seats; armless needs the least.
    assert_raises(ArgumentError) { CD.resized_block(block,{'width'=>1600},{'seats'=>4,'arms'=>'rolled'}) }
    assert CD.resized_block(block,{'width'=>1400},{'seats'=>4,'arms'=>'none'})
    error=assert_raises(ArgumentError) { CD.resized_block(block,{'width'=>1000},{'seats'=>3}) }
    assert_match(/plus the arms/,error.message)
    assert_raises(ArgumentError) { CD.resized_block(block,{},{'arms'=>'curly'}) }
  end

  def test_detail_roundtrip_is_lossless_and_preserves_configuration_after_save
    %w[bed_queen dresser sofa_3 toilet rug_rect living_set_family].each do |id|
      block=CD.resized_block(CD.block_by_id(id),{})
      simple=CD.resized_block(block,{}, {'detail'=>'simple'})
      assert_operator simple['prims'].length,:<=,block['prims'].length,id
      saved=JSON.parse(JSON.generate(CD.persistable_block(simple)))
      restored=CD.resized_block(saved,{}, {'detail'=>'detailed'})
      assert_equal CD.geometry_key(block),CD.geometry_key(restored),id
      assert CD.definition_geometry_matches?(CD.definition_for(simple),simple),id
    end
  end
  def test_changes_while_simple_do_not_restore_stale_geometry
    block=CD.resized_block(CD.block_by_id('dresser'),{}, {'detail'=>'simple'})
    wide=CD.resized_block(block,{'width'=>2400},{'bays'=>4})
    restored=CD.resized_block(wide,{}, {'detail'=>'detailed'})
    assert_equal 2400,restored['w']
    assert_equal 3,restored['prims'].count { |p| p[0]=='l' && p[1]==p[3] && p[2]==25 && p[-1]=='thin' }
  end
  def test_arrangement_spacing_moves_whole_objects_and_is_repeatable
    CD::LAYOUT_PLANS.each_key do |id|
      base=CD.block_by_id(id)
      result=CD.resized_block(base,{}, {'spacing'=>400})
      again=CD.resized_block(result,{}, {'spacing'=>400})
      assert_equal CD.geometry_key(result),CD.geometry_key(again),id
      assert_equal base['set_items'],result['set_items'],id
      assert CD.validate_block!(result),id
      assert CD.definition_geometry_matches?(CD.definition_for(result),result),id
      original=CD.smart_layout(id,base['w'],base['d'],0)[3]
      assert_equal original,result['component_dimensions'],id
    end
  end
  def test_rug_is_clipped_only_beneath_the_furniture
    assert_equal [[0,5,3.0,5.0],[7.0,5.0,10,5]],CD.clip_rug_segment([0,5,10,5],[[3,0,7,10]])
    assert_equal [[0,12,10,12]],CD.clip_rug_segment([0,12,10,12],[[3,0,7,10]])
    assert_equal [],CD.clip_rug_segment([4,5,6,5],[[3,0,7,10]])
  end
  def test_configuration_requests_are_unit_aware_and_preview_only
    Sketchup.active_model=Sketchup::Test::Model.new(length_unit: 3)
    result=CD.dimension_request({'id'=>'living_set_family','configuration'=>{'spacing'=>'40'}})
    assert_equal 400,result['configuration']['spacing']
    assert_empty Sketchup.active_model.operations
    assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id('dresser'),{}, {'layout'=>'<script>'}) }
    assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id('dresser'),{}, {'unknown'=>1}) }
  end
  def test_native_baseline_rejects_manual_edits_and_changed_metadata
    block=CD.resized_block(CD.block_by_id('dresser'),{}, {'bays'=>3})
    definition=CD.definition_for(block)
    assert CD.definition_geometry_matches?(definition,block)
    changed=JSON.parse(JSON.generate(block))
    changed['configuration']['bays']=4
    refute CD.definition_geometry_matches?(definition,changed)
    definition.entities.add_line(CD.pt(0,0),CD.pt(50,71))
    refute CD.definition_geometry_matches?(definition,block)
    refute_equal definition,CD.definition_for(block)
  end

end
