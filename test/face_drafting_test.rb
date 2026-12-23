require_relative 'test_helper'

module Sketchup
  class Face; end unless const_defined?(:Face)
  class Group; end unless const_defined?(:Group)
  class Edge; end unless const_defined?(:Edge)
end

class FaceDraftingTest < Minitest::Test
  CD = Demchenko::CadDrawer
  RECT = [[0,0],[4000,0],[4000,300],[0,300]].freeze
  ROOM = [[0,0],[4200,0],[4200,3200],[2000,3200],[2000,1800],[0,1800]].freeze
  HOLE = [[2600,800],[2600,1400],[3200,1400],[3200,800]].freeze

  def options(mode, values = {})
    CD.face_draft_options({'mode'=>mode}.merge(values))
  end

  def midpoint(a, b)
    [(a[0]+b[0])/2.0, (a[1]+b[1])/2.0]
  end

  def test_every_pattern_clips_to_concave_floor_and_holes_at_several_angles
    loops = [ROOM, HOLE]
    %w[single double boards tiles hatch].each do |mode|
      [0, 23, 90, -37].each do |angle|
        lines = CD.face_draft_lines(loops, options(mode, 'spacing'=>113,'angle'=>angle))
        assert lines.length > 20
        lines.select { |_,_,style| style == 'thin' }.each do |a,b,_|
          # Samples throughout each segment catch a line bridging a hole,
          # not merely an endpoint that happens to lie on its boundary.
          [0.1, 0.5, 0.9].each do |t|
            p = [a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t]
            assert CD.face_draft_inside?(p, loops) || CD.face_draft_distance(p, loops) < 0.001, "#{mode} #{angle} escapes boundary at #{p}"
          end
        end
      end
    end
  end

  def test_double_wall_has_two_leaves_and_clear_cavity
    loops = [RECT]
    lines = CD.face_draft_lines(loops, options('double'))
    assert_equal 70, options('double')['leaf']
    cavity = CD.face_draft_cavity(loops, options('double')['leaf'])
    assert_equal [[70,70],[3930,70],[3930,230],[70,230]], cavity.first
    assert_equal 8, lines.count { |_,_,style| style == 'normal' }
    lines.select { |_,_,style| style == 'thin' }.each do |a,b,_|
      refute CD.face_draft_inside?(midpoint(a,b), cavity), 'hatch must leave cavity clear'
    end
    assert_raises(ArgumentError) { CD.face_draft_lines(loops, options('double','leaf'=>150)) }
    assert_raises(ArgumentError) { CD.face_draft_lines(loops, options('double','leaf'=>200)) }
  end

  def test_hollow_wall_ring_preserves_room_void_and_insets_both_sides
    loops = [[[0,0],[4000,0],[4000,3000],[0,3000]], [[300,300],[300,2700],[3700,2700],[3700,300]]]
    inset = CD.face_draft_cavity(loops, 60)
    assert_equal [60.0,60.0], inset[0][0]
    assert_equal [240.0,240.0], inset[1][0]
    lines = CD.face_draft_lines(loops, options('double'))
    assert_equal 16, lines.count { |_,_,style| style == 'normal' }
    assert_raises(ArgumentError) { CD.face_draft_lines(loops, options('double','leaf'=>160)) }
  end

  def test_board_end_joints_stagger_and_clip_at_each_row
    lines = CD.face_draft_lines([[[0,0],[3000,0],[3000,450],[0,450]]], options('boards','spacing'=>150))
    joints = lines.select { |a,b,s| s=='thin' && (a[0]-b[0]).abs<0.001 }
    assert joints.any? { |a,b,_| (a[0]-1200).abs<0.001 && a[1].abs<0.001 && (b[1]-150).abs<0.001 }
    assert joints.any? { |a,b,_| (a[0]-600).abs<0.001 && (a[1]-150).abs<0.001 && (b[1]-300).abs<0.001 }
    refute joints.any? { |a,b,_| (b[1]-a[1]).abs>150.001 }
  end

  def test_invalid_inputs_and_dense_patterns_are_refused
    ['bad', nil, {}, {'mode'=>'unknown'}, {'mode'=>'hatch','spacing'=>0}, {'mode'=>'single','angle'=>'NaN'}].each do |raw|
      assert_raises(ArgumentError, TypeError, JSON::ParserError) { CD.face_draft_options(raw) }
    end
    assert_raises(ArgumentError) { CD.face_draft_lines([[[0,0],[1000000,0],[1000000,1000000],[0,1000000]]], options('hatch','spacing'=>5)) }
  end

  def test_windows_use_catalog_linework_at_the_openings_size_and_angle
    [[300,50],[1200,200],[4000,400]].each do |width, depth|
      [0,23,90,-37].each do |degrees|
        angle=degrees*Math::PI/180; c=Math.cos(angle); s=Math.sin(angle)
        poly=[[0,0],[width,0],[width,depth],[0,depth]].map { |x,y| [1234+c*x-s*y,567+s*x+c*y] }
        lines=CD.face_draft_lines([poly],options('window'))
        coords, styles=CD.expanded_coords_and_styles(CD.window_block(width,CD::OPENING_FRAME,depth))
        assert_equal coords.length,lines.length
        assert_equal styles,lines.map(&:last)
        lines.each_with_index do |(a,b,_),i|
          [a,b].each_with_index do |p,j|
            x=coords[i][j*2]; y=coords[i][j*2+1]
            assert_in_delta 1234+c*x-s*y,p[0],1e-5
            assert_in_delta 567+s*x+c*y,p[1],1e-5
          end
        end
      end
    end
    assert_equal({'mode'=>'window'},CD.face_draft_options('mode'=>'window','spacing'=>'invalid','angle'=>'invalid'))
  end

  def test_window_rejects_holes_nonrectangular_faces_and_elevations
    [[ROOM],[RECT,HOLE],[[[0,0],[1200,0],[1000,200],[0,200]]],
     [[[0,0],[1200,0],[1200,1600],[0,1600]]],[[[0,0],[1200,0],[1200,40],[0,40]]]].each do |loops|
      assert_raises(ArgumentError) { CD.face_draft_lines(loops,options('window')) }
    end
  end

  def test_all_catalog_window_types_keep_their_distinct_geometry_when_fitted
    ids=%w[custom_window window_fixed window_slider window_double_hung window_casement window_awning window_bay window_corner]
    ids.each do |id|
      source=CD.face_window_source('window_id'=>id)
      type=CD.face_window_type(source)
      width=type=='corner' ? 1400 : 2400
      depth=type=='corner' ? 1200 : (type=='double_hung' ? 200 : 100)
      opts=options('window','window_id'=>id)
      poly=[[0,0],[width,0],[width,depth],[0,depth]]
      lines=CD.face_draft_lines([poly],opts)
      if type=='window' || type=='slider'
        expected=CD.resized_block(source,{'width'=>width,'depth'=>depth},{'frame_depth'=>depth})
      elsif type=='corner' || type=='bay'
        expected=CD.resized_block(source,{'width'=>width,'depth'=>type=='bay' ? source['d'] : depth})
      else
        expected=source.merge('w'=>width,'d'=>depth,'prims'=>CD.draft_catalog_symbol(source.merge('w'=>width,'d'=>depth)))
      end
      coords,styles=CD.expanded_coords_and_styles(expected)
      assert_equal coords,lines.map { |a,b,_| a+b },id
      assert_equal styles,lines.map(&:last),id
      angle=31*Math::PI/180; c=Math.cos(angle); s=Math.sin(angle)
      rotated=poly.map { |x,y| [500+c*x-s*y,800+s*x+c*y] }
      turned=CD.face_draft_lines([rotated],opts)
      lines.zip(turned).each do |original,actual|
        [0,1].each do |end_index|
          x,y=original[end_index]
          assert_in_delta 500+c*x-s*y,actual[end_index][0],1e-5,id
          assert_in_delta 800+s*x+c*y,actual[end_index][1],1e-5,id
        end
      end
    end
  end

  def test_catalog_window_options_and_flip_survive_conversion
    poly=[[[0,0],[2400,0],[2400,200],[0,200]]]
    base=options('window','window_id'=>'window_slider','window_configuration'=>{'panels'=>'4','frame'=>55})
    coords,styles=CD.expanded_coords_and_styles(CD.resized_block(CD.block_by_id('window_slider'),
      {'width'=>2400,'depth'=>200},{'panels'=>'4','frame'=>55,'frame_depth'=>200}))
    lines=CD.face_draft_lines(poly,base)
    assert_equal coords,lines.map { |a,b,_| a+b }
    assert_equal styles,lines.map(&:last)
    flipped=CD.face_draft_lines(poly,base.merge('window_flip'=>true))
    lines.zip(flipped).each do |original,actual|
      [0,1].each do |i|
        assert_in_delta original[i][0],actual[i][0],1e-6
        assert_in_delta 200-original[i][1],actual[i][1],1e-6
      end
    end
    assert CD.face_draft_lines(poly,base.merge('window_configuration'=>{'panels'=>'2'})).length<lines.length
    assert_raises(ArgumentError) { CD.face_draft_lines([[[0,0],[800,0],[800,100],[0,100]]],base) }
  end

  def test_operating_windows_keep_their_swing_beyond_the_fitted_frame
    %w[window_awning window_casement].each do |id|
      opts=options('window','window_id'=>id)
      thin=CD.face_draft_lines([[[0,0],[1800,0],[1800,100],[0,100]]],opts)
      thick=CD.face_draft_lines([[[0,0],[1800,0],[1800,250],[0,250]]],opts)
      thin.zip(thick).each do |original,actual|
        [0,1].each do |i|
          assert_in_delta original[i][0],actual[i][0],1e-6
          y=original[i][1]
          assert_in_delta(y<=100 ? y*2.5 : y+150,actual[i][1],1e-6)
        end
      end
      assert thick.any? { |a,b,_| a[1]>250 || b[1]>250 },id
    end
  end

  def test_bay_projection_and_corner_plan_extent_validate_without_distorting_shape
    bay=options('window','window_id'=>'window_bay','window_depth'=>700)
    lines=CD.face_draft_lines([[[0,0],[2400,0],[2400,100],[0,100]]],bay)
    assert_in_delta 700,lines.flat_map { |a,b,_| [a[1],b[1]] }.max,1e-6
    assert_raises(ArgumentError) { CD.face_draft_lines([[[0,0],[1200,0],[1200,100],[0,100]]],bay) }
    corner=options('window','window_id'=>'window_corner')
    assert_raises(ArgumentError) { CD.face_draft_lines([[[0,0],[1200,0],[1200,100],[0,100]]],corner) }
  end

  def test_only_sliding_is_offered_in_the_face_menu_and_older_requests_still_work
    %w[custom_window window_fixed window_slider window_double_hung window_casement window_awning window_bay window_corner].each do |id|
      card=CD.block_by_id(id)
      if id == 'window_slider' || id == 'window_corner'
        assert_equal id.sub('window_',''),CD.dialog_block(card,'built_in')['faceWindow']
      else
        refute CD.dialog_block(card,'built_in').key?('faceWindow')
      end
      refute CD.dialog_block(card,'my_blocks').key?('faceWindow')
    end
    ['sofa_3','missing'].each do |id|
      assert_raises(ArgumentError) { options('window','window_id'=>id) }
    end
    assert_equal 'door',CD.dialog_block(CD.block_by_id('custom_door'),'built_in')['faceDoor']
    assert_equal 'door_double',CD.dialog_block(CD.block_by_id('custom_door_double'),'built_in')['faceDoor']
    refute CD.dialog_block(CD.block_by_id('custom_door'),'my_blocks').key?('faceDoor')
    assert_raises(ArgumentError) { options('window','window_id'=>'window_slider','window_configuration'=>{'panels'=>'5'}) }
    assert_raises(ArgumentError) { options('window','window_id'=>'window_fixed','window_configuration'=>{'unknown'=>'x'}) }
    assert_raises(ArgumentError) { options('window','window_flip'=>'yes') }
  end

  def test_door_cards_fit_selected_opening_faces
    %w[custom_door custom_door_double].each do |id|
      width = id == 'custom_door' ? 900 : 1500
      loops=[[[0,0],[width,0],[width,200],[0,200]]]
      lines=CD.face_draft_lines(loops,options('window','window_id'=>id))
      assert lines.length > 4
      refute_equal lines,CD.face_draft_lines(loops,options('window','window_id'=>id,'window_flip'=>true))
    end
    assert_raises(ArgumentError) { CD.face_draft_lines([[[0,0],[200,0],[200,200],[0,200]]],options('window','window_id'=>'custom_door')) }
  end

  def test_corner_window_fits_an_l_shaped_face
    opts=options('window','window_id'=>'window_corner')
    l=[[0,0],[2000,0],[2000,100],[100,100],[100,1500],[0,1500]]
    coords=CD.face_draft_lines([l],opts)
    xs=coords.flat_map { |a,b,_| [a[0],b[0]] }; ys=coords.flat_map { |a,b,_| [a[1],b[1]] }
    assert_in_delta 0,xs.min,1e-6; assert_in_delta 2000,xs.max,1e-6
    assert_in_delta 0,ys.min,1e-6; assert_in_delta 1500,ys.max,1e-6
    mirrored=l.map { |x,y| [-x,y] }.reverse
    assert CD.face_draft_lines([mirrored],opts).length == coords.length
  end

  Vertex = Struct.new(:position)
  Loop = Struct.new(:vertices)
  class Face < Sketchup::Face
    attr_reader :loops, :parent
    def initialize(loops, parent, normal = [0,0,1])
      @parent = parent; @normal = normal
      @loops = loops.map { |poly| Loop.new(poly.map { |x,y,z| Vertex.new(Geom::Point3d.new(x*CD::MM,y*CD::MM,(z||0)*CD::MM)) }) }
    end
    def outer_loop; loops.first; end
    def normal; Geom::Vector3d.new(*@normal); end
    def valid?; true; end
    def persistent_id; object_id; end
  end
  class Group < Sketchup::Group
    attr_accessor :name, :layer, :locked
    attr_reader :entities, :attributes
    def initialize; @attributes={}; @entities=Entities.new; @erased=false; end
    def set_attribute(dict,key,value); @attributes[[dict,key]]=value; end
    def get_attribute(dict,key); @attributes[[dict,key]]; end
    def locked?; !!@locked; end
    def erase!; @erased=true; end
    def valid?; !@erased; end
  end
  class Entities < Array
    attr_reader :parent, :lines
    attr_accessor :fail_add
    def initialize; super; @parent=Object.new; @lines=[]; end
    def add_group
      raise 'Injected geometry failure' if fail_add
      group=Group.new; self << group; group
    end
    def add_line(a,b)
      @lines << [a,b]
      Object.new.tap { |e| e.define_singleton_method(:set_attribute) { |*args| } }
    end
    def each(&block); super { |e| block.call(e) if !e.respond_to?(:valid?) || e.valid? }; end
  end

  def model_with_faces(loops = [RECT])
    Sketchup.reset_runtime!
    model = Sketchup::Test::Model.new
    entities = Entities.new
    face = Face.new(loops, entities.parent)
    entities << face
    model.define_singleton_method(:selection) { [face] }
    model.define_singleton_method(:active_entities) { entities }
    [model, entities, face]
  end

  class HostDialog
    STYLE_DIALOG = 0
    attr_reader :options, :callbacks, :scripts
    def initialize(options); @options=options; @callbacks={}; @scripts=[]; end
    def add_action_callback(name, &callback); @callbacks[name]=callback; end
    def set_on_closed(&callback); @on_closed=callback; end
    def close; @on_closed.call; end
    def execute_script(script); @scripts << script; end
    def set_file(path); raise unless File.file?(path); end
    def show; end
  end

  def test_dialog_host_contract_for_size_face_drafting_and_observer_cleanup
    model, entities, face = model_with_faces
    selection = [face]
    observers = []
    selection.define_singleton_method(:add_observer) { |watcher| observers << watcher }
    selection.define_singleton_method(:remove_observer) { |watcher| observers.delete(watcher) }
    model.define_singleton_method(:selection) { selection }
    Sketchup.active_model = model
    UI.const_set(:HtmlDialog, HostDialog)
    original_version = Sketchup.method(:version) if Sketchup.respond_to?(:version)
    begin
      ['21.1.332', '22.0.1'].each do |version|
        Sketchup.define_singleton_method(:version) { version }
        CD.show_dialog
        dialog = CD.instance_variable_get(:@dialog)
        assert_equal [380,680], dialog.options.values_at(:max_width,:height)
        assert_equal version.start_with?('22.'), dialog.options[:use_content_size]
        assert_equal 1, observers.length
        dialog.callbacks.fetch('face_draft').call(nil,JSON.generate('mode'=>'double'))
        assert_equal 'CAD Double Wall', entities.last.name
        assert face.valid?
        assert_includes dialog.scripts.last, 'Applied CAD drawing to 1 face'
        dialog.close
        assert_empty observers
        assert_nil CD.instance_variable_get(:@dialog)
      end
    ensure
      CD.reset_dialog_reference
      UI.send(:remove_const,:HtmlDialog)
      if original_version
        Sketchup.define_singleton_method(:version,original_version)
      else
        Sketchup.singleton_class.send(:remove_method,:version)
      end
    end
  end

  def test_apply_preserves_faces_and_reapply_replaces_only_owned_drawing
    model, entities, face = model_with_faces
    unrelated=Group.new; entities << unrelated
    assert_equal 1, CD.apply_face_drafting({'mode'=>'double'},model)
    group=entities.last
    assert_equal 'CAD Double Wall', group.name
    assert_equal face.persistent_id, group.get_attribute(CD::PREF_KEY,'draft_face_id')
    assert face.valid?
    assert_in_delta 0.2*CD::MM, group.entities.lines.first.first.z, 1e-9
    assert_equal [[:start,'Draw CAD from Faces',true],[:commit]], model.operations
    CD.apply_face_drafting({'mode'=>'single'},model)
    refute group.valid?
    assert unrelated.valid?
    assert_equal 'CAD Single Wall', entities.last.name
    assert_equal({'count'=>1,'editable'=>false,'faces'=>1}, CD.selection_summary(model))
    entities.last.locked=true
    count=model.operations.length
    assert_raises(ArgumentError) { CD.apply_face_drafting({'mode'=>'tiles'},model) }
    assert_equal count, model.operations.length
  end

  def test_invalid_geometry_and_foreign_selections_do_not_start_operation
    model, entities, face = model_with_faces
    assert_raises(ArgumentError) { CD.apply_face_drafting({'mode'=>'double','leaf'=>200},model) }
    model.define_singleton_method(:selection) { [face,Object.new] }
    assert_raises(ArgumentError) { CD.apply_face_drafting({'mode'=>'single'},model) }
    assert_empty model.operations
    assert_equal 1, entities.length
  end

  def test_write_failure_aborts_operation
    model, entities, = model_with_faces
    entities.fail_add=true
    assert_raises(RuntimeError) { CD.apply_face_drafting({'mode'=>'single'},model) }
    assert_equal [[:start,'Draw CAD from Faces',true],[:abort]],model.operations
  end

  def test_window_apply_and_reapply_keep_the_source_face
    model, entities, face=model_with_faces
    assert_equal 1, CD.apply_face_drafting({'mode'=>'window'},model)
    group=entities.last
    assert_equal 'CAD Window',group.name
    assert_equal 8,group.entities.lines.length
    assert_equal 'window',JSON.parse(group.get_attribute(CD::PREF_KEY,'face_draft'))['mode']
    assert face.valid?
    CD.apply_face_drafting({'mode'=>'window'},model)
    refute group.valid?
    assert_equal [[:start,'Draw CAD from Faces',true],[:commit]]*2,model.operations
  end

  def test_apply_retains_catalog_window_type_and_settings_in_its_group
    model,entities,=model_with_faces
    request={'mode'=>'window','window_id'=>'window_slider','window_configuration'=>{'panels'=>'3'},'window_flip'=>true}
    assert_equal 1,CD.apply_face_drafting(request,model)
    assert_equal 'CAD Sliding Window',entities.last.name
    stored=JSON.parse(entities.last.get_attribute(CD::PREF_KEY,'face_draft'))
    assert_equal 'window_slider',stored['window_id']
    assert_equal '3',stored['window_configuration']['panels']
    assert_equal true,stored['window_flip']
  end

  def test_all_window_faces_validate_before_any_model_changes
    model, entities, face=model_with_faces
    invalid=Face.new([ROOM],entities.parent); entities << invalid
    model.define_singleton_method(:selection) { [face,invalid] }
    assert_raises(ArgumentError) { CD.apply_face_drafting({'mode'=>'window'},model) }
    assert_empty model.operations
    assert_equal 2,entities.length
  end

  def test_reversed_face_and_vertical_plane_preserve_real_coordinates
    model, entities, face = model_with_faces([RECT.reverse])
    loops, = CD.face_draft_plane(face)
    assert CD.face_draft_area(loops.first)>0
    vertical=Face.new([[[500,0,0],[500,4000,0],[500,4000,2000],[500,0,2000]]],entities.parent,[1,0,0])
    loops,x,y,n,height=CD.face_draft_plane(vertical)
    assert_in_delta 8000000,CD.face_draft_area(loops.first),1e-5
    assert_in_delta 500*CD::MM,height,1e-6
    assert_equal [1.0,0.0,0.0],n
    assert_in_delta 1,x[1],1e-9
    assert_in_delta 1,y[2],1e-9
  end
end
