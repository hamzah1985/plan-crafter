# frozen_string_literal: true
require_relative "test_helper"
require "tmpdir"

class MainTest < Minitest::Test
  CD = Demchenko::CadDrawer

  def setup
    Sketchup.reset_runtime!
    CD.instance_variable_set(:@dialog, nil)
    CD.instance_variable_set(:@placement_tool, nil)
    CD.instance_variable_set(:@placement_status_dialog, nil)
    CD.instance_variable_set(:@last_placement_status, nil)
  end

  def test_block_by_id
    assert_equal "Bed + Nightstands", CD.block_by_id("bed_queen")["name"]
    assert_nil CD.block_by_id("nope")
  end

  def test_segments_come_in_pairs
    CD::BLOCKS.each do |b|
      segs = CD.segments_for(b)
      assert segs.length > 0, "#{b['id']}: no ghost segments"
      assert_equal 0, segs.length % 2, "#{b['id']}: odd segment endpoint count"
    end
  end

  def test_segments_are_centered
    b = CD.block_by_id("dresser") # Rectangular footprint spans its nominal envelope.
    segs = CD.segments_for(b)
    xs = segs.map(&:x)
    ys = segs.map(&:y)
    half_w = b["w"] / 2.0 * CD::MM
    half_d = b["d"] / 2.0 * CD::MM
    assert_in_delta(-half_w, xs.min, 0.001)
    assert_in_delta(half_w, xs.max, 0.001)
    assert_in_delta(-half_d, ys.min, 0.001)
    assert_in_delta(half_d, ys.max, 0.001)
  end

  def test_to_num
    assert_equal 2.5, CD.to_num("2.5")
    assert_equal 0.0, CD.to_num("")
    assert_equal 800.0, CD.to_num(" 800 ")
  end

  def test_to_num_honors_locale_and_grouping_spaces
    Sketchup::RegionalSettings.decimal_separator = ","
    assert_equal 2.5, CD.to_num("2,5")
    assert_equal 1234.5, CD.to_num("1\u00a0234,5")
  end

  def test_unit_info_defaults_to_mm_without_model
    assert_equal ["mm", 1.0, 0], CD.unit_info
  end

  def test_prompt_custom_builds_and_persists_width
    card = CD.block_by_id("custom_door")
    Sketchup.set_default(CD::PREF_KEY, "custom_door", 825)
    UI.queue_inputbox([850])
    block = CD.prompt_custom(card)

    refute_nil block
    assert_equal 850, block["w"]
    assert_equal [825.0], UI.inputbox_calls.last.fetch(:defaults)
    assert_equal 850, Sketchup.read_default(CD::PREF_KEY, "custom_door")
    assert_equal [CD::PREF_KEY, "custom_door", 850], Sketchup.written_defaults.last
  end

  def test_prompt_custom_clamps_below_minimum
    spec = CD::CUSTOM_BASES.fetch("door")
    UI.queue_inputbox([spec["min"] - 100])

    block = CD.prompt_custom(CD.block_by_id("custom_door"))

    assert_equal spec["min"], block["w"]
    assert_equal spec["min"], Sketchup.read_default(CD::PREF_KEY, "custom_door")
  end

  def test_prompt_custom_clamps_above_maximum
    spec = CD::CUSTOM_BASES.fetch("door")
    UI.queue_inputbox([spec["max"] + 100])

    block = CD.prompt_custom(CD.block_by_id("custom_door"))

    assert_equal spec["max"], block["w"]
    assert_equal spec["max"], Sketchup.read_default(CD::PREF_KEY, "custom_door")
  end

  def test_prompt_custom_returns_nil_on_cancel_without_persisting
    UI.queue_inputbox(nil)

    assert_nil CD.prompt_custom(CD.block_by_id("custom_door"))
    assert_empty Sketchup.written_defaults
  end

  def test_prompt_custom_converts_localized_project_units
    Sketchup.active_model = Sketchup::Test::Model.new(length_unit: 3) # centimetres
    Sketchup::RegionalSettings.decimal_separator = ","
    UI.queue_inputbox(["82,5"])

    block = CD.prompt_custom(CD.block_by_id("custom_door"))

    assert_equal 825.0, block["w"]
    assert_equal ["Width (cm)"], UI.inputbox_calls.last.fetch(:prompts)
    assert_equal 825.0, Sketchup.read_default(CD::PREF_KEY, "custom_door")
  end

  def test_prompt_custom_preserves_exact_width_when_imperial_default_is_accepted
    Sketchup.active_model = Sketchup::Test::Model.new(length_unit: 0) # inches
    Sketchup.set_default(CD::PREF_KEY, "custom_door", 900)

    block = CD.prompt_custom(CD.block_by_id("custom_door"))

    assert_equal 900, block["w"]
    assert_equal 35.433071, UI.inputbox_calls.last.fetch(:defaults).first
    assert_equal 900, Sketchup.read_default(CD::PREF_KEY, "custom_door")
  end

  def test_categories_all_have_blocks
    CD::CATEGORIES.each do |cat_id, _name|
      assert CD::BLOCKS.any? { |b| b["cat"] == cat_id }, "empty category: #{cat_id}"
    end
  end

  def test_definition_for_returns_nil_without_an_active_model
    assert_nil CD.definition_for(CD.block_by_id("chair"))
  end

  def test_definition_geometry_match_rejects_uninspectable_entities
    definition = Struct.new(:entities).new(Object.new)

    refute CD.definition_geometry_matches?(definition, CD.block_by_id("chair"))
  end

  def test_definition_for_records_each_primitive_and_reuses_definition
    block = {
      "id" => "mixed",
      "name" => "Mixed",
      "cat" => "living",
      "w" => 100,
      "d" => 80,
      "prims" => [
        ["l", 0, 0, 100, 80],
        ["r", 10, 10, 20, 30],
        ["c", 50, 40, 5],
        ["a", 50, 40, 10, 0, 90]
      ]
    }
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model

    definition = CD.definition_for(block)

    key = CD.geometry_key(block)
    assert_equal "Plan Crafter - Mixed [#{key}]", definition.name
    assert_equal CD::DEFINITION_OWNER,
                 definition.get_attribute(CD::PREF_KEY, "owner")
    assert_equal CD::DEFINITION_SCHEMA,
                 definition.get_attribute(CD::PREF_KEY, "schema")
    assert_equal key, definition.get_attribute(CD::PREF_KEY, "geometry_key")
    assert_equal block["id"], definition.get_attribute(CD::PREF_KEY, "block_id")
    assert_equal 5, definition.entities.lines.length
    assert_equal 1, definition.entities.circles.length
    assert_equal 1, definition.entities.arcs.length
    assert_point [-50 * CD::MM, -40 * CD::MM, 0], definition.entities.lines.first.first
    assert_point [50 * CD::MM, 40 * CD::MM, 0], definition.entities.lines.first.last

    circle = definition.entities.circles.first
    assert_point [0, 0, 0], circle[0]
    assert_same Z_AXIS, circle[1]
    assert_in_delta 5 * CD::MM, circle[2], 1e-9
    assert_equal CD::ARC_SEGMENTS, circle[3]

    arc = definition.entities.arcs.first
    assert_point [0, 0, 0], arc[0]
    assert_same X_AXIS, arc[1]
    assert_same Z_AXIS, arc[2]
    assert_in_delta 10 * CD::MM, arc[3], 1e-9
    assert_in_delta 0, arc[4], 1e-9
    assert_in_delta Math::PI / 2, arc[5], 1e-9
    assert_equal CD::ARC_SEGMENTS, arc[6]

    assert_same definition, CD.definition_for(block)
    assert_equal 1, model.definitions.size
  end

  def test_definition_for_never_reuses_an_unowned_name_collision
    block = CD.block_by_id("chair")
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    name = "Plan Crafter - #{block['name']} [#{CD.geometry_key(block)}]"
    unrelated = model.definitions.add(name)

    owned = CD.definition_for(block)

    refute_same unrelated, owned
    assert CD.owned_definition?(owned)
    assert_same owned, CD.definition_for(block)
    assert_equal 2, model.definitions.size
  end

  def test_definition_for_does_not_reuse_user_edited_owned_geometry
    block = CD.block_by_id("chair")
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    key = CD.geometry_key(block)
    edited = model.definitions.add("Plan Crafter - #{block['name']} [#{key}]")
    CD.mark_definition(edited, block, key)
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end)
    edited.entities.define_singleton_method(:each) do |&visitor|
      visitor.call(edge.new(vertex.new(CD.pt(0, 0)), vertex.new(CD.pt(10, 0))))
    end

    fresh = CD.definition_for(block)

    refute_same edited, fresh
    assert_equal 2, model.definitions.size
  end

  def test_placement_preserves_unused_definitions_even_when_plugin_owned
    model = Sketchup::Test::Model.new
    stale = model.definitions.add("CAD Drawer - Chair [old]")
    stale.set_attribute(CD::PREF_KEY, "owner", CD::DEFINITION_OWNER)
    spoofed_name = model.definitions.add("CAD - User geometry [b2]")
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    view = Sketchup::Test::View.new
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.onMouseMove(0, 12, 34, view)

    tool.onLButtonDown(0, 12, 34, view)

    assert_empty model.definitions.removed
    assert_same stale, model.definitions[stale.name]
    assert_same spoofed_name, model.definitions[spoofed_name.name]
  end

  def test_place_request_places_every_card_category_including_beds
    # Guards the click-to-place path: every non-custom card (notably the
    # sleep-arrangement beds, which used to open a review panel that could
    # never actually place) must yield a PlaceTool. Custom cards place once a
    # width is supplied.
    representative = %w[
      bed_queen bed_bunk crib daybed murphy_bed trundle_bed sofa_bed
      sofa_3 dining_6 toilet cooktop door_900 plant car conference_6
    ]
    representative.each do |id|
      Sketchup.active_model = Sketchup::Test::Model.new
      tool = CD.place_request({ "id" => id })
      refute_nil tool, "#{id}: card did not place"
      assert_instance_of CD::PlaceTool, tool, id
    end

    Sketchup.active_model = Sketchup::Test::Model.new
    custom = CD.place_request({ "id" => "custom_door", "width" => 825.0 })
    assert_instance_of CD::PlaceTool, custom, "custom card did not place with a width"
  end

  def test_every_catalog_card_places_and_builds_real_geometry
    # The user-facing complaint was that some cards simply do nothing. Walk the
    # whole catalog rather than a sample: every card must yield a PlaceTool, and
    # placing it must produce an instance backed by non-empty linework.
    failures = []
    CD::BLOCKS.each do |card|
      id = card["id"]
      model = Sketchup::Test::Model.new
      Sketchup.active_model = model
      Sketchup::InputPoint.next_position = Geom::Point3d.new(1, 2, 0)
      view = Sketchup::Test::View.new

      tool = if card["custom"]
               spec = CD::CUSTOM_BASES[id.to_s.sub("custom_", "")]
               CD.place_request({ "id" => id, "width" => spec["default"] })
             else
               CD.place_request({ "id" => id })
             end
      unless tool.is_a?(CD::PlaceTool)
        failures << "#{id}: no placement tool"
        next
      end

      tool.onMouseMove(0, 5, 6, view)
      tool.onLButtonDown(0, 5, 6, view)
      instance = model.active_entities.instances.last
      if instance.nil?
        failures << "#{id}: click placed nothing"
        next
      end
      failures << "#{id}: instance is untagged" unless instance.layer
      failures << "#{id}: placement was not committed" unless model.operations.last == [:commit]
      # The same tessellation feeds the viewport ghost and the catalog SVG, so
      # an empty result is a card that looks and previews blank.
      block = tool.instance_variable_get(:@block)
      failures << "#{id}: block expands to no linework" if CD.segment_coords_for(block).empty?
    end

    assert_empty failures, "cards that cannot be placed:
#{failures.join("
")}"
  end

  def test_every_catalog_card_ships_thumbnail_geometry_to_the_dialog
    # A card with no segments renders as an empty box in the catalog, which
    # reads to users as a broken block.
    blank = CD.dialog_payload["libraries"]["built_in"].select do |block|
      !block["segments"].is_a?(Array) || block["segments"].empty?
    end

    assert_empty blank.map { |block| block["id"] }, "cards with no thumbnail linework"
  end

  def test_place_request_focuses_model_after_selecting_the_tool
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model

    tool = CD.place_request({ "id" => "chair" })

    assert_same tool, model.selected_tools.last
    assert_equal 1, Sketchup.focus_calls
    source = File.read(File.join(PLUGIN_DIR, "main.rb"))
    request = source[
      source.index("def self.place_request")...source.index("def self.rename_my_block")
    ]
    assert_operator request.index("model.select_tool(tool)"), :<,
                    request.index("focus_model_window")
  end

  def test_every_sleep_arrangement_block_is_placeable
    sleep_blocks = CD::BLOCKS.select { |b| b["sleep_w"].to_f > 0 && b["sleep_d"].to_f > 0 }
    refute_empty sleep_blocks
    sleep_blocks.each do |block|
      Sketchup.active_model = Sketchup::Test::Model.new
      tool = CD.place_request({ "id" => block["id"] })
      refute_nil tool, "#{block['id']}: sleep-arrangement block did not place"
    end
  end

  def test_tag_for_creates_once_and_reuses_layer
    model = Sketchup::Test::Model.new

    first = CD.tag_for(model)
    second = CD.tag_for(model)

    assert_same first, second
    assert_equal CD::TAG_NAME, first.name
    assert_equal 1, model.layers.added.length
  end

  def test_dialog_payload_uses_shared_segments_and_current_model_state
    Sketchup.set_default(CD::PREF_KEY, "last_cat", "removed-category")
    Sketchup.active_model = Sketchup::Test::Model.new(length_unit: 3)

    payload = CD.dialog_payload
    chair = payload["blocks"].find { |block| block["id"] == "chair" }

    assert_equal "all", payload["lastCat"]
    assert_equal({ "label" => "cm", "mm_per" => 10.0, "dp" => 1 }, payload["unit"])
    assert_equal CD.segment_coords_for(CD.block_by_id("chair")), chair["segments"]
    assert_equal "Plan Crafter", payload["productName"]
    refute chair.key?("prims")

    Sketchup.active_model.options["UnitsOptions"]["LengthUnit"] = 0
    assert_equal "in", CD.dialog_payload.dig("unit", "label")
  end

  def test_every_built_in_card_has_exact_shared_thumbnail_geometry
    cards = CD.dialog_payload.fetch("libraries").fetch("built_in")
    assert_equal CD::BLOCKS.length, cards.length

    CD::BLOCKS.each do |block|
      card = cards.find { |candidate| candidate["id"] == block["id"] }
      refute_nil card, block["id"]
      refute_empty card["segments"], block["id"]
      assert_operator card["segments"].length, :<=, CD::MAX_BLOCK_SEGMENTS, block["id"]
      assert_equal CD.segment_coords_for(block), card["segments"], block["id"]
      %w[sleep_w sleep_d nightstand_count].each do |key|
        assert_equal block[key], card[key], "#{block['id']}: #{key}" if block.key?(key)
      end
    end
  end

  def test_dialog_block_forwards_bed_sleep_and_nightstand_metadata_without_changing_svg_geometry
    bed = CD.block_by_id("bed_queen").merge(
      "sleep_w" => 1530,
      "sleep_d" => 2030,
      "nightstand_count" => 2
    )

    card = CD.dialog_block(bed)

    assert_equal 1530, card["sleep_w"]
    assert_equal 2030, card["sleep_d"]
    assert_equal 2, card["nightstand_count"]
    assert_equal CD.segment_coords_for(bed), card["segments"]
  end

  def test_arc_heavy_import_is_rejected_before_svg_geometry_can_be_truncated
    arc_count = CD::MAX_BLOCK_SEGMENTS / CD::ARC_SEGMENTS + 1
    raw = {
      "id" => "too_many_arcs", "name" => "Too Many Arcs", "cat" => "living",
      "w" => 100, "d" => 100,
      "prims" => Array.new(arc_count) { ["c", 50, 50, 10] }
    }

    error = assert_raises(ArgumentError) do
      CD.sanitize_user_block(raw, "pack:test", "pack_test_")
    end

    assert_match(/expanded geometry exceeds #{CD::MAX_BLOCK_SEGMENTS} segments/, error.message)
  end

  def test_maximum_safe_expanded_segment_count_is_accepted
    arc_count = CD::MAX_BLOCK_SEGMENTS / CD::ARC_SEGMENTS
    raw = {
      "id" => "safe_arcs", "name" => "Safe Arcs", "cat" => "living",
      "source" => "my_blocks", "w" => 100, "d" => 100,
      "prims" => Array.new(arc_count) { ["c", 50, 50, 10] }
    }

    assert_same raw, CD.validate_block!(raw)
    assert_equal arc_count * CD::ARC_SEGMENTS, CD.segment_coords_for(raw).length
  end

  def test_user_block_validation_rejects_degenerate_and_out_of_bounds_linework
    base = {
      "id" => "user_geometry", "name" => "User Geometry", "cat" => "living",
      "source" => "my_blocks", "w" => 100, "d" => 100
    }
    zero_line = base.merge("prims" => [["l", 20, 20, 20, 20]])
    outside = base.merge("prims" => [["l", -1.01, 0, 100, 100]])
    within_tolerance = base.merge("prims" => [["l", -0.5, 0, 100.5, 100]])

    assert_match(/non-zero length/, assert_raises(ArgumentError) {
      CD.validate_block!(zero_line)
    }.message)
    assert_match(/outside its declared/, assert_raises(ArgumentError) {
      CD.validate_block!(outside)
    }.message)
    assert_same within_tolerance, CD.validate_block!(within_tolerance)
  end

  def test_user_block_bounds_follow_the_expanded_door_arc_not_a_full_circle
    door = CD.door_block(900).merge("source" => "my_blocks")
    assert_same door, CD.validate_block!(door)

    outside_sweep = {
      "id" => "outside_arc", "name" => "Outside Arc", "cat" => "openings",
      "source" => "pack:test", "w" => 100, "d" => 100,
      "prims" => [["a", 0, 0, 100, 180, 270]]
    }
    assert_match(/outside its declared/, assert_raises(ArgumentError) {
      CD.validate_block!(outside_sweep)
    }.message)
  end

  def test_custom_card_thumbnail_uses_the_exact_remembered_generator_geometry
    Sketchup.set_default(CD::PREF_KEY, "custom_door", 825)

    card = CD.dialog_payload.fetch("libraries").fetch("built_in").find do |item|
      item["id"] == "custom_door"
    end
    expected = CD.custom_block("door", 825)

    assert_equal 825, card["w"]
    assert_equal CD.segment_coords_for(expected), card["segments"]
  end

  def test_dialog_dimensions_and_custom_size_panel_are_mutually_exclusive
    door = CD.dialog_block(CD.block_by_id("custom_door"))

    assert_equal true, door["custom"]
    refute door.key?("dimensions"),
           "the dialog only opens a custom card's width panel while dimensions is absent"

    wardrobe = CD.dialog_block(CD.block_by_id("custom_wardrobe"))
    assert_equal true, wardrobe["custom"]
    assert_equal %w[width depth], wardrobe["dimensions"].keys,
                 "casework keeps the dimension editor, which also offers depth and bay counts"

    assert_equal %w[width depth], CD.dialog_block(CD.block_by_id("toilet"))["dimensions"].keys
  end

  def test_resized_linework_keeps_native_curves_instead_of_loose_segments
    toilet = CD.block_by_id("toilet")
    primitive_types = ->(primitives) { primitives.map { |primitive| primitive[0] }.sort.join }

    proportional = CD.resized_block(JSON.parse(JSON.generate(toilet)),
                                    "width" => toilet["w"] * 1.25, "depth" => toilet["d"] * 1.25)
    assert_equal primitive_types.call(toilet["prims"]), primitive_types.call(proportional["prims"]),
                 "a proportional resize must keep every primitive's native type"
    assert_operator proportional["prims"].length, :<,
                    CD.expanded_coords_and_styles(proportional)[0].length,
                    "curves must stay single primitives instead of one primitive per segment"

    stretched = CD.resized_block(JSON.parse(JSON.generate(toilet)),
                                 "width" => toilet["w"] * 1.25, "depth" => toilet["d"])
    assert_includes stretched["prims"].map { |primitive| primitive[0] }, "e",
                    "a stretched circle is an ellipse, which still draws as one curve"

    unchanged = CD.resized_block(JSON.parse(JSON.generate(toilet)),
                                 "width" => toilet["w"], "depth" => toilet["d"])
    assert_equal toilet["prims"], unchanged["prims"],
                 "an options-only change must not rebuild geometry that was never resized"
  end

  def test_place_tool_does_not_report_a_post_commit_failure_as_a_placement_error
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    view = Sketchup::Test::View.new
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.onMouseMove(0, 12, 34, view)

    capture_io do
      CD.stub(:record_recent, ->(*) { raise "recents backend down" }) do
        tool.onLButtonDown(0, 12, 34, view)
      end
    end

    assert_equal [[:start, "Place Chair", true], [:commit]], model.operations
    assert_equal 1, model.active_entities.instances.length
    assert_empty UI.messages,
                 "a failed follow-up write must not claim the block was not placed"
  end

  def test_ghost_draws_hidden_swings_as_continuous_strips
    tool = CD::PlaceTool.new(CD.block_by_id("door_900"))
    tool.instance_variable_set(:@pos, Geom::Point3d.new(0, 0, 0))
    view = Sketchup::Test::View.new
    tool.draw_ghost(view)
    strips = view.draw_calls.select { |mode, _| mode == GL_LINE_STRIP }
    assert_equal 1, strips.length, "the dashed swing is one strip, so its stipple is continuous"
    assert_equal CD::ARC_SEGMENTS + 1, strips[0][1].length
    assert view.draw_calls.any? { |mode, _| mode == GL_LINES }, "visible pens still draw as lines"
  end

  def test_place_tool_transformation_rotates_flips_and_translates
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.instance_variable_set(:@pos, Geom::Point3d.new(10, 20, 0))
    tool.instance_variable_set(:@angle, 90.0)
    tool.instance_variable_set(:@flip, true)

    transformed = Geom::Point3d.new(1, 2, 0).transform(tool.send(:transformation))

    assert_point [8, 19, 0], transformed
  end

  def test_place_tool_converts_world_position_into_active_edit_context
    model = Sketchup::Test::Model.new
    model.edit_transform = Geom::Transformation.new(Geom::Point3d.new(100, 50, 0))
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.instance_variable_set(:@pos, Geom::Point3d.new(110, 70, 0))

    world_origin = ORIGIN.transform(tool.send(:transformation))
    local_origin = ORIGIN.transform(tool.send(:placement_transformation, model))

    assert_point [110, 70, 0], world_origin
    assert_point [10, 20, 0], local_origin
  end

  def test_place_tool_commits_instance_and_assigns_tag
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    Sketchup::InputPoint.next_tooltip = "On Face"
    view = Sketchup::Test::View.new
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.onMouseMove(0, 12, 34, view)

    tool.onLButtonDown(0, 12, 34, view)

    assert_equal [[:start, "Place Chair", true], [:commit]], model.operations
    assert_equal 1, model.active_entities.instances.length
    instance = model.active_entities.instances.first
    assert_equal CD::TAG_NAME, instance.layer.name
    assert_equal "On Face", view.tooltip
    assert_operator view.invalidations, :>=, 2
  end

  def test_first_viewport_click_places_without_a_preceding_mouse_move
    # The dialog hands focus back with Sketchup.focus, so the activating click
    # can arrive with no onMouseMove before it. That click used to be dropped.
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    Sketchup::InputPoint.next_tooltip = "On Face"
    view = Sketchup::Test::View.new
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.activate

    tool.onLButtonDown(4, 12, 34, view)

    assert_equal [[:start, "Place Chair", true], [:commit]], model.operations
    assert_equal 1, model.active_entities.instances.length
    assert_equal "On Face", view.tooltip
    assert_equal true, tool.status_payload["directionLocked"]
  end

  def test_placement_callbacks_tolerate_missing_active_model
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    view = Sketchup::Test::View.new

    assert_silent { tool.onCancel(0, view) }
    assert_silent { tool.onLButtonDown(0, 12, 34, view) }
  end

  def test_invalid_vcb_text_preserves_the_previous_angle
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    view = Sketchup::Test::View.new

    tool.onUserText("45", view)
    tool.onUserText("abc", view)
    tool.onUserText("", view)

    assert_equal 45.0, tool.angle
    assert_equal 45.0, CD.preferences["angle"]
  end

  def test_dialog_driven_preference_changes_redraw_the_viewport_ghost
    # Flip / anchor / align arrive from the dialog with no mouse move to
    # follow, so the tool has to invalidate the view itself.
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    view = Sketchup::Test::View.new
    Sketchup::InputPoint.next_position = Geom::Point3d.new(1, 2, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.onMouseMove(0, 1, 2, view)
    before = model.active_view.invalidations

    tool.apply_preference("flip", true)

    assert_equal true, tool.flip
    assert_operator model.active_view.invalidations, :>, before
  end

  def test_smart_align_toggle_updates_angle_without_waiting_for_mouse_move
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(1, 2, 0)
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end).new(
      vertex.new(Geom::Point3d.new(0, 0, 0)),
      vertex.new(Geom::Point3d.new(0, 10, 0))
    )
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.instance_variable_get(:@ip).define_singleton_method(:edge) { edge }
    view = Sketchup::Test::View.new

    tool.onMouseMove(0, 1, 2, view)
    assert_in_delta 90.0, tool.angle, 1e-9
    assert_equal true, tool.status_payload["aligned"]

    tool.perform_action("smartAlign", false)

    assert_in_delta 0.0, tool.angle, 1e-9
    assert_equal false, tool.status_payload["aligned"]
    assert_equal false, tool.status_payload["smartAlign"]

    tool.perform_action("smartAlign", true)

    assert_in_delta 90.0, tool.angle, 1e-9
    assert_equal true, tool.status_payload["aligned"]
  end

  def test_place_tool_aborts_and_reports_failed_instance_creation
    model = Sketchup::Test::Model.new
    model.active_entities.add_instance_error = RuntimeError.new("cannot add instance")
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    view = Sketchup::Test::View.new
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.onMouseMove(0, 12, 34, view)

    capture_io { tool.onLButtonDown(0, 12, 34, view) }

    assert_equal [[:start, "Place Chair", true], [:abort]], model.operations
    assert_empty model.active_entities.instances
    assert_match(/cannot add instance/, UI.messages.last)
  end

  def test_favorites_recents_and_preferences_persist_as_json
    assert_equal ["chair"], CD.set_favorite("chair", true)
    assert_equal ["desk", "chair"], CD.set_favorite("desk", true)
    assert_equal ["chair"], CD.set_favorite("desk", false)

    CD.record_recent("chair")
    CD.record_recent("desk")
    CD.record_recent("chair")
    assert_equal ["chair", "desk"], CD.recents

    assert_equal "compact", CD.preferences["density"], "the library opens with three columns"
    CD.set_preference("repeat", true)
    CD.set_preference("anchor", "back")
    CD.set_preference("angle", 405)
    CD.set_preference("flip", "true")
    CD.set_preference("density", "comfortable")
    assert_equal({
      "repeat" => true,
      "anchor" => "back",
      "angle" => 45.0,
      "flip" => true,
      "smartAlign" => true,
      "proportional" => true,
      "density" => "comfortable",
      "view" => "all",
      "query" => ""
    }, CD.preferences)
    assert_equal "all", CD.set_preference("view", "all")["view"]
    assert_equal "sets", CD.set_preference("view", "sets")["view"]
    assert_equal "sets", CD.set_preference("view", "unsupported")["view"]
    assert_equal ["chair"], JSON.parse(Sketchup.read_default(CD::PREF_KEY, "favorites"))
  end

  def test_preset_metadata_is_cleaned_persisted_and_forwarded
    raw = {
      "id" => "living_set_test", "name" => "Living Room Set Test", "cat" => "living",
      "w" => 2000, "d" => 1800, "prims" => [["r", 0, 0, 2000, 1800]],
      "preset" => true,
      "set_items" => { "sofas" => 1, "coffee tables" => 1, "bad" => 0, "huge" => 500 }
    }

    block = CD.sanitize_user_block(raw, "pack:test")
    card = CD.dialog_block(block)
    persisted = CD.persistable_block(block)

    assert_equal true, card["preset"]
    assert_equal({ "sofas" => 1, "coffee_tables" => 1, "huge" => 99 }, card["set_items"])
    assert_equal card["set_items"], persisted["set_items"]
    assert_equal true, persisted["preset"]
  end

  def test_dialog_payload_exposes_sources_state_custom_specs_and_tags
    CD.set_favorite("chair", true)
    CD.record_recent("chair")

    payload = CD.dialog_payload
    chair = payload.fetch("blocks").find { |block| block["id"] == "chair" }

    assert_equal "built_in", payload["activeSource"]
    assert_equal %w[built_in my_blocks current_model],
                 payload["sources"].first(3).map { |source| source["id"] }
    assert payload["libraries"].key?("built_in")
    assert_equal "built_in", chair["source"]
    assert_kind_of Array, chair["tags"]
    assert_equal ["chair"], payload["favorites"]
    assert_equal ["chair"], payload["recents"]
    assert_equal CD::CUSTOM_BASES["door"]["min"], payload["customSpecs"]["door"]["min"]
    assert_equal false, payload["placement"]["active"]
    assert payload["capabilities"]["packImport"]
  end

  def test_all_library_source_can_be_selected_and_persisted
    assert_equal "all", CD.set_active_source("all")
    assert_equal "all", CD.active_source
    assert_equal "all", CD.dialog_payload["activeSource"]
    assert_equal "all", CD.library_sources.last["id"]
  end

  def test_inline_custom_width_places_without_inputbox_and_clamps
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model

    tool = CD.place_request(JSON.generate({
      "id" => "custom_door",
      "width" => 812.5,
      "repeat" => true,
      "anchor" => "hinge",
      "angle" => 30,
      "flip" => true
    }))

    refute_nil tool
    assert_same tool, model.selected_tools.last
    assert_equal "custom_door", tool.status_payload["id"]
    assert_equal 812.5, Sketchup.read_default(CD::PREF_KEY, "custom_door")
    assert_equal true, tool.repeat
    assert_equal "hinge", tool.anchor
    assert_equal 30.0, tool.angle
    assert_equal true, tool.flip
    assert_empty UI.inputbox_calls

    clamped = CD.custom_block_with_width(CD.block_by_id("custom_door"), 1)
    assert_equal CD::CUSTOM_BASES["door"]["min"], clamped["w"]
  end

  def test_place_request_does_not_notify_the_previous_tool
    applied = []
    stale_tool = Object.new
    stale_tool.define_singleton_method(:apply_preference) do |key, value|
      applied << [key, value]
    end
    CD.instance_variable_set(:@placement_tool, stale_tool)
    Sketchup.active_model = Sketchup::Test::Model.new

    tool = CD.place_request({ "id" => "chair", "repeat" => true, "angle" => 30 })

    assert_empty applied
    assert_equal true, tool.repeat
    assert_equal 30.0, tool.angle
  end

  def test_placement_status_is_pushed_to_dialog
    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script }
    CD.instance_variable_set(:@dialog, dialog)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))

    tool.activate
    tool.onKeyDown(70, 0, 0, Sketchup::Test::View.new)
    CD.placement_tool_deactivated(tool)

    assert scripts.any? { |script| script.include?("CD.updatePlacement") && script.include?("Chair") }
    assert scripts.any? { |script| script.include?('"flip":true') }
    assert scripts.any? { |script| script.include?('"active":false') }
  end

  def test_unchanged_mouse_moves_do_not_rebuild_dialog_state
    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script }
    CD.instance_variable_set(:@dialog, dialog)
    Sketchup::InputPoint.next_position = Geom::Point3d.new(1, 2, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"), { "smartAlign" => false })
    view = Sketchup::Test::View.new

    tool.activate
    tool.onMouseMove(0, 1, 2, view)
    tool.onMouseMove(0, 3, 4, view)

    updates = scripts.select { |script| script.include?("CD.updatePlacement") }
    assert_equal 1, updates.length
  end

  def test_hinge_anchor_is_only_offered_for_door_linework
    door_anchors = CD::PlaceTool.new(CD.block_by_id("custom_door")).status_payload["anchors"]
    fireplace_anchors = CD::PlaceTool.new(CD.block_by_id("fireplace")).status_payload["anchors"]
    assert_includes door_anchors, "hinge"
    refute_includes fireplace_anchors, "hinge"
  end

  def test_custom_preview_uses_generator_geometry_without_persisting_width
    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script }
    CD.instance_variable_set(:@dialog, dialog)

    payload = CD.push_custom_preview("custom_base_cabinet", 3000)

    expected = CD.custom_block("base_cabinet", 3000)
    assert_equal CD.segment_coords_for(expected), payload["block"]["segments"]
    assert scripts.last.include?("CD.updateCustomPreview")
    assert_nil Sketchup.read_default(CD::PREF_KEY, "custom_base_cabinet")
  end

  def test_custom_preview_reports_geometry_it_cannot_build
    # The dialog disables Place until the exact preview lands, so a preview
    # that cannot be produced has to say so rather than stay silent.
    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script }
    CD.instance_variable_set(:@dialog, dialog)

    assert_nil CD.push_custom_preview("no_such_card", 1200)

    assert_equal 1, scripts.length
    assert_includes scripts.last, "CD.customPreviewFailed"
    assert_includes scripts.last, "no_such_card"
  end

  def test_custom_preview_bridge_failure_is_not_reported_as_delivered
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |_script| raise "dialog not ready" }
    CD.instance_variable_set(:@dialog, dialog)

    assert_nil CD.push_custom_preview("custom_door", 900)
  end

  def test_library_state_bridge_failure_is_not_reported_as_delivered
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |_script| raise "dialog not ready" }
    CD.instance_variable_set(:@dialog, dialog)

    assert_nil CD.push_library_state
  end

  def test_custom_preview_reports_the_clamped_width_used_by_the_generator
    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script }
    CD.instance_variable_set(:@dialog, dialog)

    payload = CD.push_custom_preview("custom_door", 9999)

    assert_equal CD::CUSTOM_BASES["door"]["max"], payload["width"]
    assert_equal payload["width"], payload["block"]["w"]
    assert_includes scripts.last, '"width":1500'
  end

  def test_json_for_script_escapes_old_chromium_line_separators
    encoded = CD.json_for_script({ "name" => "A\u2028B\u2029C" })
    refute_includes encoded, "\u2028"
    refute_includes encoded, "\u2029"
    assert_includes encoded, "\\u2028"
    assert_includes encoded, "\\u2029"
  end

  def test_failed_input_pick_clears_the_previous_position
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    view = Sketchup::Test::View.new
    tool.instance_variable_set(:@pos, Geom::Point3d.new(10, 20, 0))
    failing_input = Sketchup::InputPoint.new
    failing_input.define_singleton_method(:pick) { |_view, _x, _y| raise "pick failed" }
    tool.instance_variable_set(:@ip, failing_input)

    assert_nil tool.send(:pick_at, view, 1, 2)
    assert_nil tool.instance_variable_get(:@pos)

    Sketchup::InputPoint.next_position = Geom::Point3d.new(30, 40, 0)
    tool.instance_variable_set(:@ip, Sketchup::InputPoint.new)
    assert_point [30, 40, 0], tool.send(:pick_at, view, 1, 2)
  end

  def test_tab_cycles_anchor_and_anchor_transform_places_reference_at_cursor
    block = CD.block_by_id("chair")
    tool = CD::PlaceTool.new(block, { "anchor" => "center" })
    view = Sketchup::Test::View.new
    assert_equal "center", tool.anchor

    assert tool.onKeyDown(9, 0, 0, view)
    assert_equal "back", tool.anchor
    tool.instance_variable_set(:@pos, Geom::Point3d.new(10, 20, 0))
    # The chair's back band is drawn at y = d; "back" is that edge.
    back_center = Geom::Point3d.new(0, block["d"] / 2.0 * CD::MM, 0)
    assert_point [10, 20, 0], back_center.transform(tool.send(:transformation))

    tool.apply_preference("anchor", "corner")
    back_left = Geom::Point3d.new(-block["w"] / 2.0 * CD::MM,
                                  block["d"] / 2.0 * CD::MM, 0)
    assert_point [10, 20, 0], back_left.transform(tool.send(:transformation))

    tool.apply_preference("anchor", "front")
    front_center = Geom::Point3d.new(0, -block["d"] / 2.0 * CD::MM, 0)
    assert_point [10, 20, 0], front_center.transform(tool.send(:transformation))
  end

  def test_hovered_edge_aligns_and_shift_locks_direction
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end)
    vertical = edge.new(vertex.new(Geom::Point3d.new(0, 0, 0)),
                        vertex.new(Geom::Point3d.new(0, 10, 0)))
    horizontal = edge.new(vertex.new(Geom::Point3d.new(0, 0, 0)),
                          vertex.new(Geom::Point3d.new(10, 0, 0)))
    edge_holder = [vertical]
    Sketchup.active_model = Sketchup::Test::Model.new
    Sketchup::InputPoint.next_position = Geom::Point3d.new(5, 5, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"), { "angle" => 0 })
    input_point = tool.instance_variable_get(:@ip)
    input_point.define_singleton_method(:edge) { edge_holder[0] }
    view = Sketchup::Test::View.new

    tool.onMouseMove(0, 1, 2, view)
    assert_in_delta 90.0, tool.angle, 1e-9
    assert_equal true, tool.status_payload["aligned"]

    edge_holder[0] = horizontal
    tool.onMouseMove(4, 3, 4, view)
    assert_in_delta 90.0, tool.angle, 1e-9
    assert_equal true, tool.status_payload["directionLocked"]

    tool.onMouseMove(0, 3, 4, view)
    assert_in_delta 0.0, tool.angle, 1e-9
  end

  def test_one_shot_finishes_while_repeat_keeps_tool_active
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    view = Sketchup::Test::View.new
    one_shot = CD::PlaceTool.new(CD.block_by_id("chair"), { "repeat" => false })
    model.select_tool(one_shot)
    one_shot.onMouseMove(0, 0, 0, view)
    one_shot.onLButtonDown(0, 0, 0, view)
    assert_nil model.selected_tools.last
    assert_equal ["chair"], CD.recents

    repeat_tool = CD::PlaceTool.new(CD.block_by_id("desk"), { "repeat" => true })
    model.select_tool(repeat_tool)
    repeat_tool.onMouseMove(0, 0, 0, view)
    repeat_tool.onLButtonDown(0, 0, 0, view)
    assert_same repeat_tool, model.selected_tools.last
    assert_equal ["desk", "chair"], CD.recents
  end

  def test_add_selection_persists_thumbnail_geometry_and_metadata
    model = Sketchup::Test::Model.new
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end)
    selection = [
      edge.new(vertex.new(CD.pt(0, 0)), vertex.new(CD.pt(1000, 0))),
      edge.new(vertex.new(CD.pt(1000, 0)), vertex.new(CD.pt(1000, 500)))
    ]
    model.define_singleton_method(:selection) { selection }
    Sketchup.active_model = model

    block = CD.add_selection({
      "name" => "Reception Symbol",
      "category" => "office",
      "tags" => ["reception", "custom"],
      "insertionPoint" => "corner"
    })

    refute_nil block
    assert_match(/\Amy_[a-f0-9]{12}\z/, block["id"])
    assert_equal "Reception Symbol", block["name"]
    assert_equal "office", block["cat"]
    assert_equal ["reception", "custom"], block["tags"]
    assert_equal [0.0, 0.0], block["insert"]
    assert_in_delta 1000.0, block["w"], 1e-6
    assert_in_delta 500.0, block["d"], 1e-6
    assert_equal 2, block["prims"].length
    assert_equal block["id"], CD.my_blocks.first["id"]
    assert_equal "my_blocks", CD.active_source
    assert_equal block["segments"], CD.dialog_block(block)["segments"] if block.key?("segments")
  end

  def test_add_selection_rejects_non_planar_geometry
    model = Sketchup::Test::Model.new
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end)
    selection = [
      edge.new(vertex.new(Geom::Point3d.new(0, 0, 0)),
               vertex.new(Geom::Point3d.new(10, 0, 0))),
      edge.new(vertex.new(Geom::Point3d.new(10, 0, 0)),
               vertex.new(Geom::Point3d.new(10, 10, 1)))
    ]
    model.define_singleton_method(:selection) { selection }

    error = assert_raises(ArgumentError) do
      CD.block_from_selection(model, { "name" => "Not Planar" })
    end

    assert_match(/must be planar/, error.message)
  end

  def test_non_edge_start_and_end_objects_are_ignored_safely
    construction_line = Struct.new(:start, :end).new(CD.pt(0, 0), CD.pt(100, 0))
    model = Sketchup::Test::Model.new
    model.define_singleton_method(:selection) { [construction_line] }

    error = assert_raises(ArgumentError) { CD.block_from_selection(model) }

    assert_match(/no usable edges/, error.message)
  end

  def test_prompted_selection_metadata_uses_room_and_anchor_choices
    model = Sketchup::Test::Model.new
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end)
    selection = [
      edge.new(vertex.new(CD.pt(0, 0)), vertex.new(CD.pt(600, 0))),
      edge.new(vertex.new(CD.pt(600, 0)), vertex.new(CD.pt(600, 300)))
    ]
    model.define_singleton_method(:selection) { selection }
    Sketchup.active_model = model
    UI.queue_inputbox(["Closet Module", "Bedroom", "closet, custom", "Back center"])

    block = CD.add_selection

    assert_equal "bedroom", block["cat"]
    assert_equal ["closet", "custom"], block["tags"]
    assert_equal [block["w"] / 2.0, block["d"]], block["insert"]
    assert_equal 4, UI.inputbox_calls.last.fetch(:lists).length
  end

  def test_my_block_rename_duplicate_delete_and_state_pruning
    block = saved_test_selection
    CD.set_favorite(block["id"], true)
    CD.record_recent(block["id"])

    renamed = CD.rename_my_block(block["id"], {
      "name" => "Renamed Block", "tags" => ["updated"]
    })
    assert_equal block["id"], renamed["id"]
    assert_equal "Renamed Block", renamed["name"]
    assert_equal ["updated"], renamed["tags"]

    UI.queue_inputbox(["Prompted Name"])
    prompted = CD.handle_library_action("rename", block["id"])
    assert_equal "Prompted Name", prompted["name"]

    duplicate = CD.handle_library_action("duplicate", block["id"])
    refute_equal block["id"], duplicate["id"]
    assert_equal "Prompted Name Copy", duplicate["name"]
    assert_equal 2, CD.my_blocks.length

    assert CD.remove_my_block(block["id"])
    refute_includes CD.my_blocks.map { |item| item["id"] }, block["id"]
    refute_includes CD.favorites, block["id"]
    refute_includes CD.recents, block["id"]
  end

  def test_rename_with_object_payload_without_a_name_prompts_instead_of_becoming_braces
    block = saved_test_selection

    UI.queue_inputbox(["Proper Name"])
    renamed = CD.handle_library_action("rename", { "id" => block["id"] })

    assert_equal "Proper Name", renamed["name"]
    assert_equal "Proper Name", CD.my_blocks.first["name"]

    UI.queue_inputbox(["Second Name"])
    prompted = CD.rename_my_block(block["id"], {})

    assert_equal "Second Name", prompted["name"]
  end

  def test_tab_up_cycles_anchor_once_across_platforms
    tool = CD::PlaceTool.new(CD.block_by_id("chair"), { "anchor" => "center" })
    view = Sketchup::Test::View.new

    # macOS never fires onKeyDown for Tab: key-up alone must cycle.
    assert tool.onKeyUp(9, 0, 0, view)
    assert_equal "back", tool.anchor

    # Windows fires both events: the key-down cycles, key-up must not.
    assert tool.onKeyDown(9, 0, 0, view)
    assert_equal "corner", tool.anchor
    refute tool.onKeyUp(9, 0, 0, view)
    assert_equal "corner", tool.anchor

    # macOS hardware keycode (15) is accepted on key-up as well; other
    # keys are ignored.
    assert tool.onKeyUp(15, 0, 0, view)
    assert_equal "front", tool.anchor
    refute tool.onKeyUp(70, 0, 0, view)
    assert_equal "front", tool.anchor
  end

  def test_dialog_rotate_action_syncs_vcb_and_placement_status
    scripts = []
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |script| scripts << script }
    CD.instance_variable_set(:@dialog, dialog)
    Sketchup.active_model = Sketchup::Test::Model.new
    view = Sketchup::Test::View.new
    Sketchup::InputPoint.next_position = Geom::Point3d.new(1, 2, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"))
    tool.onMouseMove(0, 1, 2, view)
    scripts.clear

    tool.perform_action("rotate", 90)

    assert_in_delta 90.0, tool.angle, 1e-9
    assert_equal "90.0", Sketchup.vcb_value
    assert_match(/Chair/, Sketchup.status_text)
    assert scripts.any? { |script| script.include?("CD.updatePlacement") }
  end

  def test_arrow_keys_point_the_front_and_pin_it_against_edge_alignment
    Sketchup.active_model = Sketchup::Test::Model.new
    view = Sketchup::Test::View.new
    Sketchup::InputPoint.next_position = Geom::Point3d.new(1, 2, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("toilet"), "angle" => 0, "smartAlign" => true)
    { VK_UP => 180.0, VK_RIGHT => 90.0, VK_LEFT => 270.0, VK_DOWN => 0.0 }.each do |key, angle|
      assert tool.onKeyDown(key, 0, CONSTRAIN_MODIFIER_MASK, view)
      assert_in_delta angle, tool.angle, 1e-9
    end
    tool.onKeyDown(VK_RIGHT, 0, CONSTRAIN_MODIFIER_MASK, view)
    tool.define_singleton_method(:edge_angle_at_input) { 30.0 }
    tool.onMouseMove(0, 1, 2, view)
    assert_in_delta 90.0, tool.angle, 1e-9, "a chosen facing ignores the wall under the cursor"
    assert_equal "right", tool.status_payload["facing"]

    tool.perform_action("rotate", 90)
    tool.onMouseMove(0, 1, 2, view)
    assert_in_delta 210.0, tool.angle, 1e-9, "rotating hands control back to edge alignment"
    assert_nil tool.status_payload["facing"]
    tool.perform_action("face", "up")
    assert_in_delta 180.0, tool.angle, 1e-9, "the dialog chips use the same path"
  end

  def test_arrow_keys_nudge_the_ghost_and_a_mouse_move_picks_the_cursor_up_again
    Sketchup.active_model = Sketchup::Test::Model.new
    view = Sketchup::Test::View.new
    Sketchup::InputPoint.next_position = Geom::Point3d.new(100, 200, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"), "angle" => 0, "smartAlign" => false)
    tool.onMouseMove(0, 1, 2, view)
    origin = -> { Geom::Point3d.new(0, 0, 0).transform(tool.send(:transformation)) }

    assert tool.onKeyDown(VK_RIGHT, 0, 0, view)
    tool.onKeyDown(VK_UP, 0, 0, view)
    assert_in_delta 100.0 + 50.0 * CD::MM, origin.call.x, 1e-9
    assert_in_delta 200.0 + 50.0 * CD::MM, origin.call.y, 1e-9
    assert_in_delta 0.0, tool.angle, 1e-9, "a plain arrow key must not turn the block"
    assert_match(/nudged/, Sketchup.status_text)

    tool.onKeyDown(VK_LEFT, 0, 0, view)
    tool.onKeyDown(VK_DOWN, 0, 0, view)
    assert_in_delta 100.0, origin.call.x, 1e-9
    assert_in_delta 200.0, origin.call.y, 1e-9
    refute_match(/nudged/, Sketchup.status_text)

    tool.onKeyDown(VK_RIGHT, 0, 0, view)
    tool.onMouseMove(0, 1, 2, view)
    assert_in_delta 100.0, origin.call.x, 1e-9, "moving the mouse drops the offset"
    assert_in_delta 200.0, origin.call.y, 1e-9
  end

  def test_failed_placement_status_bridge_call_is_not_cached_as_delivered
    scripts = []
    attempts = 0
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) do |script|
      attempts += 1
      raise "dialog not ready" if attempts == 1
      scripts << script
    end
    CD.instance_variable_set(:@dialog, dialog)

    capture_io do
      CD.push_placement_status("active" => true, "id" => "chair")
      CD.push_placement_status("active" => true, "id" => "chair")
    end

    assert_equal 2, attempts
    assert_equal 1, scripts.length
    assert_includes scripts.last, "CD.updatePlacement"
  end

  def test_refresh_dialog_forgets_a_dead_html_dialog
    dialog = Object.new
    dialog.define_singleton_method(:execute_script) { |_script| raise "page is gone" }
    CD.instance_variable_set(:@dialog, dialog)

    assert_equal false, CD.refresh_dialog
    assert_nil CD.instance_variable_get(:@dialog)
  end

  def test_saved_block_categories_migrate_to_room_first_taxonomy
    block = {
      "id" => "legacy_decor", "name" => "Legacy Decor", "cat" => "decor",
      "w" => 100, "d" => 100, "prims" => [["r", 0, 0, 100, 100]]
    }
    Sketchup.set_default(CD::PREF_KEY, "my_blocks", JSON.generate([block]))

    assert_equal "living", CD.my_blocks.first["cat"]
  end

  def test_library_capacity_limits_raise_instead_of_silently_dropping_data
    block = {
      "id" => "capacity", "name" => "Capacity", "cat" => "living",
      "w" => 1, "d" => 1, "prims" => [["r", 0, 0, 1, 1]]
    }
    blocks = Array.new(CD::MAX_MY_BLOCKS + 1) { block }
    packs = Array.new(CD::MAX_PACKS + 1) do |index|
      { "id" => "pack_#{index}", "name" => "Pack #{index}", "blocks" => [] }
    end

    assert_raises(ArgumentError) { CD.save_my_blocks(blocks) }
    assert_raises(ArgumentError) { CD.save_packs(packs) }
  end

  def test_loading_oversized_libraries_does_not_truncate_hand_edited_data
    block = {
      "id" => "capacity", "name" => "Capacity", "cat" => "living",
      "w" => 1, "d" => 1, "prims" => [["r", 0, 0, 1, 1]]
    }
    raw_blocks = Array.new(CD::MAX_MY_BLOCKS + 1) { block }
    raw_packs = Array.new(CD::MAX_PACKS + 1) do |index|
      {
        "id" => "pack_#{index}", "name" => "Pack #{index}",
        "blocks" => index.zero? ? Array.new(CD::MAX_PACK_BLOCKS + 1) { block } : []
      }
    end

    Sketchup.set_default(CD::PREF_KEY, "my_blocks", JSON.generate(raw_blocks))
    Sketchup.set_default(CD::PREF_KEY, "packs", JSON.generate(raw_packs))

    assert_equal CD::MAX_MY_BLOCKS + 1, CD.my_blocks.length
    assert_equal CD::MAX_PACKS + 1, CD.packs.length
    assert_equal CD::MAX_PACK_BLOCKS + 1, CD.packs.first["blocks"].length
  end

  def test_pack_export_and_validated_import_round_trip
    block = saved_test_selection
    Dir.mktmpdir("cad-drawer-test") do |dir|
      path = File.join(dir, "office-pack.json")
      assert_equal path, CD.export_pack("my_blocks", path)
      manifest = JSON.parse(File.read(path))
      assert_equal CD::PACK_FORMAT, manifest["format"]
      assert_equal CD::LIBRARY_SCHEMA, manifest["schema"]
      assert_equal block["name"], manifest["blocks"].first["name"]

      Sketchup.reset_runtime!
      imported = CD.import_pack(path)
      refute_nil imported
      assert_equal 1, imported["blocks"].length
      assert_match(/\Apack_[a-f0-9]{12}_/, imported["blocks"].first["id"])
      assert_equal "pack:#{imported['id']}", imported["blocks"].first["source"]
      assert_equal "pack:#{imported['id']}", CD.active_source
      assert CD.dialog_payload["libraries"].key?("pack:#{imported['id']}")

      imported_id = imported["blocks"].first["id"]
      CD.set_favorite(imported_id, true)
      CD.record_recent(imported_id)
      assert CD.remove_pack(imported["id"])
      refute_includes CD.favorites, imported_id
      refute_includes CD.recents, imported_id
    end
  end

  def test_current_model_source_contains_successfully_placed_blocks
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    Sketchup::InputPoint.next_position = Geom::Point3d.new(10, 20, 0)
    tool = CD::PlaceTool.new(CD.block_by_id("chair"), { "repeat" => false })
    view = Sketchup::Test::View.new
    tool.onMouseMove(0, 0, 0, view)
    tool.onLButtonDown(0, 0, 0, view)

    current = CD.current_model_blocks
    assert_equal 1, current.length
    assert_match(/\Amodel_[a-f0-9]{16}_chair\z/, current.first["id"])
    assert_equal "current_model", current.first["source"]
    assert_equal 1, CD.library_sources.find { |source| source["id"] == "current_model" }["count"]
  end

  def test_current_model_source_includes_owned_definitions_without_instances
    model = Sketchup::Test::Model.new
    Sketchup.active_model = model
    CD.definition_for(CD.block_by_id("chair"))

    current = CD.current_model_blocks

    assert_equal 1, current.length
    assert_match(/\Amodel_[a-f0-9]{16}_chair\z/, current.first["id"])
  end

  private

  def saved_test_selection
    model = Sketchup::Test::Model.new
    vertex = Struct.new(:position)
    edge = Struct.new(:start, :end)
    selection = [
      edge.new(vertex.new(CD.pt(0, 0)), vertex.new(CD.pt(600, 0))),
      edge.new(vertex.new(CD.pt(600, 0)), vertex.new(CD.pt(600, 300)))
    ]
    model.define_singleton_method(:selection) { selection }
    Sketchup.active_model = model
    CD.add_selection({ "name" => "Test Block", "category" => "office" })
  end

  def assert_point(expected, actual, delta = 1e-9)
    assert_in_delta expected[0], actual.x, delta
    assert_in_delta expected[1], actual.y, delta
    assert_in_delta expected[2], actual.z, delta
  end
end
