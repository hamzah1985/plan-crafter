# frozen_string_literal: true
require_relative "test_helper"
require "json"

# Bugs found by the September 2026 audits, each pinned by the behaviour a
# user would see. Every test here failed before its fix.
class RegressionsTest < Minitest::Test
  CD = Demchenko::CadDrawer

  def setup
    Sketchup.reset_runtime!
    @model = Sketchup::Test::Model.new
    Sketchup.active_model = @model
    @view = @model.active_view
    @scripts = []
    scripts = @scripts
    @dialog = Object.new
    @dialog.define_singleton_method(:execute_script) { |script| scripts << script; true }
    CD.instance_variable_set(:@dialog, @dialog)
  end

  def teardown
    CD.instance_variable_set(:@dialog, nil)
  end

  def mm_point(x, y)
    Geom::Point3d.new(x * CD::MM, y * CD::MM, 0)
  end

  def click_at(tool, point)
    Sketchup::InputPoint.next_position = point
    tool.onMouseMove(0, 10, 10, @view)
    tool.onLButtonDown(0, 10, 10, @view)
  end

  def max_x(block)
    CD.segment_coords_for(block).flat_map { |s| [s[0], s[2]] }.max
  end

  def test_custom_dimension_placement_keeps_the_catalog_card_for_status_and_recents
    CD::BLOCKS.select { |b| b['custom'] && CD.dialog_block(b).key?('dimensions') }.each do |card|
      CD.dimension_callback({'id' => card['id'], 'dimensions' => {}}, 'place')
      tool = @model.selected_tools.last
      assert_instance_of CD::PlaceTool, tool
      assert_equal card['id'], tool.status_payload['id'], 'The dock must track the selected catalog card'
      click_at(tool, mm_point(0, 0))
      assert_equal card['id'], CD.recents.first, 'Recent must resolve to a card in the library'
    end
  end

  # --- Current Model -----------------------------------------------------

  # Catalog sizes are Integers and a block read back from the model has
  # Floats; the two used to hash differently, so every placed built-in came
  # back as "— Edited" loose lines and placing it again made a new definition.
  def test_a_placed_built_in_comes_back_unedited
    chair = CD.block_by_id("chair")
    CD.definition_for(chair)
    current = CD.current_model_blocks.first
    refute_match(/Edited/, current["name"])
    assert_equal chair["prims"].map(&:first), current["prims"].map(&:first), "its own primitives, not loose lines"
    CD.definition_for(current)
    assert_equal 1, @model.definitions.size, "placing it again reuses the definition"
    CD.definition_for(CD.resized_block(CD.block_by_id("chair"), { "width" => 500 }))
    assert_equal 2, @model.definitions.size, "a resized copy is a definition of its own"
  end

  def test_model_cards_with_matching_geometry_place_their_own_definition
    chair = CD.block_by_id("chair")
    first = CD.definition_for(chair)
    second = @model.definitions.add("Another chair")
    CD.mark_definition(second, chair, CD.geometry_key(chair))
    CD.definition_segments(first).each { |a, b| second.entities.add_line(a, b) }
    cards = CD.current_model_blocks
    assert_equal 2, cards.map { |card| card["id"] }.uniq.length
    assert_same first, CD.definition_for(cards[0])
    assert_same second, CD.definition_for(cards[1])
    assert_equal 2, @model.definitions.size
  end

  def test_erased_definition_disappears_from_current_model_and_focus_sync
    rectangle = {"id"=>"my_desk", "name"=>"Desk", "cat"=>"office", "w"=>100, "d"=>60, "prims"=>[["r",0,0,100,60]]}
    block = CD.definition_for(CD.sanitize_user_block(rectangle, "my_blocks"))
    state = CD.library_state
    assert_equal 1, state["currentModel"].length
    block.entities.lines.clear
    assert_empty CD.current_model_blocks
    assert_empty CD.library_state["currentModel"]
  end

  def test_renamed_saved_block_places_with_its_new_name
    original = CD.sanitize_user_block(CD.block_by_id("chair").merge("id"=>"my_chair"), "my_blocks")
    first = CD.definition_for(original)
    renamed = CD.definition_for(original.merge("name"=>"Studio chair"))
    refute_same first, renamed
    assert_equal "Studio chair", JSON.parse(renamed.get_attribute(CD::PREF_KEY,"block_json"))["name"]
  end

  def test_large_export_fits_the_import_limit_and_preserves_every_block
    require "tmpdir"
    lines = Array.new(5000) { |y| ["l",0,y,100,y] }
    blocks = Array.new(25) do |i|
      {"id"=>"my_pattern_#{i}", "cat"=>"living", "name"=>"Pattern #{i}", "source"=>"my_blocks",
       "w"=>100, "d"=>5000, "prims"=>lines}
    end
    Dir.mktmpdir do |dir|
      path = File.join(dir, "patterns.json")
      CD.stub(:library_map, {"my_blocks"=>blocks}) do
        CD.stub(:library_sources, [{"id"=>"my_blocks","name"=>"Patterns"}]) do
          assert_equal path, CD.export_pack("my_blocks", path)
        end
      end
      assert_operator File.size(path), :<=, CD::MAX_PACK_BYTES
      imported = CD.import_pack(path).fetch("blocks")
      assert_equal blocks.map { |b| b["name"] }, imported.map { |b| b["name"] }
      imported.each { |b| assert_equal lines, b["prims"] }
    end
  end

  def test_long_imported_ids_survive_preference_round_trip
    require "tmpdir"
    blocks = %w[one two].map { |suffix| CD.block_by_id("chair").merge("id"=>"w"*50+suffix, "name"=>suffix) }
    Dir.mktmpdir do |dir|
      path = File.join(dir, "chairs.json")
      File.write(path, JSON.generate("format"=>CD::PACK_FORMAT, "schema"=>1, "name"=>"Chairs", "blocks"=>blocks))
      pack = CD.import_pack(path)
      ids = pack.fetch("blocks").map { |block| block["id"] }
      assert_equal 2, ids.uniq.size
      assert_equal ids, CD.packs.first.fetch("blocks").map { |block| block["id"] }
      assert_equal %w[one two], ids.map { |id| CD.catalog_block_by_id(id)["name"] }
    end
  end

  def test_saved_line_remains_adjustable_at_its_original_depth
    @model.active_entities.add_line(CD.pt(0,0),CD.pt(5000,0))
    def @model.selection; active_entities.to_a; end
    block = CD.block_from_selection(@model)
    CD.save_my_blocks([block])
    adjusted = CD.dimension_request("id"=>block["id"], "dimensions"=>{"width"=>"4000"})
    assert_equal [4000,0.001], adjusted.values_at("w","d")
  end

  def test_saved_back_anchor_and_adjusted_placement_use_the_saved_point
    definition = CD.definition_for(CD.block_by_id("chair"))
    @model.active_entities.add_instance(definition, Geom::Transformation.new)
    def @model.selection; active_entities.to_a; end
    saved = CD.block_from_selection(@model, {"insertion"=>"back"})
    assert_equal [saved["w"]/2, saved["d"]], saved["insert"]
    CD.save_my_blocks([saved])
    CD.dimension_callback({"id"=>saved["id"], "dimensions"=>{"width"=>"1200"}}, "place")
    tool = @model.selected_tools.last
    assert_equal "insertion", tool.anchor
    assert_equal [600,saved["d"]], tool.instance_variable_get(:@block)["insert"]
  end

  def test_door_hinge_places_the_swing_pivot_on_the_cursor
    door = CD.block_by_id("door_900")
    tool = CD::PlaceTool.new(door, {"anchor"=>"hinge"})
    target = CD.pt(130,170)
    click_at(tool, target)
    x,y = CD.insertion_point_for(door)
    pivot = door["prims"].find { |prim| prim.first=="a" }
    placed = CD.pt(pivot[1]-x,pivot[2]-y).transform(@model.active_entities.instances.last.transformation)
    assert_in_delta 0, target.distance(placed), 1e-8
  end

  def test_replacement_commits_once_even_when_preferences_fail
    original = CD.definition_for(CD.block_by_id("chair"))
    instance = @model.active_entities.add_instance(original, Geom::Transformation.new)
    def @model.selection; active_entities.to_a; end
    CD.stub(:record_recent, lambda { |_| raise IOError, "Preferences unavailable" }) do
      assert_equal 1, CD.replace_request("id"=>"sofa_3")
    end
    refute_same original, instance.definition
    assert_equal 1, @model.operations.count { |op| op.first == :commit }
  end

  def test_custom_replacement_uses_its_remembered_width_inside_a_scaled_parent
    @model.edit_transform = Geom::Transformation.scaling(ORIGIN, 2, 2, 1)
    old = CD.definition_for(CD.block_by_id("chair"))
    item = @model.active_entities.add_instance(old, Geom::Transformation.new)
    def @model.selection; active_entities.to_a; end
    Sketchup.write_default(CD::PREF_KEY, "custom_wardrobe", 2200)
    assert_equal 1, CD.replace_request("id"=>"custom_wardrobe")
    block = JSON.parse(item.definition.get_attribute(CD::PREF_KEY, "block_json"))
    assert_equal 2200, block["w"]
    tr = @model.edit_transform * item.transformation
    assert_in_delta 2200, CD.pt(0,0).transform(tr).distance(CD.pt(2200,0).transform(tr))/CD::MM, 0.001
  end

  def test_retained_overlay_done_preserves_the_new_active_tool
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.activate
    replacement = Object.new
    @model.select_tool(replacement)
    CD.stub(:placement_overlay_active?, true) { tool.deactivate(@model.active_view) }
    tool.perform_action("done")
    assert_same replacement, @model.selected_tools.last
  end

  def test_native_audit_requires_every_geometry_variant_and_refuses_an_open_group
    require_relative 'native_catalog_audit'
    require_relative 'native_catalog_ui_audit'
    audit = PlanCrafterCatalogAudit
    cards = [{"id"=>"chair"}, {"id"=>"custom_window","custom"=>true}]
    entries = cards.flat_map do |card|
      labels = card["custom"] ? %w[default minimum maximum simple resized] : %w[default simple resized]
      labels.map { |label| {"id"=>card["id"],"variant"=>label,"passed"=>true} }
    end
    assert audit.geometry_complete?(cards,entries)
    refute audit.geometry_complete?(cards,[])
    entries.each_index { |i| refute audit.geometry_complete?(cards, entries.reject.with_index { |_,j| j==i }) }
    root = Object.new
    @model.define_singleton_method(:path) { "" }
    @model.define_singleton_method(:entities) { root }
    error = assert_raises(RuntimeError) { audit.ui_start }
    assert_match(/editing context/,error.message)
    assert_empty @model.operations
    assert_empty @model.active_entities.instances
  end

  def test_a_definition_keyed_the_old_float_way_is_still_recognised
    chair = CD.block_by_id("chair")
    defn = CD.definition_for(chair)
    defn.set_attribute(CD::PREF_KEY, "geometry_key", CD.geometry_key(chair, true))
    refute_match(/Edited/, CD.current_model_blocks.first["name"])
  end

  def test_an_edited_current_model_block_keeps_its_lines_when_resized
    definition = CD.definition_for(CD.resized_block(CD.block_by_id("sofa_2"), {}))
    definition.entities.add_line(CD.pt(100, 100), CD.pt(200, 200))
    current = CD.current_model_blocks.first
    assert_match(/Edited/, current["name"])

    [1.0, 2.0].each do |scale|
      resized = CD.resized_block(current, { "width" => current["w"] * scale })
      expected = CD.scale_primitives(current["prims"], scale, 1.0, current)
      assert_equal CD.segment_set(expected), CD.segment_set(resized["prims"]),
                   "resizing must use the edited linework, including an unchanged size"
    end
  end

  def test_a_current_model_card_does_not_reuse_a_definition_changed_since_loading
    definition = CD.definition_for(CD.block_by_id("chair"))
    current = CD.current_model_blocks.first
    definition.entities.add_line(CD.pt(100, 100), CD.pt(200, 200))

    placed = CD.definition_for(current)
    refute_same definition, placed
    assert CD.definition_geometry_matches?(placed, current)
    refute CD.definition_geometry_matches?(definition, CD.block_by_id("chair"))
  end

  def test_an_edited_current_model_definition_is_reused_only_until_it_changes_again
    definition = CD.definition_for(CD.block_by_id("chair"))
    definition.entities.add_line(CD.pt(100, 100), CD.pt(200, 200))
    current = CD.current_model_blocks.first
    assert_match(/Edited/, current["name"])
    assert_same definition, CD.definition_for(current), "reuse the edited geometry the card actually shows"

    definition.entities.add_line(CD.pt(100, 200), CD.pt(200, 100))
    placed = CD.definition_for(current)
    refute_same definition, placed
    assert CD.definition_geometry_matches?(placed, current)
  end

  # --- Resizing ------------------------------------------------------------

  def test_resizing_an_opening_twice_draws_the_new_width
    door = CD.block_by_id("door_1000")
    once = CD.resized_block(door, { "width" => 700 })
    twice = CD.resized_block(once, { "width" => 900 })
    assert_in_delta 900, max_x(twice), 0.001, "the old 700 mm linework must not come back"
    assert_equal "Door 900", twice["name"], "named after its new size"
  end

  def test_adjust_and_draw_share_custom_run_width_limits
    %w[wardrobe sliding_door].each do |base|
      card = CD.block_by_id("custom_#{base}")
      spec = CD::CUSTOM_BASES.fetch(base)
      [spec['min'] - 1, spec['max'] + 1, 7000].each do |width|
        assert_raises(ArgumentError) { CD.dimension_request('id'=>card['id'], 'dimensions'=>{'width'=>width}) }
        assert_raises(ArgumentError) { CD.drawn_block(card, width) }
      end
      [spec['min'], spec['max']].each do |width|
        edited = CD.dimension_request('id'=>card['id'], 'dimensions'=>{'width'=>width})
        assert_equal width, edited['w']
        assert_equal width, CD.drawn_block(card, width)['w']
      end
    end
  end

  def test_resized_counter_name_agrees_with_its_stool_inventory
    block = CD.resized_block(CD.block_by_id("bar_counter_4"), {"width"=>1800})
    assert_equal 3, block["set_items"]["bar_stool"]
    assert_equal "Bar Counter + 3 Stools", block["name"]
  end

  def test_blocks_named_after_their_size_are_renamed
    assert_equal "Sliding Window 2000", CD.block_by_id("window_slider")["name"]
    wardrobe = CD.dimension_request("id" => "custom_wardrobe", "dimensions" => { "width" => "2500", "depth" => "600" })
    assert_equal "Sliding Wardrobe 2500", wardrobe["name"]
    bar = CD.resized_block(CD.block_by_id("scale_bar"), { "width" => 5500 })
    assert_equal "Scale Bar 5.5 m", bar["name"]
    ticks = bar["prims"].select { |p| p[0] == "l" && p[1] == p[3] }.map { |p| p[1].round }
    assert_equal [1000, 2000, 3000, 4000, 5000], ticks, "divisions stay on true metres"
  end

  def test_door_width_is_read_in_the_model_unit
    @model.options["UnitsOptions"]["LengthUnit"] = 0 # inches
    block = CD.dimension_request("id" => "bath_square_2000", "dimensions" => { "width" => "78.74", "depth" => "78.74" },
                                 "configuration" => { "door_width" => "31.5" })
    assert_in_delta 800.1, block["configuration"]["door_width"], 0.01
  end

  def test_blank_options_get_the_fields_own_message
    error = assert_raises(ArgumentError) { CD.resized_block(CD.block_by_id("dining_4"), {}, { "seats" => nil }) }
    assert_match(/Chair count must be/, error.message)
  end

  def test_a_square_oval_table_is_refused_with_a_reason
    error = assert_raises(ArgumentError) do
      CD.resized_block(CD.block_by_id("dining_4"), { "width" => 1200, "depth" => 1200 }, { "shape" => "oval", "ends" => "on" })
    end
    assert_match(/longer than it is deep/, error.message)
  end

  def test_two_chairs_can_sit_one_at_each_end
    table = CD.block_by_id("dining_4")
    on = CD.resized_block(table, {}, { "seats" => 2, "ends" => "on" })
    off = CD.resized_block(table, {}, { "seats" => 2, "ends" => "off" })
    refute_equal on["prims"], off["prims"]
  end

  def test_a_wall_flush_living_set_part_stays_on_its_wall
    set = CD.block_by_id("living_set_corner_280")
    wider = CD.resized_block(set, { "width" => 3800, "depth" => set["d"] })
    assert_in_delta 0, CD.segment_coords_for(wider).flat_map { |s| [s[0], s[2]] }.min, 0.001
  end

  def test_a_shallow_pocket_door_keeps_its_arrow_inside
    [50, 70].each do |depth|
      door = CD.pocket_door_block(800, 40, depth)
      assert_operator CD.segment_coords_for(door).flat_map { |s| [s[1], s[3]] }.max, :<=, depth + 1.0e-6
    end
  end

  # --- Guides and sizes -----------------------------------------------------

  def test_door_swing_guides_trace_only_swings
    sofa = CD.resized_block(CD.block_by_id("sofa_2"), {}, { "clearance" => "swing" })
    assert_empty CD.clearance_coords(sofa), "cushion arcs are not swings"
    door = CD.resized_block(CD.block_by_id("door_900"), {}, { "clearance" => "swing" })
    refute_empty CD.clearance_coords(door)
  end

  def test_size_chips_suit_their_cards
    assert_empty CD.standard_sizes(CD.block_by_id("crib")), "mattress sizes are for beds"
    assert_equal [1800, 2400, 3000], CD.standard_sizes(CD.custom_card("sliding_door")).map { |s| s["dimensions"]["width"] }
    sofa = CD.standard_sizes(CD.block_by_id("sofa_2"))
    assert_equal 1500, sofa.first["dimensions"]["width"], "the card's own size is a chip"
    assert(CD.standard_sizes(CD.custom_card("wardrobe")).all? { |s| s["numeric"] }, "size-named chips are written in the model unit")
  end

  def test_thousands_are_not_decimals_where_the_decimal_mark_is_a_point
    assert_in_delta 1400.0, CD.parse_display_length("1,400"), 1.0e-9
    assert_in_delta 1.5, CD.parse_display_length("1,5"), 1.0e-9
  end

  def test_a_custom_width_that_is_not_a_number_is_refused
    assert_raises(ArgumentError) { CD.normalized_custom_width(CD.block_by_id("custom_door"), "abc") }
  end

  def test_duplicate_ids_in_a_pack_are_made_unique
    blocks = CD.unique_block_ids([{ "id" => "a" }, { "id" => "a" }, { "id" => "a" }])
    assert_equal %w[a a_2 a_3], blocks.map { |b| b["id"] }
  end

  # The widest bed each planting accepts is the one at its plant limit,
  # where a cost set below the real segments per plant overran the budget.
  def test_garden_beds_stay_within_their_segment_budget
    bed = CD.block_by_id("garden_bed_linear")
    %w[shrubs mixed].each do |planting|
      build = lambda do |width|
        CD.resized_block(bed, { "width" => width, "depth" => bed["d"] }, { "planting" => planting, "spacing" => 500 })
      rescue ArgumentError
        nil
      end
      low = 1000; high = 200_000
      while high - low > 100
        mid = (low + high) / 2
        build.call(mid) ? low = mid : high = mid
      end
      assert_operator CD.segment_coords_for(build.call(low)).length, :<=, CD::GARDEN_SEGMENT_BUDGET, planting
    end
  end

  # --- Walls -----------------------------------------------------------------

  def test_corners_that_cannot_be_mitred_are_refused
    wall = CD.block_by_id("wall")
    options = CD.configuration_for(wall)
    { [[0, 0], [3000, 0], [1000, 0]] => /sharp/, [[0, 0], [100, 0], [100, 100]] => /too short/ }.each do |pts, message|
      error = assert_raises(ArgumentError) { CD.wall_segment_blocks(wall, pts, 1, options, false, 200.0) }
      assert_match message, error.message
    end
  end

  # Editing one placed piece used to rebuild it as a plain straight wall,
  # squaring off the mitre it shares with its neighbour.
  def test_an_edited_wall_piece_keeps_its_mitre
    wall = CD.block_by_id("wall")
    piece = CD.wall_segment_blocks(wall, [[0, 0], [3000, 0], [3000, 3000]], 1, CD.configuration_for(wall), false, 200.0)[0][0]
    saved = JSON.parse(JSON.generate(CD.persistable_block(piece)))
    thinner = CD.resized_block(saved, { "depth" => 150 })
    outer = thinner["prims"].find { |p| p[0] == "l" && p[2].round(6) == 150.0 && p[4].round(6) == 150.0 }
    assert_equal 2850.0, [outer[1], outer[3]].max.round(6), "the outer face still stops on the mitre"
    assert_equal "Wall 150", thinner["name"]
    assert_equal 3000.0, CD.edit_dimensions(thinner)["width"], "its width is the clicked length"
  end

  def test_a_box_typed_back_to_its_start_closes
    tool = CD.draw_request({ "id" => "wall" })
    click_at(tool, mm_point(0, 0))
    # The cursor gives each side's direction; the typed length its size.
    [[1, 0, 4000], [4000, 1, 3000], [3999, 3000, 4000], [0, 2999, 3000]].each do |x, y, length|
      Sketchup::InputPoint.next_position = mm_point(x, y)
      tool.onMouseMove(0, 10, 10, @view)
      tool.onUserText(length.to_s, @view)
    end
    assert_equal 4, @model.active_entities.instances.length, "four walls, closed on the first corner"
  end

  # Closing this sliver would turn back on itself at the first corner; the
  # close fails, and the run is left open rather than closing on Enter.
  def test_a_failed_close_does_not_close_the_next_finish
    tool = CD.draw_request({ "id" => "wall" })
    [[0, 0], [3000, 0], [3000, 100], [0, 0]].each { |x, y| click_at(tool, mm_point(x, y)) }
    assert_empty @model.active_entities.instances
    assert_match(/sharp/, tool.error.to_s)
    refute tool.instance_variable_get(:@closed)
  end

  # --- Draw tool ------------------------------------------------------------

  def test_a_length_too_short_to_draw_changes_nothing
    tool = CD.draw_request({ "id" => "custom_door" })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(900, 0))
    capture_io { tool.onUserText("40", @view) }
    assert_equal 900, tool.status_payload["width"], "the status keeps the size that will be placed"
  end

  def test_a_finished_tool_does_not_announce_itself_again
    tool = CD.draw_request({ "id" => "custom_door" })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(900, 0))
    tool.perform_action("done")
    last = @scripts.reverse.find { |script| script.start_with?("CD.updatePlacement(") }
    refute_nil last
    refute_match(/"active":true/, last, "the dialog must not be told it is still drawing")
  end

  def test_a_second_enter_places_nothing_more
    tool = CD.draw_request({ "id" => "custom_door" })
    click_at(tool, mm_point(0, 0))
    click_at(tool, mm_point(900, 0))
    tool.onKeyDown(13, false, 0, @view)
    tool.onReturn(@view)
    assert_equal 1, @model.active_entities.instances.length
  end
end
