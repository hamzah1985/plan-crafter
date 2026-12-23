require_relative 'test_helper'

class DimensionsTest < Minitest::Test
  CD = Demchenko::CadDrawer
  def setup
    Sketchup.reset_runtime!
  end

  def test_inch_fields_round_trip_at_table_and_frame_limits
    Sketchup.active_model = Sketchup::Test::Model.new
    Sketchup.active_model.options["UnitsOptions"]["LengthUnit"] = 0
    [600, 300].each do |mm|
      assert_equal mm, CD.parse_display_length(format('%.15g', mm / 25.4))
    end
  end

  def test_window_edit_exposes_parametric_jambs_without_a_proportions_lock
    window = CD.block_by_id('window_1200')
    refute CD.proportional_resize?(window)
    assert_equal 'parametric', CD.dialog_block(window)['resizeMode']
  end

  def test_crib_preserves_native_primitives_through_clearance_and_gap_edits
    crib = CD.block_by_id('crib')
    preview = CD.resized_block(crib, {}, {'clearance'=>'walk'})
    assert_equal crib['prims'], preview['prims']
    closed = CD.resized_block(preview, {'gap'=>0})
    assert_equal crib['prims'].map(&:first), closed['prims'].map(&:first)
    opened = CD.resized_block(closed, {'gap'=>CD.edit_dimensions(crib)['gap']})
    assert_equal crib['prims'], opened['prims']
  end

  def test_every_catalog_block_can_change_both_axes_without_mutating_catalog
    CD::BLOCKS.each do |card|
      block = card['custom'] ? CD.custom_block(card['id'].sub('custom_', ''), CD::CUSTOM_BASES[card['id'].sub('custom_', '')]['default']) : card
      before = JSON.generate(block)
      dims = CD.edit_dimensions(block)
      changes = {}
      dims.each { |key, value| changes[key] = value * (key == 'depth' || key == 'bed_length' ? 1.2 : 1.1) }
      resized = CD.resized_block(block, changes)
      assert_equal changes, CD.edit_dimensions(resized), card['id']
      assert_equal before, JSON.generate(block), card['id']
      refute_equal CD.geometry_key(block), CD.geometry_key(resized), card['id']
      assert CD.validate_block!(resized)
      assert_equal CD.expanded_coords_and_styles(resized)[0], CD.dialog_block(resized)['segments']
    end
  end

  def test_bed_changes_keep_nightstands_independent
    block = CD.block_by_id('bed_queen')
    resized = CD.resized_block(block, {'bed_width'=>1800, 'bed_length'=>2100, 'nightstand_width'=>550, 'nightstand_depth'=>500, 'gap'=>120})
    assert_equal 3140, resized['w']
    assert_equal 2100, resized['d']
    segments = CD.segment_coords_for(resized)
    left = segments.select { |s| s[0] < 550.001 && s[2] < 550.001 }
    xs = left.flat_map { |s| [s[0],s[2]] }; ys = left.flat_map { |s| [s[1],s[3]] }
    assert_in_delta 550, xs.max-xs.min, 0.01
    assert_in_delta 500, ys.max-ys.min, 0.01
    assert_in_delta 2100, ys.max, 0.01
    again = CD.resized_block(resized, {'bed_width'=>2000})
    assert_equal 550, again['nightstand_width']
    assert_equal 500, again['nightstand_depth']
    assert_equal 3340, again['w']
  end

  def test_rejects_invalid_dimensions
    block = CD.block_by_id('chair')
    [-1, 0, Float::NAN, Float::INFINITY, 1_000_001, 'oops'].each do |value|
      assert_raises(ArgumentError) { CD.resized_block(block, {'width'=>value}) }
    end
    assert_raises(ArgumentError) { CD.resized_block(block, {'missing'=>5}) }
  end

  def test_saved_metadata_keeps_independent_sizes
    block = CD.resized_block(CD.block_by_id('bed_queen'), {'nightstand_width'=>700,'nightstand_depth'=>800,'gap'=>150})
    stored = JSON.parse(JSON.generate(CD.persistable_block(block)))
    assert_equal CD.edit_dimensions(block), CD.edit_dimensions(stored)
  end
  def test_bare_inputs_follow_model_units_without_changing_physical_size
    {2=>[1200,650],3=>[120,65],4=>[1.2,0.65],0=>[1200.0/25.4,650.0/25.4],1=>[1200.0/304.8,650.0/304.8]}.each do |unit, dims|
      Sketchup.active_model = Sketchup::Test::Model.new(length_unit: unit)
      block = CD.dimension_request({'id'=>'chair','dimensions'=>{'width'=>dims[0].to_s,'depth'=>dims[1].to_s}})
      assert_in_delta 1200, block['w'], 0.00001
      assert_in_delta 650, block['d'], 0.00001
    end
  end

  def test_selected_update_preserves_instance_transform_tag_and_other_copies
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    definition = CD.definition_for(CD.block_by_id('chair'))
    tr = Geom::Transformation.new
    target = model.active_entities.add_instance(definition, tr)
    other = model.active_entities.add_instance(definition, tr)
    target.layer = 'User tag'
    target.define_singleton_method(:definition=) { |value| @definition = value }
    target.define_singleton_method(:valid?) { true }
    target.define_singleton_method(:locked?) { false }
    selected = [target]
    model.define_singleton_method(:selection) { selected }
    CD.load_edit_selection
    model.operations.clear
    CD.dimension_callback({'id'=>'chair','selected'=>true,'dimensions'=>{'width'=>'800','depth'=>'600'}}, 'update')
    refute_same definition, target.definition
    assert_same definition, other.definition
    assert_same tr, target.transformation
    assert_equal 'User tag', target.layer
    assert_equal [[:start,'Resize Plan Crafter Block',true],[:commit]], model.operations
    stored = JSON.parse(target.definition.get_attribute(CD::PREF_KEY,'block_json'))
    assert_equal 800, stored['w']; assert_equal 600, stored['d']
    model.operations.clear
    selected.clear
    assert_raises(ArgumentError) { CD.dimension_request({'selected'=>true,'dimensions'=>{'width'=>'900'}}) }
    assert_empty model.operations
  end

  def test_dimension_preview_does_not_touch_model
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    CD.dimension_callback({'id'=>'chair','dimensions'=>{'width'=>'650','depth'=>'500'},'sequence'=>1}, 'preview')
    assert_empty model.operations
    assert_empty model.active_entities.instances
  end

  def test_proportional_resize_scales_both_sides_by_one_factor
    piano = CD.block_by_id('piano_grand')
    [['width', '1000', 1000.0], ['depth', '1000', 1000.0 * piano['w'] / piano['d']]].each do |driver, text, width|
      block = CD.dimension_request('id' => 'piano_grand', 'dimensions' => { 'width' => '1', 'depth' => '1', driver => text },
                                   'proportional' => true, 'driver' => driver)
      assert_in_delta width, block['w'], 0.001
      assert_in_delta block['w'] / piano['w'], block['d'] / piano['d'], 1.0e-9
    end
  end

  def test_unlocked_resize_still_stretches_each_side
    block = CD.dimension_request('id' => 'piano_grand', 'dimensions' => { 'width' => '1000', 'depth' => '1000' })
    assert_in_delta 1000.0, block['w'], 0.001
    assert_in_delta 1000.0, block['d'], 0.001
  end

  def test_proportional_resize_leaves_regenerated_families_alone
    refute CD.proportional_resize?(CD.block_by_id('sofa_3'))
    refute CD.proportional_resize?(CD.block_by_id('bed_queen'))
    assert CD.proportional_resize?(CD.block_by_id('piano_grand'))
  end

end
