require_relative 'test_helper'

# Family options added with the drafting standard: sectionals, beds, dining
# tables, width-generated openings and base-cabinet runs.
class OptionsTest < Minitest::Test
  CD = Demchenko::CadDrawer

  def setup
    Sketchup.reset_runtime!
    Sketchup.active_model = Sketchup::Test::Model.new
  end

  def keys(id)
    CD.configuration_schema(CD.block_by_id(id)).map { |field| field['key'] }
  end

  def native_ok(block)
    assert CD.definition_geometry_matches?(CD.definition_for(block), block), block['id']
  end

  def test_sectionals_offer_side_arms_cushions_and_back
    assert_equal %w[seats chaise arms cushions back], keys('sofa_l').first(5)
    refute_includes keys('sectional_u'), 'chaise'
    assert_equal 'right', CD.configuration_for(CD.block_by_id('sectional_right'))['chaise']
    left = CD.resized_block(CD.block_by_id('sofa_l'), {}, {})
    right = CD.resized_block(CD.block_by_id('sofa_l'), {}, { 'chaise' => 'right' })
    assert_equal 'Sectional — Right Chaise', right['name']
    assert_equal CD.mirror_prims_x(left['prims'], left['w']), right['prims'], 'the chaise side mirrors the drawing'
    rolled = CD.resized_block(CD.block_by_id('sofa_l'), {}, { 'arms' => 'rolled', 'back' => 'tight', 'cushions' => 'bench' })
    assert_includes rolled['prims'], ['l', 220.0, 0, 220.0, 2400, 'normal'], 'rolled arms are 220 mm'
    assert_equal 2, rolled['prims'].count { |p| p[0] == 'rr' && p[-1] == 'normal' }, 'chaise cushion plus one bench cushion'
    assert_equal 0, rolled['prims'].count { |p| p[0] == 'rr' && p[-1] == 'thin' }, 'a tight back has no loose cushions'
    native_ok(rolled)
    assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id('sofa_l'), { 'width' => 1700 }, { 'seats' => 3, 'arms' => 'rolled' }) }
  end

  # The one Bed card takes the name of the size it is set to.
  def test_bed_card_is_named_after_its_type
    bed=CD.block_by_id('bed_queen')
    {[1500,2000]=>'King Bed',[1830,2130]=>'Cal King Bed',[965,2030]=>'US Twin XL Bed',[900,2000]=>'EU Single Bed',[1600,2100]=>'Bed 1600 x 2100'}.each do |(w,d),name|
      sized=CD.resized_block(bed,{'bed_width'=>w,'bed_length'=>d},{})
      assert_equal "#{name} + Nightstands",sized['name']
    end
  end

  def test_beds_offer_headboard_pillows_and_nightstands
    assert_equal %w[headboard pillows nightstands], keys('bed_queen') & %w[headboard pillows nightstands]
    bed = CD.block_by_id('bed_queen')
    padded = CD.resized_block(bed, {}, { 'headboard' => 'upholstered', 'pillows' => '3' })
    assert_operator padded['prims'].count { |p| p[0] == 'l' && p[1] == p[3] && p[-1] == 'thin' }, :>=, 8, 'channel seams'
    assert_equal 3, padded['prims'].count { |p| p[0] == 'rr' && p[4] == 400.0 && p[1] > padded['bed_x'] && p[1] < padded['bed_x'] + padded['sleep_w'] }, 'three pillows'
    none = CD.resized_block(bed, {}, { 'headboard' => 'none', 'nightstands' => 'none' })
    assert_equal [1530, 2030], [none['w'], none['d']], 'no nightstands: the bed is the footprint'
    assert_equal 0, none['nightstand_count']
    assert_equal 'US Queen Bed', none['name']
    assert_equal 0, none['set_items']['nightstand']
    assert_equal 0.0, none['bed_x']
    left = CD.resized_block(bed, {}, { 'nightstands' => 'left' })
    assert_equal 1530 + 450 + 100, left['w']
    assert_equal 'US Queen Bed + Nightstand', left['name']
    assert_equal 550, left['bed_x']
    right = CD.resized_block(bed, {}, { 'nightstands' => 'right' })
    assert_equal 0.0, right['bed_x']
    assert_equal CD.edit_dimensions(bed), CD.edit_dimensions(none), 'nightstand sizes are kept for later'
    [padded, none, left].each { |b| native_ok(b) }
    error = assert_raises(ArgumentError) { CD.resized_block(bed, { 'bed_width' => 650 }, { 'pillows' => '3' }) }
    assert_match(/3 pillows need/, error.message)
  end

  def test_dining_sets_offer_shape_and_end_chairs
    assert_includes keys('dining_6'), 'shape'
    assert_equal 'round', CD.configuration_for(CD.block_by_id('dining_round'))['shape']
    base = CD.block_by_id('dining_6')
    oval = CD.resized_block(base, { 'width' => 2200, 'depth' => 1000 }, { 'shape' => 'oval', 'ends' => 'on', 'seats' => 8 })
    assert oval['prims'].any? { |p| p[0] == 'a' }, 'an oval table has rounded ends'
    backs = oval['prims'].count { |p| p[0] == 'rr' && p[-1] == 'normal' && [[420.0, 84.0], [84.0, 420.0]].include?([p[3].round(3), p[4].round(3)]) }
    assert_equal 8, backs, 'eight complete chairs'
    assert_equal 2, oval['prims'].count { |p| p[0] == 'rr' && p[3].round(3) == 84.0 }, 'two end chairs face the table'
    assert_equal 8, oval['set_items']['seats']
    native_ok(oval)
    round = CD.resized_block(base, { 'width' => 1300, 'depth' => 1300 }, { 'shape' => 'round', 'seats' => 6 })
    assert round['prims'].any? { |p| p[0] == 'c' && p[3] == 650 }, 'an equal width and depth is a circular table'
    oval_round = CD.resized_block(base, { 'width' => 1600, 'depth' => 1200 }, { 'shape' => 'round', 'seats' => 6 })
    assert oval_round['prims'].any? { |p| p[0] == 'e' }, 'unequal sides make the round table elliptical'
    assert_raises(ArgumentError) { CD.resized_block(base, { 'width' => 1200, 'depth' => 900 }, { 'shape' => 'oval', 'seats' => 8 }) }
  end

  def test_width_generated_openings_honour_drawing_options
    door = CD.custom_block('door', 900)
    simple = CD.custom_block_options(door, '{"detail":"simple"}')
    assert_equal 'simple', simple['configuration']['detail']
    assert_operator simple['prims'].length, :<, door['prims'].length, 'Simple drops the thin handle prongs'
    guided = CD.custom_block_options(door, { 'clearance' => 'swing' })
    assert_operator CD.clearance_coords(guided).length, :>, 20, 'swing guides follow the door arc'
    assert_same door, CD.custom_block_options(door, {}), 'no options leave the generated block untouched'

    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script; true }
    CD.instance_variable_set(:@dialog, dialog)
    CD.push_custom_preview('custom_door', 800, '{"detail":"simple"}')
    assert_includes scripts.last, '"detail":"simple"', 'previews carry the options'
    tool = CD.place_request({ 'id' => 'custom_door', 'width' => 800, 'configuration' => { 'detail' => 'simple' } })
    assert_equal 'simple', tool.instance_variable_get(:@block)['configuration']['detail'], 'placement uses them'
  ensure
    CD.instance_variable_set(:@dialog, nil)
  end

  def test_opening_frames_default_to_100_mm_and_are_adjustable
    door = CD.custom_block('door', 900)
    field = CD.configuration_schema(door).find { |f| f['key'] == 'frame' }
    refute_nil field, 'custom doors offer a frame width'
    assert_equal 'length', field['type']
    assert_equal 40.0, CD.configuration_for(door)['frame']
    assert_equal 100.0, CD.configuration_for(door)['frame_depth']
    assert CD.configuration_schema(door).any? { |f| f['key'] == 'frame_depth' }, 'and a frame depth'

    framed = CD.custom_block_options(door, { 'frame' => '60' })
    assert_equal 60.0, framed['frame']
    assert_equal 60.0, framed['configuration']['frame']
    assert_equal 900 - 120, framed['prims'].find { |p| p[0] == 'a' }[3], 'the leaf fills the opening between frames'
    assert_equal 100 + 780, framed['d']
    deep = CD.custom_block_options(door, { 'frame_depth' => '150' })
    assert_equal 150.0, deep['frame_depth']
    assert_equal 150 + 820, deep['d'], 'the swing starts at the deeper frame face'
    assert_includes deep['prims'].map { |p| p[0...-1] }, ['r', 0, 0, 40, 150]
    assert_raises(ArgumentError) { CD.custom_block_options(door, { 'frame_depth' => '20' }) }
    error = assert_raises(ArgumentError) { CD.custom_block_options(CD.custom_block('door', 500), { 'frame' => '200' }) }
    assert_match(/per leaf/, error.message, 'a frame that leaves too little leaf is explained')
    assert_raises(ArgumentError) { CD.custom_block_options(door, { 'frame' => '400' }) }
    assert_raises(ArgumentError) { CD.custom_block_options(door, { 'frame' => '5' }) }

    %w[door_double window sliding_door pocket_door].each do |base|
      block = CD.custom_block(base, CD::CUSTOM_BASES[base]['default'])
      assert CD.configuration_schema(block).any? { |f| f['key'] == 'frame' }, base
      wide = CD.custom_block_options(block, { 'frame' => '150' })
      frame = wide['prims'].find { |p| p[0] == 'r' && p[1] == 0 && p[2] == 0 && p[3] < wide['w'] }
      assert_equal 150, frame[3], "#{base}: frame rectangle follows the option" unless base == 'window'
      assert_includes wide['prims'].map { |p| p[0...-1] }, ['l', 150, 0, 150, wide['d']], base if base == 'window'
    end
    pocket = CD.custom_block_options(CD.custom_block('pocket_door', 900), { 'frame' => '150' })
    assert_equal 900, pocket['clear_w'], 'a pocket door keeps its clear opening'
    assert_equal 2100, pocket['w']
    slider = CD.custom_block_options(CD.custom_block('sliding_door', 2400), { 'frame_depth' => '140' })
    assert_equal 140, slider['d'], 'a sliding door is as deep as its frame'
    resized = CD.resized_block(CD.block_by_id('door_900'), { 'width' => 900, 'depth' => 1000 })
    assert_equal 1000 - 820, resized['configuration']['frame_depth'], 'a door depth sets its frame depth'

    refute CD.configuration_schema(CD.block_by_id('door_pivot')).any? { |f| f['key'] == 'frame' }
    sofa = CD.block_by_id('sofa_3')
    refute CD.configuration_schema(sofa).any? { |f| f['key'] == 'frame' }
  end

  def test_base_cabinet_runs_offer_sink_and_hob
    assert_equal %w[bays sink hob], keys('custom_base_cabinet').first(3)
    refute_includes keys('custom_base_cabinet'), 'layout'
    assert_includes keys('custom_wardrobe'), 'layout'
    run = CD.custom_block('base_cabinet', 2400)
    plain = CD.resized_block(run, {}, {})
    assert_equal 3, plain['prims'].count { |p| p[-1] == 'dashed' }, 'hidden module joints'
    gas = CD.resized_block(run, {}, { 'sink' => 'left', 'hob' => 'gas' })
    assert_equal 8, gas['prims'].count { |p| p[0] == 'c' && p[3] > 30 }, 'four burners with rings'
    sink = gas['prims'].find { |p| p[0] == 'rr' && p[-1] == 'normal' }
    assert_operator sink[1], :<, 600, 'the sink is in the left bay'
    burners = gas['prims'].select { |p| p[0] == 'c' && p[3] > 30 }
    assert burners.all? { |p| p[1] > 1800 }, 'the hob takes the bay farthest from the sink'
    induction = CD.resized_block(run, {}, { 'sink' => 'right', 'hob' => 'induction' })
    assert induction['prims'].select { |p| p[0] == 'c' && p[3] > 30 }.all? { |p| p[-1] == 'thin' }, 'induction zones are thin'
    [plain, gas, induction].each { |b| native_ok(b) }
    assert_raises(ArgumentError) { CD.resized_block(run, { 'width' => 600 }, { 'sink' => 'left', 'hob' => 'gas' }) }
  end
end
