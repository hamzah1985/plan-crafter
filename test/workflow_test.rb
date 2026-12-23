require_relative 'test_helper'
class WorkflowTest < Minitest::Test
  CD=Demchenko::CadDrawer
  def setup
    Sketchup.reset_runtime!
    Sketchup.active_model=Sketchup::Test::Model.new
  end
  def test_table_and_cluster_components_remain_full_size
    %w[dining_2 dining_4 dining_6 dining_8 dining_round dining_round_6 conference_6].each do |id|
      b=CD.resized_block(CD.block_by_id(id),{'width'=>2400,'depth'=>1600},{'seats'=>8,'spacing'=>250})
      assert_equal 8,b['set_items']['seats']
      assert_equal [2400,1600],CD.edit_dimensions(b).values
      assert CD.validate_block!(b)
      assert CD.definition_geometry_matches?(CD.definition_for(b),b)
      saved=JSON.parse(JSON.generate(CD.persistable_block(b)))
      assert_equal b['prims'],CD.resized_block(saved,{}, {})['prims']
    end
    b=CD.resized_block(CD.block_by_id('workstation_pair'),{'width'=>1600,'depth'=>800},{'rows'=>3,'columns'=>2,'spacing'=>400})
    assert_equal 6,b['set_items']['desk']
    assert_equal 3600,b['w'];assert_equal 5000,b['d']
    assert_equal 6,b['prims'].count { |p| p[0]=='r' && p[3]==1600 && p[4]==800 }
    largest=CD.resized_block(CD.block_by_id('workstation_pair'),{}, {'rows'=>4,'columns'=>6})
    assert_equal 24,largest['set_items']['desk']
    assert CD.validate_block!(largest)
    assert_raises(ArgumentError){CD.resized_block(CD.block_by_id('workstation_pair'),{}, {'rows'=>5})}
    assert_raises(ArgumentError){CD.resized_block(CD.block_by_id('dining_2'),{'width'=>600},{'seats'=>16})}
  end
  def test_elliptical_table_chairs_fit_and_insertion_bounds_follow_the_drawing
    table = CD.block_by_id('dining_round')
    four = CD.resized_block(table, {'width'=>2000, 'depth'=>600}, {'shape'=>'round', 'seats'=>4})
    assert_equal 4, four['set_items']['seats']
    two = CD.resized_block(table, {'width'=>2200, 'depth'=>1000}, {'shape'=>'round', 'seats'=>2})
    assert_in_delta 2200, two['w'], 0.001
    xs = CD.sample_points(two['prims']).map(&:first)
    assert_in_delta 0, xs.min, 0.001
    assert_in_delta two['w'], xs.max, 0.001
  end

  def test_resized_meeting_and_outdoor_tables_keep_their_inventory
    [['meeting_round_4', 'Meeting Table', 'meeting_table'],
     ['outdoor_dining_6', 'Outdoor Dining Set', 'outdoor_table']].each do |id, title, item|
      table = CD.resized_block(CD.block_by_id(id), {}, {'seats'=>2})
      assert_equal title + ' - 2 Seats', table['name']
      assert_equal 1, table['set_items'][item]
      assert_equal 2, table['set_items']['chair']
    end
  end

  def test_u_sectional_requires_space_for_both_chaise_cushions
    assert_raises(ArgumentError) do
      CD.resized_block(CD.block_by_id('sectional_u'), {'width'=>850, 'depth'=>1000},
                       {'seats'=>1, 'arms'=>'rolled'})
    end
  end

  def test_double_door_handles_fit_inside_both_narrow_jambs
    xs = CD.sample_points(CD.draft_double_door(1200, 20)).map(&:first)
    assert_in_delta 0, xs.min, 0.001
    assert_in_delta 1200, xs.max, 0.001
  end

  def test_clearances_never_enter_generated_geometry_or_export
    base=CD.resized_block(CD.block_by_id('dresser'),{})
    %w[walk chair access].each do |mode|
      b=CD.resized_block(base,{}, {'clearance'=>mode,'clearance_size'=>850})
      assert_equal base['prims'],b['prims']
      assert_equal 4,CD.clearance_coords(b).length
      assert CD.dialog_block(b)['clearanceSegments'].length>0
      refute_includes CD.drawing_svg(b),'2986af'
    end
    door=CD.resized_block(CD.block_by_id('door_900'),{}, {'clearance'=>'swing'})
    assert CD.clearance_coords(door).length>20
    assert_empty Sketchup.active_model.operations
  end
  def test_width_only_window_preset_and_svg_use_the_sheet_dimensions
    request = {'id'=>'custom_window', 'customWidth'=>1850, 'configuration'=>{'frame_depth'=>'150'}}
    drawing = CD.dimension_request(request)
    assert_equal 1850, drawing['w']
    assert_equal 150, drawing['d']
    assert_includes CD.drawing_svg(drawing), '1850'
    UI.queue_inputbox(['Wide window'])
    CD.preset_action('save', request)
    assert_equal drawing['prims'], CD.personal_presets.last['block']['prims']
  end

  def test_preset_restores_full_editable_state_without_touching_model
    UI.queue_inputbox(['My king bed'])
    CD.preset_action('save',{'id'=>'bed_king','dimensions'=>{'nightstand_width'=>'600'},'configuration'=>{'detail'=>'simple'}})
    preset=CD.personal_presets.first
    assert_equal 'My king bed',preset['name']
    assert_equal 600,preset['block']['nightstand_width']
    CD.preset_action('load',{'preset_id'=>preset['id']})
    restored=CD.dimension_request({'personal'=>true,'dimensions'=>{'bed_width'=>'2100'},'configuration'=>{'detail'=>'detailed'}})
    assert_equal 2100,restored['sleep_w'];assert_equal 600,restored['nightstand_width']
    assert_equal 'detailed',restored['configuration']['detail']
    CD.preset_action('delete',{'preset_id'=>preset['id']});assert_empty CD.personal_presets
    assert_empty Sketchup.active_model.operations
  end
  def test_batch_update_is_one_operation_preserves_other_instances_and_preflights_all
    model=Sketchup.active_model; definition=CD.definition_for(CD.block_by_id('dresser'))
    items=3.times.map do
      item=model.active_entities.add_instance(definition,Geom::Transformation.new)
      item.define_singleton_method(:valid?){true};item.define_singleton_method(:definition=){|v| @definition=v}; item.define_singleton_method(:locked?){false};item
    end
    selection=items[0,2];model.define_singleton_method(:selection){selection}
    CD.load_edit_selection;model.operations.clear
    CD.dimension_callback({'selected'=>true,'dimensions'=>{'width'=>'2400'},'configuration'=>{'bays'=>4}},'update')
    assert_same items[0].definition,items[1].definition
    assert_same definition,items[2].definition
    refute_same definition,items[0].definition
    assert_equal [[:start,'Resize Plan Crafter Block',true],[:commit]],model.operations
    items[1].define_singleton_method(:locked?){true}
    model.operations.clear
    assert_raises(ArgumentError){CD.dimension_request({'selected'=>true,'dimensions'=>{'width'=>'3000'}})}
    assert_empty model.operations
    selection.clear
    assert_raises(ArgumentError){CD.dimension_request({'selected'=>true})}
  end
  def test_turned_chairs_keep_curves_and_desk_rows_face_each_other
    round=CD.resized_block(CD.block_by_id('dining_round'),{}, {'seats'=>6})
    assert_equal 4*8,round['prims'].count { |p| p[0]=='b' },'each turned chair has eight curved corners'
    assert_equal 2*2,round['prims'].count { |p| p[0]=='rr' },'chairs on the axes stay native rounded rectangles'
    assert_equal 2+2*2+4*16,round['prims'].length,'no chair is flattened into loose chords'
    assert_equal 2,round['prims'].count { |p| p[0]=='c' },'a round table is a true circle'
    assert CD.definition_geometry_matches?(CD.definition_for(round),round)
    desks=CD.resized_block(CD.block_by_id('workstation_pair'),{}, {})
    assert_equal 2,desks['prims'].count { |p| p==['r',p[1],1300,1400,700,'normal'] },'second row of desks, back to back with the first'
    assert_equal 2,desks['prims'].count { |p| p[0]=='rr' && p[2]==2100 && p[3]==450 },'its chairs sit beyond it, facing back'
  end
  def test_exported_swings_keep_one_dash_pattern
    svg=CD.drawing_svg(CD.resized_block(CD.block_by_id('door_900'),{}))
    dashed=svg.scan(/<path d="([^"]*)"[^>]*stroke-dasharray/).flatten
    assert_equal 1,dashed.length,'the swing arc is one path'
    assert_equal CD::ARC_SEGMENTS,dashed[0].count('L')
  end
  def test_paper_scale_changes_detail_and_exports_physical_dimensions
    b=CD.resized_block(CD.block_by_id('dresser'),{}, {'drawing_scale'=>'100'})
    assert_equal 'simple',b['configuration']['detail']
    svg=CD.drawing_svg(b)
    # Outlines use the standard pen; the dresser has no thick cut line.
    assert_includes svg,'stroke-width="13.0"'
    assert_includes svg,'width="'+((b['w']+400)/100.0).to_s+'mm"'
    restored=CD.resized_block(b,{}, {'detail'=>'detailed'})
    assert_operator restored['prims'].length,:>=,b['prims'].length
    assert_raises(ArgumentError){CD.resized_block(b,{}, {'drawing_scale'=>'0'})}
  end
end
