# frozen_string_literal: true
require_relative "test_helper"

class BlocksTest < Minitest::Test
  CD = Demchenko::CadDrawer

  # Geometry assertions ignore the independent drafting pen flag. The shape
  # validation above/below still checks every original style and coordinate.
  def raw_primitives(block)
    block["prims"].map { |p| p[-1].is_a?(String) ? p[0...-1] : p }
  end

  def test_ids_are_unique
    ids = CD::BLOCKS.map { |b| b["id"] }
    assert_equal ids.uniq, ids
  end

  def test_every_block_is_well_formed
    cat_ids = CD::CATEGORIES.map(&:first)
    CD::BLOCKS.each do |b|
      %w[id name cat w d prims].each { |k| assert b.key?(k), "#{b['id']}: missing #{k}" }
      %w[id name cat].each do |key|
        assert_instance_of String, b[key], "#{b['id']}: #{key} must be a string"
        refute_empty b[key], "#{b['id']}: #{key} must not be empty"
      end
      assert_includes cat_ids, b["cat"], "#{b['id']}: unknown category"
      %w[w d].each do |key|
        assert_kind_of Numeric, b[key], "#{b['id']}: #{key} must be numeric"
        assert b[key].to_f.finite?, "#{b['id']}: #{key} must be finite"
        assert_operator b[key], :>, 0, "#{b['id']}: #{key} must be positive"
      end
      assert_instance_of Array, b["prims"], "#{b['id']}: prims must be an array"
      refute_empty b["prims"], "#{b['id']}: no primitives"
    end
  end

  def test_primitives_have_valid_shapes
    arity = { "l" => 5, "r" => 5, "c" => 4, "a" => 6,
              "e" => 5, "rr" => 6, "b" => 9 }
    CD::BLOCKS.each do |b|
      b["prims"].each do |p|
        assert_instance_of Array, p, "#{b['id']}: primitive must be an array"
        assert arity.key?(p[0]), "#{b['id']}: unknown primitive #{p[0]}"
        expected = arity[p[0]]
        style = nil
        if p.length == expected + 1 && p[-1].is_a?(String)
          style = p[-1]
          assert_includes CD::ALLOWED_LINE_STYLES, style, "#{b['id']}: invalid line style"
        else
          assert_equal expected, p.length, "#{b['id']}: bad #{p[0]} arity"
        end
        numbers = style ? p[1..-2] : p.drop(1)
        numbers.each do |value|
          assert_kind_of Numeric, value, "#{b['id']}: #{p[0]} values must be numeric"
          assert value.to_f.finite?, "#{b['id']}: #{p[0]} values must be finite"
        end

        case p[0]
        when "l"
          refute_equal [p[1], p[2]], [p[3], p[4]], "#{b['id']}: zero-length line"
        when "r"
          assert_operator p[3], :>, 0, "#{b['id']}: rectangle width must be positive"
          assert_operator p[4], :>, 0, "#{b['id']}: rectangle height must be positive"
        when "c"
          assert_operator p[3], :>, 0, "#{b['id']}: circle radius must be positive"
        when "a"
          assert_operator p[3], :>, 0, "#{b['id']}: arc radius must be positive"
          sweep = (p[5] - p[4]).abs
          assert_operator sweep, :>, 0, "#{b['id']}: arc sweep must be non-zero"
          assert_operator sweep, :<=, 360, "#{b['id']}: arc sweep must not exceed 360 degrees"
        when "e"
          assert_operator p[3], :>, 0, "#{b['id']}: ellipse rx must be positive"
          assert_operator p[4], :>, 0, "#{b['id']}: ellipse ry must be positive"
        when "rr"
          assert_operator p[3], :>, 0, "#{b['id']}: rounded rect width must be positive"
          assert_operator p[4], :>, 0, "#{b['id']}: rounded rect height must be positive"
          assert_operator p[5], :>=, 0, "#{b['id']}: rounded rect radius must be >= 0"
          assert_operator p[5] * 2, :<=, [p[3], p[4]].min + 1.0e-6,
                          "#{b['id']}: rounded rect radius exceeds half the smaller side"
        end
      end
    end
  end

  def test_categories_have_unique_non_empty_ids_and_names
    ids = CD::CATEGORIES.map(&:first)
    assert_equal ids.uniq, ids

    CD::CATEGORIES.each do |id, name|
      assert_instance_of String, id
      assert_instance_of String, name
      refute_empty id
      refute_empty name
    end
  end

  def test_catalog_uses_room_first_categories
    assert_equal [
      ["bedroom", "Bedroom"],
      ["living", "Living"],
      ["dining", "Dining"],
      ["office", "Office"],
      ["kitchen", "Kitchen & Laundry"],
      ["bathroom", "Bathroom"],
      ["openings", "Openings"],
      ["site", "Site / Other"],
      ["annotation", "Annotation"]
    ], CD::CATEGORIES
  end

  def test_catalog_contains_the_twelve_item_expansion
    expected_ids = %w[
      desk task_chair conference_6 coffee_table custom_wardrobe
      custom_base_cabinet kitchen_island range_oven dishwasher
      custom_sliding_door custom_pocket_door shower_rect
    ]

    assert_equal 270, CD::BLOCKS.length
    expected_ids.each do |id|
      refute_nil CD::BLOCKS.find { |block| block["id"] == id }, "missing #{id}"
    end
  end

  def test_catalog_contains_the_rich_interior_expansion
    expected_ids = %w[
      bed_double bed_cal_king crib daybed murphy_bed trundle_bed
      custom_closet_run closet_walk_in_l closet_walk_in_u closet_linen
      changing_table table_lamp sofa_4 sectional_right sectional_u chaise
      sofa_bed recliner ottoman bench coffee_table_round side_table
      console_table custom_bookcase floor_lamp rug_rect fireplace dining_2
      dining_8 dining_round_6 bar_stool counter_stool desk_l workstation_pair
      filing_cabinet reception_desk office_printer toilet_wall toilet_squat
      bidet urinal shower_quadrant shower_walk_in tub_shower_combo
      bathtub_freestanding bathtub_corner bathtub_drop_in bathtub_spa
      vanity_double basin_pedestal basin_wall basin_double sink_single dryer
      washer_dryer_stack microwave custom_pantry cabinet_corner freezer sink_utility
    ]

    assert_equal 60, expected_ids.length
    expected_ids.each do |id|
      refute_nil CD::BLOCKS.find { |block| block["id"] == id }, "missing #{id}"
    end
  end

  def test_catalog_contains_the_followup_plan_families
    expected_ids = %w[
      bed_twin_xl bed_toddler bed_loft dresser closet_island shoe_rack
      toilet_round toilet_accessible shower_neo_angle bathtub_clawfoot
      bathtub_soaking fridge_side_by_side wall_oven range_hood
      washer_top_load ironing_board door_bifold door_barn
      window_casement window_slider
    ]

    assert_equal 20, expected_ids.length
    expected_ids.each do |id|
      refute_nil CD::BLOCKS.find { |block| block["id"] == id }, "missing #{id}"
    end
  end

  def test_catalog_contains_the_p0_accuracy_families
    expected_ids = %w[
      bed_twin_us bed_single_eu
      closet_open_deep_500 closet_hinged_deep_1000 closet_shallow_750
      closet_drawer_module_750 closet_walk_in_parallel
      dining_chair dining_table_oval
      accessible_clear_floor accessible_turning_circle shower_accessible_transfer
      shower_accessible_roll_in bathtub_accessible_clearance lavatory_accessible
      cabinet_wall_600 cabinet_drawer_base_600 cabinet_sink_base_600
      cabinet_tall_appliance_600 dishwasher_compact_457 beverage_cooler_600
      kitchen_peninsula window_fixed window_double_hung window_awning
      door_pivot door_french_glazed
    ]

    assert_equal 27, expected_ids.length
    expected_ids.each do |id|
      refute_nil CD::BLOCKS.find { |block| block["id"] == id }, "missing #{id}"
    end
  end

  def test_catalog_contains_the_circulation_music_and_outdoor_additions
    expected = {
      "dressing_table" => "bedroom", "piano_upright" => "living", "piano_grand" => "living",
      "rug_round" => "living", "sideboard" => "dining", "water_heater" => "kitchen",
      "stair_straight" => "openings", "stair_l" => "openings", "stair_u" => "openings", "stair_spiral" => "openings",
      "garage_door_2400" => "openings", "garage_door_4800" => "openings", "ac_condenser" => "site",
      "hot_tub" => "site", "patio_umbrella" => "site", "wheelie_bin" => "site",
      "pool_table" => "living", "table_tennis" => "living", "treadmill" => "living",
      "sun_lounger" => "site", "sun_lounger_pair" => "site",
      "banquet_round_8" => "dining", "banquet_round_10" => "dining", "banquet_rect_6" => "dining",
      "banquet_rect_8" => "dining", "cocktail_table" => "dining", "pool_rect" => "site", "pool_lap" => "site",
      "pool_plunge" => "site", "pool_kidney" => "site", "kitchen_linear_2400" => "kitchen",
      "kitchen_linear_3000" => "kitchen", "kitchen_linear_4200" => "kitchen"
    }
    expected.each do |id, category|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      refute_nil block, "missing #{id}"
      assert_equal category, block["cat"], id
    end
    %w[stair_straight stair_l stair_u stair_spiral].each do |id|
      assert_includes CD.block_by_id(id)["tags"], "stairs", id
    end
    assert_equal({ "piano" => 1, "piano_bench" => 1 }, CD.block_by_id("piano_grand")["set_items"])
  end

  def test_room_categories_have_the_expected_rich_catalog_counts
    expected_counts = {
      "bedroom" => 33,
      "living" => 41,
      "dining" => 20,
      "office" => 13,
      "kitchen" => 37,
      "bathroom" => 34,
      "openings" => 40,
      "site" => 49,
      "annotation" => 3
    }

    expected_counts.each do |category, count|
      actual = CD::BLOCKS.count { |block| block["cat"] == category }
      assert_equal count, actual, category
    end
  end

  def test_closet_family_is_distinct_and_searchable
    ids = %w[custom_wardrobe custom_closet_run closet_walk_in_l closet_walk_in_u closet_linen]
    blocks = ids.map { |id| CD::BLOCKS.find { |block| block["id"] == id } }

    blocks.each do |block|
      refute_nil block
      assert_equal "bedroom", block["cat"]
      assert block["tags"].any? { |tag| tag.index("closet") || tag.index("wardrobe") }, block["id"]
    end
    assert_equal blocks.map { |block| block["prims"] }.uniq.length, blocks.length

    narrow = CD.closet_run_block(1200)
    wide = CD.closet_run_block(2400)
    assert_equal 1200, narrow["w"]
    assert_equal 2400, wide["w"]
    refute_equal narrow["id"], wide["id"]
  end

  def test_expansion_items_use_their_room_categories
    expected_categories = {
      "desk" => "office",
      "task_chair" => "office",
      "conference_6" => "office",
      "coffee_table" => "living",
      "custom_wardrobe" => "bedroom",
      "custom_base_cabinet" => "kitchen",
      "kitchen_island" => "kitchen",
      "range_oven" => "kitchen",
      "dishwasher" => "kitchen",
      "custom_sliding_door" => "openings",
      "custom_pocket_door" => "openings",
      "shower_rect" => "bathroom"
    }

    expected_categories.each do |id, category|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_equal category, block["cat"], id
    end
  end

  def test_every_block_has_normalized_search_tags
    CD::BLOCKS.each do |block|
      tags = block["tags"]
      assert_instance_of Array, tags, "#{block['id']}: tags must be an array"
      refute_empty tags, "#{block['id']}: tags must not be empty"
      assert_equal tags.uniq, tags, "#{block['id']}: tags must be unique"
      tags.each do |tag|
        assert_instance_of String, tag, "#{block['id']}: tag must be a string"
        refute_empty tag, "#{block['id']}: tag must not be empty"
        assert_equal tag.downcase, tag, "#{block['id']}: tag must be lowercase"
      end
    end

    sofa = CD::BLOCKS.find { |block| block["id"] == "sofa_2" }
    toilet = CD::BLOCKS.find { |block| block["id"] == "toilet" }
    wardrobe = CD::BLOCKS.find { |block| block["id"] == "custom_wardrobe" }
    assert_includes sofa["tags"], "couch"
    assert_includes toilet["tags"], "wc"
    assert_includes wardrobe["tags"], "closet"
  end

  def test_runtime_validator_accepts_the_catalog
    CD::BLOCKS.each do |block|
      assert_same block, CD.validate_block!(block), block["id"]
    end
  end

  def test_runtime_validator_rejects_malformed_primitives
    invalid_primitive_sets = [
      [["x", 0, 0, 1, 1]],
      [["r", 0, 0, -1, 1]],
      [["c", 0, 0, Float::INFINITY]],
      [["a", 0, 0, 1, 90, 90]]
    ]

    invalid_primitive_sets.each do |primitives|
      block = {
        "id" => "invalid",
        "name" => "Invalid",
        "cat" => "living",
        "w" => 10,
        "d" => 10,
        "prims" => primitives
      }
      assert_raises(ArgumentError) { CD.validate_block!(block) }
    end
  end

  def test_linework_stays_inside_bounding_box
    tol = 1.0 # mm
    CD::BLOCKS.each do |b|
      b["prims"].each do |p|
        xs, ys = prim_extremes(p)
        xs.each { |x| assert x >= -tol && x <= b["w"] + tol, "#{b['id']}: x=#{x} outside 0..#{b['w']}" }
        ys.each { |y| assert y >= -tol && y <= b["d"] + tol, "#{b['id']}: y=#{y} outside 0..#{b['d']}" }
      end
    end
  end

  def test_door_generator
    d = CD.door_block(800)
    assert_equal "door_800", d["id"]
    assert_equal 800, d["w"]
    assert_equal 100 + 720, d["d"], "frame depth plus the swing"
    arc = d["prims"].find { |p| p[0] == "a" }
    assert_equal 720, arc[3], "swing radius must equal the leaf between the 40 mm frames"
    assert_includes raw_primitives(d), ["r", 0, 0, 40, 100], "hinge-side frame, 40 x 100 like the sliding window's"
    assert_includes raw_primitives(d), ["r", 760, 0, 40, 100], "latch-side frame"
    assert_equal [40, 100], arc[1, 2], "the leaf hangs from the frame's inner face at its face"
    # The open leaf hangs from the frame's inner face and clears both frames;
    # its sides stop at the lock-edge handle plate, as in CAD door blocks.
    assert_includes raw_primitives(d), ["l", 40, 100, 80, 100], "leaf hinge end"
    assert_includes raw_primitives(d), ["l", 40, 820, 80, 820], "leaf free end"
    assert_includes raw_primitives(d), ["r", 10, 735, 100, 40], "handle plate across the leaf, 85 mm from the free end"
    assert_includes raw_primitives(d), ["r", 10, 635, 20, 100], "outer prong, clear of the leaf"

    framed = CD.door_block(800, 60)
    assert_equal 680, framed["prims"].find { |p| p[0] == "a" }[3]
    assert_raises(ArgumentError) { CD.door_block(400, 150) }
  end

  def test_double_door_generator
    d = CD.double_door_block(1500)
    assert_equal 1500, d["w"]
    assert_equal 100 + 710, d["d"]
    assert_equal 2, d["prims"].count { |p| p[0] == "a" }
  end

  def test_window_generator
    w = CD.window_block(950)
    assert_equal 950, w["w"]
    assert_equal 100, w["d"], "a window is its 100 mm frame deep"
  end

  def test_custom_block_dispatch
    assert_equal "door_825", CD.custom_block("door", 825.0)["id"]
    assert_equal "door_double_1300", CD.custom_block("door_double", 1300)["id"]
    assert_equal "window_2000", CD.custom_block("window", 2000)["id"]
    assert_equal "wardrobe_1750", CD.custom_block("wardrobe", 1750)["id"]
    assert_equal "base_cabinet_2700", CD.custom_block("base_cabinet", 2700)["id"]
    assert_equal "sliding_door_2400", CD.custom_block("sliding_door", 2400)["id"]
    assert_equal "pocket_door_900", CD.custom_block("pocket_door", 900)["id"]
    assert_equal "bookcase_1500", CD.custom_block("bookcase", 1500)["id"]
    assert_equal "pantry_1000", CD.custom_block("pantry", 1000)["id"]
    assert_equal "closet_run_2200", CD.custom_block("closet_run", 2200)["id"]
    assert_nil CD.custom_block("nope", 500)
  end

  def test_narrow_parametric_generators_do_not_emit_degenerate_geometry
    [
      CD.wardrobe_block(60), CD.wardrobe_block(60.5), CD.wardrobe_block(100),
      CD.closet_run_block(60), CD.closet_run_block(60.5), CD.closet_run_block(100),
      CD.pantry_block(60), CD.pocket_door_block(60)
    ].each do |block|
      block["prims"].each do |primitive|
        refute primitive[0] == "l" && primitive[1] == primitive[3] &&
                     primitive[2] == primitive[4], "#{block['id']}: zero-length line"
        refute primitive[0] == "r" && (primitive[3] <= 0 || primitive[4] <= 0),
               "#{block['id']}: non-positive rectangle"
      end
    end

    assert_empty CD.wardrobe_block(100)["prims"].select { |primitive| primitive[0] == "c" }
    assert_empty CD.closet_run_block(100)["prims"].select { |primitive| primitive[0] == "c" }
  end

  def test_narrow_sectional_does_not_emit_a_negative_optional_module
    [1600, 1630].each do |width|
      primitives = CD.living_sectional_primitives(0, 0, width, 1850)
      primitives.each do |primitive|
        next unless primitive[0] == "rr"
        assert_operator primitive[3], :>, 0, "sectional #{width}: rounded rect width"
        assert_operator primitive[4], :>, 0, "sectional #{width}: rounded rect height"
      end
    end
  end

  def test_custom_dispatch_enforces_each_generator_bounds
    CD::CUSTOM_BASES.each do |base, spec|
      below = CD.custom_block(base, spec["min"] - 1)
      above = CD.custom_block(base, spec["max"] + 1)
      below_width = base == "pocket_door" ? below["clear_w"] : below["w"]
      above_width = base == "pocket_door" ? above["clear_w"] : above["w"]

      assert_equal spec["min"], below_width, "#{base}: minimum bound"
      assert_equal spec["max"], above_width, "#{base}: maximum bound"
    end
  end

  def test_pocket_door_uses_clear_width_for_a_double_width_assembly
    block = CD.pocket_door_block(900)

    assert_equal "pocket_door_900", block["id"]
    assert_equal 900, block["clear_w"]
    assert_equal 1880, block["w"], "frame, opening, pocket, frame"
    assert_equal 100, block["d"]
    assert_includes raw_primitives(block), ["r", 0, 0, 40, 100]
    assert_includes raw_primitives(block), ["r", 1840, 0, 40, 100]
    leaf = raw_primitives(block).find { |primitive| primitive[0] == "r" && primitive[3] == 900 }
    refute_nil leaf, "leaf is the clear width"
    assert_operator leaf[1] + leaf[3], :<, 1840, "leaf stays inside the pocket"
  end

  def test_new_custom_family_geometry_tracks_width
    expected_depths = {
      "wardrobe" => 600,
      "base_cabinet" => 600,
      "sliding_door" => 100,
      "pocket_door" => 100,
      "bookcase" => 350,
      "pantry" => 600,
      "closet_run" => 650
    }

    expected_depths.each do |base, depth|
      spec = CD::CUSTOM_BASES.fetch(base)
      [spec["min"], spec["default"], spec["max"]].each do |width|
        block = CD.custom_block(base, width)
        expected_width = base == "pocket_door" ? width * 2 + 80 : width
        assert_equal expected_width, block["w"], "#{base}: width"
        assert_equal depth, block["d"], "#{base}: depth"
        assert_same block, CD.validate_block!(block), base
        block["prims"].each do |primitive|
          xs, ys = prim_extremes(primitive)
          xs.each { |x| assert x >= -1.0 && x <= expected_width + 1.0, "#{base}: x=#{x}" }
          ys.each { |y| assert y >= -1.0 && y <= depth + 1.0, "#{base}: y=#{y}" }
        end
      end
    end
  end

  def test_bed_dimensions_and_plan_symbols
    metric_single = CD::BLOCKS.find { |block| block["id"] == "bed_single" }
    us_twin = CD::BLOCKS.find { |block| block["id"] == "bed_twin_us" }
    eu_single = CD::BLOCKS.find { |block| block["id"] == "bed_single_eu" }
    king = CD::BLOCKS.find { |block| block["id"] == "bed_king" }
    twin_xl = CD::BLOCKS.find { |block| block["id"] == "bed_twin_xl" }
    toddler = CD::BLOCKS.find { |block| block["id"] == "bed_toddler" }
    bunk = CD::BLOCKS.find { |block| block["id"] == "bed_bunk" }
    crib = CD::BLOCKS.find { |block| block["id"] == "crib" }

    assert_equal [900, 1900], [metric_single["sleep_w"], metric_single["sleep_d"]]
    assert_match(/UK \/ Metric Single/, metric_single["name"])
    assert_equal [965, 1905], [us_twin["sleep_w"], us_twin["sleep_d"]]
    assert_equal [900, 2000], [eu_single["sleep_w"], eu_single["sleep_d"]]
    assert_equal [1930, 2030], [king["sleep_w"], king["sleep_d"]]
    assert_equal [965, 2030], [twin_xl["sleep_w"], twin_xl["sleep_d"]]
    assert_equal [750, 1450], [toddler["sleep_w"], toddler["sleep_d"]]
    [metric_single, us_twin, eu_single, king, twin_xl].each do |bed|
      assert_includes bed["tags"], "mattress footprint", bed["id"]
    end
    ladder = raw_primitives(bunk).find { |primitive| primitive[0] == "r" && primitive[4] == 120 }
    refute_nil ladder, "bunk ladder at the foot"
    assert_equal 4, bunk["prims"].count { |primitive| primitive[0] == "l" && primitive[2] == 40 && primitive[4] == 160 }
    assert_equal [800, 1400], [crib["sleep_w"], crib["sleep_d"]]
    assert_equal [711, 1330], [crib["interior_w"], crib["interior_d"]]
    assert_includes raw_primitives(crib), ["r", 594.5, 35, 711, 1330]
    crib_slats = crib["prims"].count do |primitive|
      primitive[0] == "l" && (primitive[3] - primitive[1]).abs == 44.5
    end
    assert_equal 26, crib_slats
  end

  def test_every_required_bed_arrangement_has_two_symmetric_nightstands
    expected_sleep_dimensions = {
      "bed_single" => [900, 1900],
      "bed_twin_us" => [965, 1905],
      "bed_single_eu" => [900, 2000],
      "bed_queen" => [1530, 2030],
      "bed_king" => [1930, 2030],
      "bed_bunk" => [900, 1900],
      "bed_double" => [1370, 1900],
      "bed_cal_king" => [1830, 2130],
      "bed_twin_xl" => [965, 2030],
      "bed_toddler" => [750, 1450],
      "bed_loft" => [1500, 2000],
      "crib" => [800, 1400],
      "daybed" => [1000, 2000],
      "murphy_bed" => [1600, 2200],
      "trundle_bed" => [1600, 2000],
      "sofa_bed" => [2100, 1500]
    }

    assert_equal expected_sleep_dimensions.keys.sort, CD::NIGHTSTAND_BED_IDS.sort
    transformed = expected_sleep_dimensions.map do |id, dimensions|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      sleep_w, sleep_d = dimensions
      stand_y = sleep_d - 400
      right_x = sleep_w + 650

      assert_equal [sleep_w, sleep_d], [block["sleep_w"], block["sleep_d"]], id
      assert_equal [sleep_w + 1100, sleep_d], [block["w"], block["d"]], id
      assert_equal 2, block["nightstand_count"], id
      assert_equal true, block["preset"], id
      assert_equal CD::BED_SET_ITEMS.fetch(id), block["set_items"], id
      assert_match(/\+ Nightstands\z/, block["name"], id)
      assert_includes block["tags"], "nightstand", id
      assert_includes block["tags"], "bedside table", id
      [0, right_x].each do |x|
        assert_includes raw_primitives(block), ["rr", x, stand_y, 450, 400, 18.0], id
        lamp = raw_primitives(block).find do |primitive|
          primitive[0] == "c" && primitive[1] == x + 225 && primitive[2] == stand_y + 200 && primitive[3] > 100
        end
        refute_nil lamp, "#{id}: lamp centred on the nightstand"
      end
      block
    end

    assert_equal transformed.length, transformed.map { |block| block["prims"] }.uniq.length
  end

  def test_non_bed_blocks_are_not_nightstand_transformed
    untouched = CD::BLOCKS.reject { |block| CD::NIGHTSTAND_BED_IDS.include?(block["id"]) }
    untouched.each do |block|
      refute block.key?("sleep_w"), block["id"]
      refute block.key?("sleep_d"), block["id"]
      refute block.key?("nightstand_count"), block["id"]
      refute_match(/\+ Nightstands\z/, block["name"], block["id"])
    end
  end

  def test_laundry_appliances_use_top_view_linework
    %w[washer dryer washer_dryer_stack microwave wall_oven dishwasher].each do |id|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_includes raw_primitives(block), ["r", 0, 0, block["w"], block["d"]]
      assert block["prims"].any? { |primitive| primitive[-1] == "thin" }, "#{id}: top detail"
      circles = block["prims"].select { |primitive| primitive[0] == "c" }
      circles.each do |circle|
        assert_operator circle[3], :<=, 30, "#{id}: front-elevation drum circle"
      end
    end

    top_load = CD::BLOCKS.find { |block| block["id"] == "washer_top_load" }
    assert_includes raw_primitives(top_load), ["r", 0, 0, 700, 700]

    freezer = CD::BLOCKS.find { |block| block["id"] == "freezer" }
    assert_equal "Chest Freezer", freezer["name"]
  end

  def test_desk_peripherals_are_drawn_at_realistic_scale
    desk = CD::BLOCKS.find { |block| block["id"] == "desk" }

    keyboard = desk["prims"].find { |primitive| primitive[0] == "rr" && primitive[3] < 500 }
    mouse = desk["prims"].find { |primitive| primitive[0] == "e" }

    refute_nil keyboard, "keyboard rounded rect missing"
    assert_equal [430, 150], [keyboard[3], keyboard[4]], "keyboard footprint"
    refute_nil mouse, "mouse ellipse missing"
    # Ellipse primitives store radii, so these values produce a 60 x 95 mm
    # overall footprint rather than a 120 x 190 mm mouse.
    assert_equal [60, 95], [mouse[3] * 2, mouse[4] * 2], "mouse footprint"
    # Peripherals must stay clear of the monitor pedestal (x >= 1050).
    assert_operator keyboard[1] + keyboard[3], :<=, 1050
    assert_operator mouse[1] + mouse[3], :<=, 1050
  end

  def test_casegoods_are_top_view_footprints_not_front_elevations
    dresser = CD::BLOCKS.find { |block| block["id"] == "dresser" }
    filing = CD::BLOCKS.find { |block| block["id"] == "filing_cabinet" }

    [dresser, filing].each do |block|
      assert block["prims"].all? { |p| %w[r l].include?(p[0]) }, "plan carcass, fronts and partitions only"
      assert_includes raw_primitives(block), ["r", 0, 0, block["w"], block["d"]]
      assert_includes raw_primitives(block), ["r", 25, 25, block["w"] - 50, block["d"] - 50]
    end
  end

  def test_accessible_templates_have_distinct_regulated_footprints
    wc = CD::BLOCKS.find { |block| block["id"] == "toilet_accessible" }
    assert_equal [1525, 1420], [wc["w"], wc["d"]]
    assert_operator wc["centerline_x"], :>=, 405
    assert_operator wc["centerline_x"], :<=, 455
    assert_includes raw_primitives(wc), ["r", 0, 0, 1525, 1420]

    expected = {
      "accessible_clear_floor" => [760, 1220],
      "accessible_turning_circle" => [1525, 1525],
      "shower_accessible_transfer" => [915, 2135],
      "shower_accessible_roll_in" => [1525, 1520],
      "bathtub_accessible_clearance" => [1525, 1520],
      "lavatory_accessible" => [760, 1770]
    }
    expected.each do |id, dimensions|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_equal dimensions, [block["w"], block["d"]], id
      assert_includes block["tags"], "wheelchair", id
    end

    turning = CD::BLOCKS.find { |block| block["id"] == "accessible_turning_circle" }
    assert_includes raw_primitives(turning), ["c", 762.5, 762.5, 762.5]
    transfer = CD::BLOCKS.find { |block| block["id"] == "shower_accessible_transfer" }
    assert_includes raw_primitives(transfer), ["r", 0, 1220, 915, 915]
    roll_in = CD::BLOCKS.find { |block| block["id"] == "shower_accessible_roll_in" }
    assert_includes raw_primitives(roll_in), ["r", 0, 760, 1525, 760]
  end

  def test_practical_closet_modules_cover_width_and_depth_variants
    expected = {
      "closet_open_deep_500" => [500, 580],
      "closet_hinged_deep_1000" => [1000, 1080],
      "closet_shallow_750" => [750, 350],
      "closet_drawer_module_750" => [750, 580],
      "closet_walk_in_parallel" => [2600, 2400]
    }
    expected.each do |id, dimensions|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_equal dimensions, [block["w"], block["d"]], id
      assert block["tags"].any? { |tag| tag.index("closet") || tag.index("wardrobe") }, id
    end

    hinged = CD::BLOCKS.find { |block| block["id"] == "closet_hinged_deep_1000" }
    assert_equal 580, hinged["body_d"]
    assert_equal 2, hinged["prims"].count { |primitive| primitive[0] == "a" }
    parallel = CD::BLOCKS.find { |block| block["id"] == "closet_walk_in_parallel" }
    assert_includes raw_primitives(parallel), ["rr", 925, 1750, 750, 500, 40.0]
  end

  def test_kitchen_modules_cover_core_casework_and_compact_appliances
    expected = {
      "cabinet_wall_600" => [600, 350],
      "cabinet_drawer_base_600" => [600, 600],
      "cabinet_sink_base_600" => [600, 600],
      "cabinet_tall_appliance_600" => [600, 600],
      "dishwasher_compact_457" => [457, 600],
      "beverage_cooler_600" => [600, 600],
      "kitchen_peninsula" => [2400, 900]
    }
    expected.each do |id, dimensions|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_equal "kitchen", block["cat"], id
      assert_equal dimensions, [block["w"], block["d"]], id
      assert_includes raw_primitives(block), ["r", 0, 0, block["w"], block["d"]]
    end
  end

  def test_opening_variants_and_bifold_extent_are_accurate
    expected = {
      "window_fixed" => [1200, 100],
      "window_double_hung" => [1200, 200],
      "window_awning" => [1200, 600],
      "door_pivot" => [1000, 920],
      "door_french_glazed" => [1800, 960]
    }
    expected.each do |id, dimensions|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_equal dimensions, [block["w"], block["d"]], id
    end

    pivot = CD::BLOCKS.find { |block| block["id"] == "door_pivot" }
    assert_equal 2, pivot["prims"].count { |primitive| primitive[0] == "a" }
    french = CD::BLOCKS.find { |block| block["id"] == "door_french_glazed" }
    assert_equal 2, french["prims"].count { |primitive| primitive[0] == "a" }
    awning = CD::BLOCKS.find { |block| block["id"] == "window_awning" }
    assert_includes raw_primitives(awning), ["r", 40, 100, 1120, 400]
    assert_equal "dashed", awning["prims"].find { |primitive| primitive[0] == "r" && primitive[2] == 100 }[-1]

    bifold = CD::BLOCKS.find { |block| block["id"] == "door_bifold" }
    max_y = bifold["prims"].map { |primitive| prim_extremes(primitive)[1].max }.max
    assert_equal 318, bifold["d"]
    assert_in_delta bifold["d"], max_y, 0.001
  end

  def test_indoor_air_conditioners_are_catalogued
    {
      "ac_wall_split" => [820, 215], "ac_cassette_4way" => [950, 950],
      "ac_cassette_4way_mini" => [620, 620], "ac_cassette_1way" => [1200, 460]
    }.each do |id, size|
      block = CD.block_by_id(id)
      refute_nil block, id
      assert_equal size, [block["w"], block["d"]], id
      assert_includes block["tags"], "air conditioner", id
    end
    four = raw_primitives(CD.block_by_id("ac_cassette_4way"))
    assert_equal 4, four.count { |p| p[0] == "rr" && [p[3], p[4]].max > 500 && [p[3], p[4]].min < 60 }, "a vane outlet on every side"
    one = raw_primitives(CD.block_by_id("ac_cassette_1way"))
    assert_equal 1, one.count { |p| p[0] == "rr" && p[3] > 900 && p[4] < 60 }, "one long vane outlet"
  end

  def test_corner_sofa_set_reads_as_two_sofas_meeting_at_a_seam
    block = CD.block_by_id("living_set_corner_280")
    seats = raw_primitives(block).select { |p| p[0] == "rr" && p[3].between?(500, 1000) && p[4].between?(500, 1000) }
    assert_equal 5, seats.length, "three seats on the top sofa (with the corner) and two on the left one"
    assert_equal 3, seats.count { |p| p[2] > 1800 }, "top sofa"
    assert_equal 2, seats.count { |p| p[2] < 1800 }, "left sofa"
    assert_includes raw_primitives(block), ["l", 0, 1800.0, 1000.0, 1800.0], "seam between the two sofas"
    refute seats.any? { |p| p[4] > 1200 }, "no full-length chaise cushion"
  end

  def test_dining_set_names_match_bundled_geometry
    set_ids = %w[dining_2 dining_4 dining_6 dining_8 dining_round dining_round_6]
    set_ids.each do |id|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_match(/\ADining Set/, block["name"], id)
      assert_includes block["tags"], "dining set", id
    end

    chair = CD::BLOCKS.find { |block| block["id"] == "dining_chair" }
    oval = CD::BLOCKS.find { |block| block["id"] == "dining_table_oval" }
    assert_includes chair["tags"], "standalone"
    assert_includes oval["tags"], "table only"
    assert_equal [1800, 900], [oval["w"], oval["d"]]
  end

  def test_complete_living_and_transport_expansions_are_present
    expected_ids = %w[
      living_set_compact_loveseat living_set_family living_set_two_sofas
      living_set_sectional living_set_tv_lounge living_set_fireplace
      living_set_formal living_set_u_shaped living_set_corner_280
      car_compact car_suv car_pickup car_panel_van car_sports scooter
      motorcycle_standard motorcycle_touring motorcycle_sport bicycle
    ]

    assert_equal 19, expected_ids.length
    expected_ids.each do |id|
      refute_nil CD::BLOCKS.find { |block| block["id"] == id }, "missing #{id}"
    end
  end

  def test_every_preset_has_consistent_nonempty_metadata_and_geometry
    presets = CD::BLOCKS.select { |block| block["preset"] }
    assert_equal 57, presets.length

    presets.each do |block|
      items = block["set_items"]
      assert_instance_of Hash, items, block["id"]
      refute_empty items, block["id"]
      assert_includes block["tags"], "complete set", block["id"]
      assert_includes block["tags"], "room preset", block["id"]
      items.each do |item, count|
        assert_instance_of String, item, block["id"]
        refute_empty item, block["id"]
        assert_instance_of Integer, count, "#{block['id']}: #{item}"
        assert_operator count, :>, 0, "#{block['id']}: #{item}"
      end
      block["prims"].each do |primitive|
        xs, ys = prim_extremes(primitive)
        xs.each { |x| assert x >= -1.0 && x <= block["w"] + 1.0, "#{block['id']}: x=#{x}" }
        ys.each { |y| assert y >= -1.0 && y <= block["d"] + 1.0, "#{block['id']}: y=#{y}" }
      end
    end

    CD::BLOCKS.select { |block| block["name"] =~ /\bSet\b/ }.each do |block|
      assert_equal true, block["preset"], block["id"]
      assert_instance_of Hash, block["set_items"], block["id"]
      refute_empty block["set_items"], block["id"]
    end
    CD::BLOCKS.select { |block| block.key?("set_items") }.each do |block|
      assert_equal true, block["preset"], block["id"]
    end
  end

  def test_living_room_presets_are_complete_and_distinct
    sets = CD::BLOCKS.select { |block| block["id"].index("living_set_") == 0 }
    assert_equal 10, sets.length

    sets.each do |block|
      items = block["set_items"]
      assert_equal "living", block["cat"], block["id"]
      assert_match(/\ALiving Room Set — /, block["name"], block["id"])
      assert_operator items.fetch("sofa", 0), :>=, 1, block["id"]
      assert_operator items.fetch("seats", 0), :>=, 2, block["id"]
      assert_operator items.fetch("coffee_table", 0), :>=, 1, block["id"]
      ["living room set", "complete set", "room preset"].each do |tag|
        assert_includes block["tags"], tag, block["id"]
      end
    end
    assert_equal sets.length, sets.map { |block| block["prims"] }.uniq.length
  end

  def test_advertised_dining_conference_and_workstation_counts_match_geometry
    dining_counts = {
      "dining_2" => 2,
      "dining_4" => 4,
      "dining_6" => 6,
      "dining_8" => 8,
      "dining_round" => 4,
      "dining_round_6" => 6
    }
    dining_counts.each do |id, expected_chairs|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      chairs = chair_backs(block)
      assert_equal expected_chairs, chairs, id
      assert_equal expected_chairs, block["set_items"]["dining_chair"], id
      assert_equal expected_chairs, block["set_items"]["seats"], id
    end

    conference = CD::BLOCKS.find { |block| block["id"] == "conference_6" }
    conference_chairs = chair_backs(conference)
    assert_equal "Conference Set - 6 Seats", conference["name"]
    assert_equal 6, conference_chairs
    assert_equal 6, conference["set_items"]["chair"]

    workstation = CD::BLOCKS.find { |block| block["id"] == "workstation_pair" }
    assert_equal "Workstation Cluster - 4 Seats", workstation["name"]
    assert_equal 4, chair_backs(workstation)
    monitor_count = workstation["prims"].count do |primitive|
      primitive[0] == "r" && primitive[3] == 440 && primitive[4] == 40 && primitive[-1] == "normal"
    end
    assert_equal 4, monitor_count
    assert_equal 4, workstation["set_items"]["task_chair"]
    assert_equal 4, workstation["set_items"]["monitor"]
  end

  def test_sofa_modules_are_complete_and_all_blocks_have_unique_primitives
    { "sofa_2" => 2, "sofa_3" => 3, "sofa_4" => 4 }.each do |id, expected_seats|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      # One seat cushion per seat; each arm meets the deck on a full-depth edge.
      seats = block["prims"].count { |primitive| primitive[0] == "rr" && primitive[-1] == "normal" }
      arm = CD.sofa_arm(block["w"])
      arms = block["prims"].count do |primitive|
        primitive[0] == "l" && [arm, block["w"] - arm].include?(primitive[1]) &&
          primitive[1] == primitive[3] && (primitive[4] - primitive[2]).abs == block["d"]
      end
      assert_equal expected_seats, seats, id
      assert_equal 2, arms, id
    end

    CD::BLOCKS.each do |block|
      assert_equal block["prims"].uniq, block["prims"], "#{block['id']}: duplicate primitive"
    end
  end

  def test_plan_only_casework_and_laundry_cleanup
    %w[washer dryer washer_dryer_stack].each do |id|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_empty block["prims"].select { |primitive| primitive[0] == "c" }, id
    end

    island = CD::BLOCKS.find { |block| block["id"] == "closet_island" }
    assert island["prims"].all? { |p| %w[r l].include?(p[0]) }
    assert_includes raw_primitives(island), ["r", 25, 25, 1450, 750]
    linen = CD::BLOCKS.find { |block| block["id"] == "closet_linen" }
    assert_empty linen["prims"].select { |primitive| %w[a c].include?(primitive[0]) }
    pantry = CD.pantry_block(900)
    assert_empty pantry["prims"].select { |primitive| %w[a c].include?(primitive[0]) }

    console = CD::BLOCKS.find { |block| block["id"] == "console_table" }
    assert_equal 2, console["prims"].count { |primitive| primitive[0] == "r" }
    assert_equal 0, console["prims"].count { |primitive| primitive[0] == "c" }, "top view must not invent exposed legs"
    sink = CD::BLOCKS.find { |block| block["id"] == "sink_double" }
    assert_equal "Double Kitchen Sink", sink["name"]
  end

  def test_transport_family_has_realistic_distinct_top_view_footprints
    expected = {
      "car" => [1800, 4600],
      "car_compact" => [1750, 4000],
      "car_suv" => [1950, 4800],
      "car_pickup" => [2000, 5400],
      "car_panel_van" => [2050, 5200],
      "car_sports" => [1900, 4400],
      "scooter" => [700, 1900],
      "motorcycle_standard" => [800, 2200],
      "motorcycle_touring" => [1000, 2600],
      "motorcycle_sport" => [800, 2250],
      "bicycle" => [650, 1800]
    }
    blocks = expected.map do |id, dimensions|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_equal "site", block["cat"], id
      assert_equal dimensions, [block["w"], block["d"]], id
      block
    end
    assert_equal blocks.length, blocks.map { |block| block["prims"] }.uniq.length

    %w[car car_compact car_suv car_pickup car_panel_van car_sports].each do |id|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      # Rounded body, curved windscreen glass and two wing mirrors that sit
      # inside the declared width.
      glass = block["prims"].count { |primitive| primitive[0] == "b" }
      mirrors = block["prims"].count do |primitive|
        primitive[0] == "rr" && primitive[3] == 70 && [0, block["w"] - 70].include?(primitive[1])
      end
      assert_operator glass, :>=, 2, "#{id}: curved glass"
      assert_equal 2, mirrors, "#{id}: wing mirrors"
      refute block["prims"].any? { |primitive| primitive[-1] == "dashed" }, "#{id}: tyres are not drawn in plan"
    end
    %w[scooter motorcycle_standard motorcycle_touring motorcycle_sport bicycle].each do |id|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      wheels = block["prims"].count do |primitive|
        primitive[0] == "rr" && primitive[3] <= block["w"] * 0.17 && primitive[4] >= block["d"] * 0.20
      end
      if id == "bicycle"
        # The front tyre is broken where the handlebar passes over it.
        sides = block["prims"].count { |p| p[0] == "l" && p[1] == p[3] && (p[4] - p[2]).abs >= 200 && p[-1] == "normal" }
        wheels += 1 if sides >= 4
      end
      assert_operator wheels, :>=, 2, "#{id}: two narrow tires seen from above"
    end

    aliases = {
      "car" => "sedan",
      "car_compact" => "small car",
      "car_suv" => "large car",
      "car_pickup" => "pickup truck",
      "car_panel_van" => "cargo van",
      "car_sports" => "sports car",
      "scooter" => "motorbike",
      "motorcycle_standard" => "motorbike",
      "motorcycle_touring" => "large motorcycle",
      "motorcycle_sport" => "sport bike",
      "bicycle" => "bike"
    }
    aliases.each do |id, tag|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      assert_includes block["tags"], tag, id
    end
  end

  def test_fractional_custom_dimensions_have_distinct_identity
    narrow = CD.door_block(900.1)
    wide = CD.door_block(900.9)

    assert_equal "door_900_1", narrow["id"]
    assert_equal "door_900_9", wide["id"]
    refute_equal narrow["id"], wide["id"]
    refute_equal narrow["name"], wide["name"]
    refute_equal CD.geometry_key(narrow), CD.geometry_key(wide)
  end

  def test_custom_bases_are_sane
    CD::CUSTOM_BASES.each do |base, spec|
      assert spec["min"] < spec["max"], "#{base}: min >= max"
      assert spec["default"] >= spec["min"] && spec["default"] <= spec["max"],
             "#{base}: default outside range"
      refute_nil CD.custom_block(base, spec["default"]), "#{base}: generator missing"
    end
  end

  def test_line_styles_align_with_expanded_segments
    %w[chair door_900 toilet shower car].each do |id|
      block = CD::BLOCKS.find { |candidate| candidate["id"] == id }
      styles = CD.segment_styles_for(block)
      segments = CD.segment_coords_for(block)
      assert_equal segments.length, styles.length, id
      styles.each do |style|
        assert_includes CD::ALLOWED_LINE_STYLES, style, id
      end
    end

    chair = CD::BLOCKS.find { |candidate| candidate["id"] == "chair" }
    assert_equal ["normal"], CD.segment_styles_for(chair).uniq
    bed = CD::BLOCKS.find { |candidate| candidate["id"] == "bed_queen" }
    assert_includes CD.segment_styles_for(bed), "thin"

    door = CD.door_block(900)
    assert_includes CD.segment_styles_for(door), "dashed"

    explicit = {
      "id" => "styled", "name" => "Styled", "cat" => "living",
      "w" => 100, "d" => 100,
      "prims" => [["r", 0, 0, 100, 100, "thick"], ["c", 50, 50, 10, "thin"]]
    }
    assert_same explicit, CD.validate_block!(explicit)
    assert_equal ["thick"] * 4 + ["thin"] * CD::ARC_SEGMENTS,
                 CD.segment_styles_for(explicit)

    bad_style = {
      "id" => "bad_style", "name" => "Bad Style", "cat" => "living",
      "w" => 100, "d" => 100, "prims" => [["r", 0, 0, 100, 100, "glow"]]
    }
    assert_raises(ArgumentError) { CD.validate_block!(bad_style) }
  end

  private

  # Every chair in the drafting standard carries one 420 x 84 mm back band.
  # Chairs on the axes keep a native 420 x 84 back band; a chair turned to
  # another angle draws each of its two outlines with four curved corners.
  def chair_backs(block)
    square = block["prims"].count do |primitive|
      primitive[0] == "rr" && primitive[-1] == "normal" &&
        [[420, 84], [84, 420]].include?([primitive[3].round(3), primitive[4].round(3)])
    end
    square + block["prims"].count { |primitive| primitive[0] == "b" } / 8
  end

  # Conservative x/y extremes a primitive can reach (circle/arc = full circle).
  def prim_extremes(p)
    case p[0]
    when "l" then [[p[1], p[3]], [p[2], p[4]]]
    when "r" then [[p[1], p[1] + p[3]], [p[2], p[2] + p[4]]]
    when "c" then [[p[1] - p[3], p[1] + p[3]], [p[2] - p[3], p[2] + p[3]]]
    when "a"
      # sample the actual sweep rather than assuming a full circle
      xs = []
      ys = []
      (0..24).each do |i|
        ang = (p[4] + (p[5] - p[4]) * i / 24.0) * Math::PI / 180.0
        xs << p[1] + p[3] * Math.cos(ang)
        ys << p[2] + p[3] * Math.sin(ang)
      end
      [xs.minmax, ys.minmax]
    when "e"
      [[p[1] - p[3], p[1] + p[3]], [p[2] - p[4], p[2] + p[4]]]
    when "rr"
      [[p[1], p[1] + p[3]], [p[2], p[2] + p[4]]]
    when "b"
      # a cubic bezier stays inside the convex hull of its control points
      xs = [p[1], p[3], p[5], p[7]]
      ys = [p[2], p[4], p[6], p[8]]
      [xs.minmax, ys.minmax]
    end
  end
end
