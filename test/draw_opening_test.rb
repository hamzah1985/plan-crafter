# frozen_string_literal: true
require_relative "test_helper"

# Drawing an opening: two jamb clicks size a door, window or sliding door
# to the gap, arrow keys flip it, and a click or Enter places it.
class DrawOpeningTest < Minitest::Test
  CD = Demchenko::CadDrawer
  FakeVertex = Struct.new(:position)
  FakeEdge = Struct.new(:start, :end)
  FakeCorner = Struct.new(:edges)

  def setup
    Sketchup.reset_runtime!
    @model = Sketchup::Test::Model.new
    Sketchup.active_model = @model
    @view = @model.active_view
  end

  def mm_point(x, y)
    Geom::Point3d.new(x * CD::MM, y * CD::MM, 0)
  end

  # A jamb corner whose edge runs `depth` mm across the wall to +y.
  def jamb_at(x, depth)
    corner = FakeVertex.new(mm_point(x, 0))
    FakeCorner.new([FakeEdge.new(corner, FakeVertex.new(mm_point(x, depth))),
                    FakeEdge.new(corner, FakeVertex.new(mm_point(x - 500, 0)))])
  end

  def move_to(tool, point, flags = 0, vertex = nil)
    Sketchup::InputPoint.next_position = point
    Sketchup::InputPoint.next_vertex = vertex
    tool.onMouseMove(flags, 10, 10, @view)
  end

  def click_at(tool, point, vertex = nil)
    move_to(tool, point, 0, vertex)
    tool.onLButtonDown(0, 10, 10, @view)
  end

  def test_piano_draw_renders_walkway_beyond_both_ends
    tool = CD::DrawOpeningTool.new(CD.block_by_id("piano_grand"), {"clearance"=>"walk", "clearance_size"=>900})
    click_at(tool, mm_point(0, 0))
    move_to(tool, mm_point(1000, 0))
    tool.draw_ghost(@view)
    strokes = @view.draw_calls.select { |call| call.first == :screen }
    xs = strokes.flat_map { |call| call.last.map { |p| p.x / CD::MM } }
    assert_in_delta(-900, xs.min, 0.01)
    assert_in_delta 1900, xs.max, 0.01
  end

  def test_retained_wall_cannot_finish_in_another_document
    tool = CD::DrawOpeningTool.new(CD.block_by_id("wall"))
    [[0,0],[1200,0],[1200,900]].each { |x,y| click_at(tool, mm_point(x,y)) }
    other = Sketchup::Test::Model.new
    Sketchup.active_model = other
    tool.perform_action("finish")
    assert_empty other.active_entities.instances
    assert_empty other.operations
  end

  def test_cached_invalid_door_width_cannot_commit_the_last_valid_preview
    tool = CD::DrawOpeningTool.new(CD.block_by_id("custom_door"))
    click_at(tool, mm_point(0, 0))
    [900, 3500, 10, 3500].each { |x| move_to(tool, mm_point(x, 0)) }
    click_at(tool, mm_point(3500, 0))
    tool.onReturn(@view)
    refute_nil tool.error
    assert_empty @model.active_entities.instances
  end

  def test_window_preserves_the_fractional_jamb_position_and_sheet_depth
    tool = CD.draw_request("id"=>"window_1200", "dimensions"=>{"depth"=>"180"})
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(999.4, 0))
    assert_in_delta 999.4, tool.block["w"], 0.0001
    assert_equal 180, tool.block["d"]
  end

  def test_pocket_draw_fits_the_configured_frame
    block = CD.drawn_block(CD.block_by_id("custom_pocket_door"), 1880, {"frame"=>65, "frame_depth"=>180})
    assert_equal [1880, 65, 180, 180], block.values_at("w", "frame", "frame_depth", "d")
  end

  def test_drawn_furniture_sets_fit_the_line_and_preserve_proportions
    {"dining_round"=>3000, "dining_4"=>1800, "workstation_pair"=>3100}.each do |id, width|
      source = CD.block_by_id(id)
      result = CD.drawn_block(source, width)
      assert_in_delta width, result["w"], 0.001, id
      assert_in_delta source["d"] * width.to_f / source["w"], result["d"], 0.001, id
    end
  end

  def test_tv_diagonal_survives_adjust_draw_and_placement
    source = CD.block_by_id("tv_unit")
    assert_equal 55, CD.dialog_block(source)["configuration"]["tv_diagonal"]
    [source, CD.drawn_block(source, 1250), CD.drawn_block(source, 3500)].each do |block|
      screen = block["prims"].last
      assert_in_delta 1217.59, screen[3], 0.01
      assert_in_delta block["w"] / 2.0, screen[1] + screen[3] / 2.0, 0.001
      assert_equal 45, screen[4]
    end
    tool = CD.draw_request("id"=>"tv_unit", "configuration"=>{"tv_diagonal"=>"65"},
                           "dimensions"=>{"depth"=>"450"})
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(3200, 0))
    assert_equal 450, tool.block["d"]
    assert_in_delta 1439.0, tool.block["prims"].last[3], 0.1
    tool.onReturn(@view)
    definition = @model.active_entities.instances.first.definition
    saved = JSON.parse(definition.get_attribute(CD::PREF_KEY, "block_json"))
    assert CD.definition_geometry_matches?(definition, saved)
    assert_equal 65, saved["configuration"]["tv_diagonal"]
    assert_equal saved["prims"].last[3], CD.resized_block(saved, {"width"=>2000})["prims"].last[3]
    error = assert_raises(ArgumentError) { CD.drawn_block(saved, 1200) }
    assert_includes error.message, "65-inch TV"
  end

  def test_tv_lounge_uses_the_same_diagonal
    source = CD.block_by_id("living_set_tv_lounge")
    [source, CD.drawn_block(source, 6000)].each do |block|
      assert block["prims"].any? { |p| p[0] == "r" && p[4] == 45 && (p[3] - 1217.59).abs < 0.01 }
    end
    changed = CD.resized_block(source, {}, {"tv_diagonal"=>75})
    assert changed["prims"].any? { |p| p[0] == "r" && p[4] == 45 && (p[3] - 1660.35).abs < 0.02 }
  end

  def test_drawn_racks_desks_and_kitchens_keep_fittings_at_physical_size
    rack = CD.block_by_id("shoe_rack")
    [2, 8].each do |pairs|
      drawn = CD.drawn_block(rack, pairs * 300)
      assert_equal 2 * pairs, drawn["prims"].count { |p| p[0] == "rr" && p[3,2] == [60,230] }
    end
    %w[desk desk_l reception_desk workstation_pair].each do |id|
      source = CD.block_by_id(id)
      drawn = CD.drawn_block(source, source["w"] * 1.6)
      assert drawn["prims"].any? { |p| %w[r rr].include?(p[0]) && p[3,2] == [430,150] }, id
    end
    table = CD.drawn_block(CD.block_by_id("dining_4"), 2400)
    chair = CD.draft_chair(0, 0, "up").first
    assert table["prims"].any? { |p| p[0] == chair[0] && p[3..-1] == chair[3..-1] }
    assert_equal table["prims"], CD.resized_block(table, {})["prims"]
    kitchen = CD.block_by_id("kitchen_linear_3000")
    [3000, 4300].each do |width|
      drawn = CD.drawn_block(kitchen, width, {"hob"=>"induction"})
      assert drawn["prims"].any? { |p| p[0] == "rr" && p[3,2] == [420,310] }
      assert drawn["prims"].any? { |p| p[0] == "rr" && p[3,2] == [420,390] }
    end
  end

  def test_wall_side_updates_the_stationary_preview_and_escape_undoes_one_corner
    tool = CD::DrawOpeningTool.new(CD.block_by_id("wall"))
    [[0,0],[1200,0],[1200,900]].each { |x,y| click_at(tool, mm_point(x,y)) }
    before = tool.block["prims"]
    tool.perform_action("side")
    refute_equal before, tool.block["prims"]
    tool.onCancel(0, @view)
    assert_equal 2, tool.status_payload["corners"]
  end

  def test_only_openings_that_follow_their_width_can_be_drawn
    %w[custom_door door_900 custom_door_double door_double_1500 custom_window window_1200 custom_sliding_door].each do |id|
      assert CD.drawable_opening?(CD.block_by_id(id)), id
    end
    %w[custom_pocket_door window_slider bed_queen wall].each do |id|
      refute CD.drawable_opening?(CD.block_by_id(id)), id
    end
    assert_equal "wall", CD.draw_kind(CD.block_by_id("wall"))
    %w[window_fixed window_double_hung window_awning window_slider window_bay opening_cased door_bifold door_barn scale_bar].each do |id|
      assert_equal "face", CD.draw_kind(CD.block_by_id(id)), id
    end
    # Every other block is drawn too: the line sets its width and the whole
    # symbol is scaled evenly to it.
    %w[window_casement door_pivot door_french_glazed lift pool_lap bed_queen sofa_3].each do |id|
      assert_equal "scaled", CD.draw_kind(CD.block_by_id(id)), id
    end
    %w[custom_closet_run custom_wardrobe custom_bookcase custom_base_cabinet kitchen_linear_3000 dresser wardrobe_shallow_2000
       shoe_rack console_table tv_unit lockers bar_counter_4 radiator hedge garden_bed_linear].each do |id|
      assert_equal "run", CD.draw_kind(CD.block_by_id(id)), id
    end
  end

  def test_the_draw_tool_uses_the_pen_cursor
    tool = CD::DrawOpeningTool.new(CD.block_by_id("piano_grand"))
    path = File.join(CD::PLUGIN_DIR, "cad_drawer", "icons", "pen_cursor.png")
    width, height = File.binread(path)[16, 8].unpack("NN")
    x, y = CD::PEN_CURSOR_HOTSPOT
    assert_includes 0...[width, 25].min, x
    assert_includes 0...[height, 25].min, y
    prior = CD.instance_variable_get(:@pen_cursor)
    CD.instance_variable_set(:@pen_cursor,nil)
    calls = []
    UI.define_singleton_method(:create_cursor) { |asset,hx,hy| calls << [asset,hx,hy]; 42 }
    UI.define_singleton_method(:set_cursor) { |id| calls << id; true }
    assert tool.onSetCursor
    assert_equal [[path,x,y],42], calls
  ensure
    CD.instance_variable_set(:@pen_cursor,prior)
    [:create_cursor,:set_cursor].each do |name|
      UI.singleton_class.send(:remove_method,name) if UI.singleton_class.instance_methods(false).include?(name)
    end
  end

  def test_cavity_wall_dock_and_keyboard_use_the_same_valid_thicknesses
    tool = CD::DrawOpeningTool.new(CD.block_by_id("wall"), { "construction" => "cavity" }, 250)
    assert_equal [250, 300, 400], tool.status_payload["thicknessChoices"]
    [300, 400, 250].each do |expected|
      tool.perform_action("cycle_thickness")
      assert_equal expected, tool.status_payload["thickness"]
    end
  end

  def test_a_pocket_door_is_rebuilt_at_the_drawn_width_not_scaled
    assert_equal "face", CD.draw_kind(CD.block_by_id("custom_pocket_door"))
    [1280.0, 2000.0, 3680.0].each do |width|
      drawn = CD.drawn_block(CD.block_by_id("custom_pocket_door"), width)
      assert_in_delta width, drawn["w"], 0.01
      assert_in_delta 100.0, drawn["frame_depth"].to_f, 0.01
    end
    error = assert_raises(ArgumentError) { CD.drawn_block(CD.block_by_id("custom_pocket_door"), 700.0) }
    assert_includes error.message, "1280"
  end

  def test_every_catalog_block_has_a_draw_kind
    CD.library_map.values.flatten.each do |block|
      assert CD.draw_kind(block), block["id"]
    end
  end

  def test_a_scaled_draw_keeps_the_symbols_proportions
    piano = CD.block_by_id("piano_grand")
    drawn = CD.drawn_block(piano, 1000.0)
    assert_in_delta 1000.0, drawn["w"], 0.01
    assert_in_delta piano["d"] * 1000.0 / piano["w"], drawn["d"], 0.01
    bed = CD.block_by_id("bed_queen")
    drawn = CD.drawn_block(bed, 2000.0)
    assert_in_delta 2000.0, drawn["w"], 1.0
    assert_in_delta bed["d"].to_f / bed["w"], drawn["d"].to_f / drawn["w"], 0.01
    assert_equal CD.edit_dimensions(bed).values_at("nightstand_width", "nightstand_depth", "gap"),
                 CD.edit_dimensions(drawn).values_at("nightstand_width", "nightstand_depth", "gap")
  end

  def test_a_scaled_draw_keeps_circles_circular
    source = CD.library_map.values.flatten.find do |b|
      !CD.smart_family(b) && !b["sleep_w"] && b["prims"].to_a.any? { |p| p[0] == "c" } && b["prims"].none? { |p| p[0] == "e" }
    end
    refute_nil source
    drawn = CD.drawn_block(source, source["w"] * 1.5)
    assert drawn["prims"].any? { |p| p[0] == "c" }
    refute drawn["prims"].any? { |p| p[0] == "e" }, "circles stay circles"
  end

  def test_scaled_draw_runs_a_tool_and_places_it
    model = Sketchup.active_model
    tool = CD::DrawOpeningTool.new(CD.block_by_id("piano_grand"))
    assert_equal "scaled", tool.kind
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(1200, 0))
    tool.onLButtonDown(0, 10, 10, @view) if tool.stage != :adjust
    assert_equal :adjust, tool.stage
    assert_in_delta 1200.0, tool.block["w"], 0.01
    tool.onReturn(@view)
    assert_equal 1, model.active_entities.instances.length
  end

  def test_the_gap_chooses_a_single_or_double_door
    door = CD.block_by_id("custom_door")
    single = CD.drawn_opening_block(door, 912.0)
    assert_equal [912, "door"], [single["w"], single["drawn_base"]]
    double = CD.drawn_opening_block(door, 1800.0)
    assert_equal "door_double", double["drawn_base"]
    assert_match(/Double Door/, double["name"])
    narrow = CD.drawn_opening_block(CD.block_by_id("custom_door_double"), 700.0)
    assert_equal "door", narrow["drawn_base"]
    assert_equal 150.0, CD.drawn_opening_block(door, 900.0, nil, 150.0)["frame_depth"]
    assert_equal 100.0, CD.drawn_opening_block(door, 900.0, nil, 20.0)["frame_depth"], "an implausible wall is ignored"
    error = assert_raises(ArgumentError) { CD.drawn_opening_block(door, 3400.0) }
    assert_match(/800–3000/, error.message)
  end

  def test_typed_endpoint_ignores_a_jamb_at_the_previous_cursor_position
    tool = CD::DrawOpeningTool.new(CD.block_by_id("custom_door"))
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(1000, 0), jamb_at(1000, 200))
    assert_equal 200, tool.frame_depth
    tool.onUserText("970", @view)
    assert_nil tool.frame_depth
    assert_equal CD::OPENING_FRAME_DEPTH, tool.instance_variable_get(:@block)["frame_depth"]
  end

  def test_rotated_jambs_at_both_depth_limits
    [[50, 1], [400, 3]].each do |depth, degrees|
      angle = degrees * Math::PI / 180
      at = FakeVertex.new(mm_point(0, 0))
      far = FakeVertex.new(mm_point(-depth * Math.sin(angle), depth * Math.cos(angle)))
      tool = CD::DrawOpeningTool.new(CD.block_by_id("custom_door"))
      click_at(tool, at.position, FakeCorner.new([FakeEdge.new(at, far)]))
      click_at(tool, mm_point(1000 * Math.cos(angle), 1000 * Math.sin(angle)))
      assert_equal depth, tool.frame_depth
    end
  end

  def test_steep_edge_does_not_override_the_plan_jamb
    vertex = jamb_at(0, 200)
    raised = FakeVertex.new(Geom::Point3d.new(0, -75 * CD::MM, 1000 * CD::MM))
    vertex.edges << FakeEdge.new(vertex.edges.first.start, raised)
    tool = CD::DrawOpeningTool.new(CD.block_by_id("custom_door"))
    click_at(tool, mm_point(0, 0), vertex)
    click_at(tool, mm_point(1000, 0))
    assert_equal 200, tool.frame_depth
    assert_equal 1, tool.send(:band_side)
  end

  def test_two_jamb_clicks_measure_flip_and_place_a_door
    tool = CD.draw_opening_request({ "id" => "custom_door" })
    assert_instance_of CD::DrawOpeningTool, tool
    assert_equal :first, tool.stage
    click_at(tool, mm_point(0, 0), jamb_at(0, 150))
    assert_equal :second, tool.stage
    Sketchup::InputPoint.next_position = mm_point(912, 0)
    tool.onMouseMove(0, 20, 10, @view)
    assert_in_delta 912.0, tool.width_mm, 1e-6
    assert_equal "Door 912", tool.block["name"]
    click_at(tool, mm_point(912, 0), jamb_at(912, 150))
    assert_equal :adjust, tool.stage
    assert_equal 150.0, tool.frame_depth, "the jamb line sets the wall thickness"
    assert_equal 1, tool.band_side, "the frame goes to the wall's side of the line"

    tool.onKeyDown(VK_LEFT, false, 0, @view)
    assert tool.hinge_right
    tool.onKeyDown(VK_DOWN, false, 0, @view)
    assert tool.swing_near
    tool.onKeyDown(VK_UP, false, CONSTRAIN_MODIFIER_MASK, @view)
    assert tool.band_flipped
    assert_equal(-1, tool.band_side)
    tool.onKeyDown(VK_UP, false, CONSTRAIN_MODIFIER_MASK, @view)

    # With the hinge swapped the block's origin lands on the far jamb.
    hinge = Geom::Point3d.new(0, 0, 0).transform(tool.transformation)
    assert_in_delta 912 * CD::MM, hinge.x, 1e-6

    tool.draw_ghost(@view)
    screen = @view.draw_calls.select { |call| call[0] == :screen }
    assert_operator screen.length, :>=, 2, "the line and the door preview both draw"
    assert(screen.any? { |call| call[2].length > 2 }, "the door's own lines are part of it")
    assert_empty @view.draw_calls.reject { |call| %i[screen points text].include?(call[0]) },
                 "nothing is drawn in the model, where a floor face could hide it"

    assert tool.onKeyDown(13, false, 0, @view), "Enter places the preview"
    instance = @model.active_entities.instances.last
    refute_nil instance, "the door is placed"
    # Definitions keep their origin at the block centre; the instance moves
    # it back so the door's own corner sits on the drawn line.
    centre = CD.insertion_point_for(tool.block)
    origin = Geom::Point3d.new(0, 0, 0).transform(instance.transformation)
    expected = CD.pt(centre[0], centre[1]).transform(tool.transformation)
    assert_in_delta expected.x, origin.x, 1e-6
    assert_in_delta expected.y, origin.y, 1e-6
    assert_equal "Door 912", instance.definition.name.sub(/\A.*?(Door 912).*\z/, '\1')
    assert_equal 912, Sketchup.read_default(CD::PREF_KEY, "custom_door"), "the Door… card remembers the drawn width"
    assert_nil @model.selected_tools.last, "one-shot drawing ends after placing"
  end

  def test_typed_width_and_escape_step_back
    tool = CD.draw_opening_request({ "id" => "custom_window" })
    click_at(tool, mm_point(0, 0))
    Sketchup::InputPoint.next_position = mm_point(500, 0)
    tool.onMouseMove(0, 20, 10, @view)
    tool.onUserText("1200", @view)
    assert_equal :adjust, tool.stage
    assert_equal "Window 1200", tool.block["name"]
    assert_equal CD::OPENING_FRAME_DEPTH, tool.frame_depth || CD::OPENING_FRAME_DEPTH, "no jamb, default frame depth"
    tool.onCancel(0, @view)
    assert_equal :first, tool.stage, "Esc starts the opening again"
    tool.onCancel(0, @view)
    assert_nil @model.selected_tools.last, "a second Esc ends drawing"
  end

  def test_shift_locks_an_angled_draw_line_until_released
    tool = CD.draw_request({ "id" => "piano_grand" })
    click_at(tool, mm_point(100, 200))
    move_to(tool, mm_point(700, 1000))
    tool.onKeyDown(CONSTRAIN_MODIFIER_KEY, 1, 0, @view)
    move_to(tool, mm_point(1700, 1500), CONSTRAIN_MODIFIER_MASK)
    assert_in_delta 2000, tool.width_mm, 1e-6
    assert_empty @model.active_entities.instances

    tool.onKeyUp(CONSTRAIN_MODIFIER_KEY, 1, 0, @view)
    assert_in_delta Math.sqrt(1600**2 + 1300**2), tool.width_mm, 1e-6
    move_to(tool, mm_point(700, 1000))
    tool.onKeyDown(CONSTRAIN_MODIFIER_KEY, 1, 0, @view)
    Sketchup::InputPoint.next_position = mm_point(1700, 1500)
    tool.onLButtonDown(CONSTRAIN_MODIFIER_MASK, 20, 10, @view)
    assert_equal :adjust, tool.stage
    assert_in_delta 2000, tool.width_mm, 1e-6
    endpoint = CD.pt(2000, tool.block["d"]).transform(tool.transformation)
    assert_in_delta 1300, endpoint.x / CD::MM, 1e-6
    assert_in_delta 1800, endpoint.y / CD::MM, 1e-6
  end

  def test_shift_uses_each_wall_corner_as_a_new_anchor
    tool = CD.draw_request({ "id" => "wall" })
    click_at(tool, mm_point(0, 0))
    move_to(tool, mm_point(1500, 0))
    move_to(tool, mm_point(2100, 300), CONSTRAIN_MODIFIER_MASK)
    assert_in_delta 2100, tool.width_mm, 1e-6
    tool.onLButtonDown(CONSTRAIN_MODIFIER_MASK, 10, 10, @view)
    move_to(tool, mm_point(2100, 1000), CONSTRAIN_MODIFIER_MASK)
    move_to(tool, mm_point(2450, 1200), CONSTRAIN_MODIFIER_MASK)
    tool.onUserText("2000", @view)
    tool.onReturn(@view)

    walls = @model.active_entities.instances
    assert_equal 2, walls.length
    assert_in_delta 0, walls[0].transformation.xaxis.y, 1e-6
    assert_in_delta 0, walls[1].transformation.xaxis.x, 1e-6
    assert_in_delta 1, walls[1].transformation.xaxis.y, 1e-6
  end

  def test_double_click_at_the_endpoint_places_the_block
    tool = CD.draw_request({ "id" => "piano_grand" })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(1400, 0)) # First click of the double-click.
    assert_equal :adjust, tool.stage
    assert_empty @model.active_entities.instances
    tool.onLButtonDoubleClick(0, 10, 10, @view)
    assert_equal 1, @model.active_entities.instances.length
    tool.onLButtonDoubleClick(0, 10, 10, @view)
    assert_equal 1, @model.active_entities.instances.length
    assert_nil @model.selected_tools.last
  end

  def test_double_click_finishes_the_wall_at_its_last_corner
    tool = CD.draw_request({ "id" => "wall" })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(2000, 0))
    click_at(tool, mm_point(2000, 1500))
    tool.onLButtonDoubleClick(0, 10, 10, @view)
    assert_equal 2, @model.active_entities.instances.length
    tool.onLButtonDoubleClick(0, 10, 10, @view)
    assert_equal 2, @model.active_entities.instances.length
    assert_nil @model.selected_tools.last
  end

  def test_double_click_adds_a_wall_endpoint_when_no_mouse_down_precedes_it
    tool = CD.draw_request({ "id" => "wall" })
    click_at(tool, mm_point(0, 0))
    move_to(tool, mm_point(1000, 0))
    Sketchup::InputPoint.next_position = mm_point(2000, 400)
    tool.onLButtonDoubleClick(CONSTRAIN_MODIFIER_MASK, 30, 10, @view)
    walls = @model.active_entities.instances
    assert_equal 1, walls.length
    assert_in_delta 0, walls.first.transformation.xaxis.y, 1e-6
    assert_nil @model.selected_tools.last
  end

  def test_an_impossible_gap_is_reported_and_not_placed
    tool = CD.draw_opening_request({ "id" => "custom_door" })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(3400, 0))
    assert_equal :second, tool.stage, "the second click is refused"
    assert_match(/3400 mm gap/, tool.error)
    assert_match(/3400 mm gap/, tool.status_payload["error"])
    assert_empty @model.active_entities.instances
  end

  # Closets lay their back along the drawn line; Up/Down moves the body to
  # the other side and the placed block's back still sits on the line.
  def test_a_closet_is_drawn_with_its_back_on_the_line
    tool = CD.draw_request({ "id" => "custom_closet_run" })
    assert_equal "run", tool.kind
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(2400, 0))
    assert_equal :adjust, tool.stage
    assert_equal 2400, tool.block["w"]
    depth = tool.block["d"].to_f
    back = CD.pt(0, depth).transform(tool.transformation)
    front = CD.pt(0, 0).transform(tool.transformation)
    assert_in_delta 0.0, back.y, 1e-6, "the back runs along the line"
    assert_in_delta depth * CD::MM, front.y, 1e-6, "the body goes to the left of the line"
    tool.onKeyDown(VK_DOWN, false, 0, @view)
    assert_in_delta(-depth * CD::MM, CD.pt(0, 0).transform(tool.transformation).y, 1e-6, "Up/Down moves it across")
    tool.onReturn(@view)
    refute_empty @model.active_entities.instances
    assert_equal 2400, Sketchup.read_default(CD::PREF_KEY, "custom_closet_run")
  end

  # Walls are drawn corner by corner: draw, stop, turn, draw on. Each side
  # is placed as its own straight wall, cut on the mitre so neighbours meet;
  # a typed length fixes a side, Backspace removes a corner, T changes the
  # thickness, Enter finishes and clicking the start point closes a box.
  def test_a_wall_is_drawn_corner_by_corner_as_separate_walls
    tool = CD.draw_request({ "id" => "wall", "configuration" => { "construction" => "outline" } })
    assert_equal "wall", tool.kind
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(3000, 0))
    Sketchup::InputPoint.next_position = mm_point(3000, 900)
    tool.onMouseMove(0, 20, 10, @view)
    tool.onUserText("2000", @view)
    click_at(tool, mm_point(1000, 2000))
    assert_equal 4, tool.status_payload["corners"]
    tool.onKeyDown(8, false, 0, @view)
    assert_equal 3, tool.status_payload["corners"], "Backspace removes the last corner"
    tool.onKeyDown(VK_DOWN, false, 0, @view)
    assert_equal(-1, tool.band_side)
    tool.onKeyDown(VK_DOWN, false, 0, @view)
    tool.onKeyDown(84, false, 0, @view)
    assert_equal 100, tool.status_payload["thickness"], "T cycles 200 -> 100"
    tool.onReturn(@view)
    walls = @model.active_entities.instances
    assert_equal 2, walls.length, "one straight wall per side"
    assert(walls.all? { |w| w.definition.name.include?("Wall 100") })
  end

  def test_clicking_the_start_point_closes_a_box
    tool = CD.draw_request({ "id" => "wall", "dimensions" => { "depth" => "150" } })
    [[0, 0], [4000, 0], [4000, 3000], [0, 3000], [0, 0]].each { |x, y| click_at(tool, mm_point(x, y)) }
    assert_equal 4, @model.active_entities.instances.length, "four walls make the box"
    # Opposite sides are the same wall, so they share one definition.
    assert_equal 2, @model.active_entities.instances.map(&:definition).uniq.length
  end

  # Neighbouring pieces meet on the mitre: the outer faces of two walls at
  # a corner end at the same point.
  def test_wall_pieces_meet_on_the_mitre
    source = CD.block_by_id("wall")
    pieces = CD.wall_segment_blocks(source, [[0, 0], [3000, 0], [3000, 2000]], 1, CD.configuration_for(source), false, 200.0)
    assert_equal 2, pieces.length
    first, corner0, angle0, shift0 = pieces[0]
    second, corner1, angle1, shift1 = pieces[1]
    assert_equal [0.0, 90.0], [angle0.round(6), angle1.round(6)]
    assert_equal [3000.0, 200.0], [first["w"].round(6), first["d"].round(6)]
    outer_face = first["prims"].find { |p| p[0] == "l" && p[-1] == "normal" && p[2].round(6) == 200.0 && p[4].round(6) == 200.0 }
    assert_equal 2800.0, [outer_face[1], outer_face[3]].max.round(6), "the first wall's outer face stops at the mitre"
    assert_equal [2000.0, 200.0], [second["w"].round(6), second["d"].round(6)]
    outer_face = second["prims"].find { |p| p[0] == "l" && p[-1] == "normal" && p[2].round(6) == 200.0 && p[4].round(6) == 200.0 }
    assert_equal 200.0, [outer_face[1], outer_face[3]].min.round(6), "the second one's starts on it"
    assert_equal [[0, 0], [3000, 0]], [corner0, corner1]
    assert_equal [0.0, 0.0], shift0.map { |v| v.round(6) }
  end

  # Stretched blocks (a fixed window, lockers) are rebuilt at the drawn
  # length and keep their depth.
  def test_windows_and_wall_units_follow_the_drawn_length
    [["window_fixed", 900, 100], ["window_slider", 2400, 100], ["lockers", 1800, 500], ["hedge", 5000, 600]].each do |id, length, depth|
      tool = CD.draw_request({ "id" => id })
      click_at(tool, mm_point(0, 0))
      click_at(tool, mm_point(length, 0))
      assert_equal :adjust, tool.stage, id
      assert_equal [length, depth], [tool.block["w"].round, tool.block["d"].round], id
    end
  end

  # A depth typed in the Adjust sheet goes with Draw: the line sets the
  # length, the sheet the depth.
  def test_draw_keeps_the_depth_edited_in_the_sheet
    tool = CD.draw_request({ "id" => "custom_wardrobe", "dimensions" => { "width" => "2000", "depth" => "450" } })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(2400, 0))
    assert_equal [2400, 450], [tool.block["w"].round, tool.block["d"].round]
  end
end
