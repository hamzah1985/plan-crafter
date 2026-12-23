# frozen_string_literal: true
require_relative "test_helper"
require "json"
require "digest"

class SymbolDesignTest < Minitest::Test
  CD = Demchenko::CadDrawer
  CONTRACT = JSON.parse(File.read(File.join(__dir__, "fixtures/catalog_contract.json")))

  def setup
    Sketchup.reset_runtime!
  end

  def test_redesign_preserves_every_catalog_identity_dimension_and_arrangement
    assert_equal CONTRACT.map { |b| b["id"] }, CD::BLOCKS.map { |b| b["id"] }
    CONTRACT.each do |original|
      block = CD.block_by_id(original["id"])
      original.each do |key, value|
        next if key == "contours_sha256"
        assert_equal value, block[key], "#{block['id']}: #{key} planning contract changed"
      end
      assert_equal CD::SYMBOL_DESIGN_EDITION, block["design_edition"], block["id"]
    end
  end

  def test_every_object_is_redrawn_and_clearance_contours_are_preserved
    # Coordinates captured from primitives verified against the original catalog hashes.
    # Floating point formatting and curve calculations can differ across Ruby platforms.
    contours = JSON.parse(File.read(File.join(__dir__, "fixtures/clearance_contours.json")))
    CONTRACT.each do |original|
      block = CD.block_by_id(original["id"])
      raw = block["prims"].map do |p|
        (p[-1].is_a?(String) ? p[0...-1] : p).map { |v| v.is_a?(Numeric) ? v.to_f : v }
      end
      digest = Digest::SHA256.hexdigest(JSON.generate(raw))
      if CD::CLEARANCE_SYMBOLS.include?(block["id"])
        expected = contours.fetch(block["id"])
        assert_equal expected.length, raw.length, block["id"]
        expected.zip(raw).each_with_index do |(reference, actual), index|
          label = "#{block['id']} primitive #{index}"
          assert_equal reference.length, actual.length, label
          reference.zip(actual).each_with_index do |(value, coordinate), field|
            if value.is_a?(Numeric)
              assert_in_delta value, coordinate, 1e-9, "#{label} field #{field}"
            else
              assert_equal value, coordinate, label
            end
          end
        end
        assert_equal "dashed", block["prims"][0][-1], "#{block['id']}: clearance must read separately"
      else
        refute_equal original["contours_sha256"], digest, "#{block['id']}: missing geometry redesign"
      end
    end
  end

  def test_native_components_and_dialog_share_every_redesigned_contour
    Sketchup.active_model = Sketchup::Test::Model.new
    CD::BLOCKS.reject { |b| b["custom"] }.each do |block|
      definition = CD.definition_for(block)
      assert CD.definition_geometry_matches?(definition, block), "#{block['id']}: native geometry drift"
      coords, styles = CD.expanded_coords_and_styles(block)
      payload = CD.dialog_block(block)
      assert_equal coords, payload["segments"], block["id"]
      assert_equal styles, payload["lineStyles"], block["id"]
      assert_equal coords.length, styles.length, block["id"]
      assert styles.all? { |style| CD::ALLOWED_LINE_STYLES.include?(style) }, block["id"]
    end
  end

  def test_all_parametric_families_keep_preview_and_placement_in_sync
    Sketchup.active_model = Sketchup::Test::Model.new
    CD::CUSTOM_BASES.each do |base, spec|
      [spec["min"], spec["default"] + 0.125, spec["max"]].each do |width|
        Sketchup.set_default(CD::PREF_KEY, "custom_#{base}", width)
        generated = CD.custom_block(base, width)
        assert_same generated, CD.validate_block!(generated)
        card = CD.dialog_block(CD.block_by_id("custom_#{base}"))
        coords, styles = CD.expanded_coords_and_styles(generated)
        assert_equal coords, card["segments"], "#{base} #{width}: preview"
        assert_equal styles, card["lineStyles"], "#{base} #{width}: pens"
        assert CD.definition_geometry_matches?(CD.definition_for(generated), generated), "#{base} #{width}: native"
      end
    end
  end

  # Visible parts abut or nest; they never cross. Only hidden (dashed) lines
  # may pass under anything; hanger strokes meet their rail rather than cross.
  def test_visible_parts_of_every_drawing_abut_or_nest_without_crossing
    crossings = []
    CD::BLOCKS.each do |block|
      next if CD::CLEARANCE_SYMBOLS.include?(block["id"])
      crossings.concat(crossings_in(block, block["id"]))
    end
    assert_empty crossings
  end

  # Regenerated sizes and options follow the same rule: wide stairs clip
  # their nosings at the break, chairs around an oval stop at its edge.
  def test_regenerated_variants_keep_parts_from_crossing
    Sketchup.active_model = Sketchup::Test::Model.new
    variants = [
      ["stair_straight", { "width" => 1400, "depth" => 6000 }, {}],
      ["stair_straight", { "width" => 700, "depth" => 2300 }, {}],
      ["stair_l", { "width" => 4000, "depth" => 3000 }, {}],
      ["stair_u", { "width" => 2800, "depth" => 4200 }, {}],
      ["stair_u", { "width" => 1300, "depth" => 2500 }, {}],
      ["stair_winder", { "width" => 4000, "depth" => 3200 }, {}],
      ["kitchen_l_3000", { "width" => 3600, "depth" => 3000 }, { "sink" => "left", "hob" => "gas" }],
      ["kitchen_u_3000", {}, { "sink" => "right", "fridge" => "right", "tall" => "oven" }],
      ["kitchen_galley_3000", { "width" => 4200 }, { "sink" => "left" }],
      ["garden_bed_linear", { "width" => 8000, "depth" => 1500 }, { "spacing" => 300 }],
      ["garden_bed_linear", {}, { "planting" => "hedge", "edging" => "raised" }],
      ["garden_bed_linear", {}, { "planting" => "grasses", "edging" => "none" }],
      ["ramp", { "width" => 1500, "depth" => 20000 }, {}],
      ["parking_accessible", { "width" => 3900, "depth" => 5500 }, {}],
      ["window_bay", { "width" => 3000, "depth" => 700 }, {}],
      ["wall", { "depth" => 300 }, { "construction" => "cavity" }],
      ["pool_equipment_pad", { "width" => 4000, "depth" => 1600 }, { "pumps" => 3 }],
      ["pool_equipment_pad", {}, { "pumps" => 2, "heater" => "gas", "filter" => "cartridge" }],
      ["bath_linear_3000", { "depth" => 1750 }, { "door" => "right", "hinge" => "right", "wc" => "wall" }],
      ["bath_square_2000", { "width" => 2200, "depth" => 2200 }, { "basin" => "wall", "hinge" => "right" }],
      ["bath_linear_3000", { "width" => 1500, "depth" => 2700 }, {}],
      ["bath_square_2000", { "width" => 1800, "depth" => 1800 }, {}],
      ["wall", { "depth" => 100 }, { "construction" => "stud", "ends" => "none" }],
      ["stair_spiral", { "width" => 1300, "depth" => 2200 }, {}],
      ["dining_round", { "width" => 1600, "depth" => 1100 }, { "seats" => 7 }],
      ["dining_round", { "width" => 2600, "depth" => 1600 }, { "seats" => 10 }],
      ["dining_6", { "width" => 2200, "depth" => 1000 }, { "shape" => "oval", "ends" => "on", "seats" => 8 }],
      ["custom_base_cabinet", {}, { "sink" => "left", "hob" => "gas" }]
    ]
    crossings = variants.flat_map do |id, dims, options|
      crossings_in(CD.resized_block(CD.block_by_id(id), dims, options), "#{id} #{dims} #{options}")
    end
    assert_empty crossings
  end

  # Walls drawn corner by corner mitre their corners: faces meet exactly and
  # the build-up of each segment is clipped at the mitre, in every
  # construction, on either side, open or closed.
  def test_wall_runs_mitre_their_corners_without_crossing
    source = CD.block_by_id("wall")
    runs = [
      [[[0, 0], [3000, 0], [3000, 2000]], false, 1, "hatch", 200.0],
      [[[0, 0], [3000, 0], [3000, 2000]], false, -1, "hatch", 200.0],
      [[[0, 0], [4000, 0], [4000, 3000], [0, 3000]], true, 1, "cavity", 300.0],
      [[[0, 0], [2000, 0], [3500, 1500], [3500, 3000]], false, 1, "stud", 100.0],
      [[[0, 0], [2500, 0], [2500, -1800], [5000, -1800]], false, -1, "outline", 150.0]
    ]
    crossings = runs.flat_map do |pts, closed, side, construction, t|
      options = CD.configuration_for(source).merge("construction" => construction)
      block, = CD.wall_run_block(source, pts, side, options, closed, t)
      CD.validate_block!(block)
      pieces = CD.wall_segment_blocks(source, pts, side, options, closed, t).map(&:first)
      pieces.each { |piece| CD.validate_block!(piece) }
      crossings_in(block, "#{construction} #{side} #{closed}") +
        pieces.flat_map { |piece| crossings_in(piece, "piece #{construction} #{side} #{closed}") }
    end
    assert_empty crossings
  end

  def test_pivot_door_leaf_turns_on_its_pivot
    door = CD.block_by_id("door_pivot")["prims"]
    pivot = door.find { |p| p[0] == "c" }
    leaf = door.find { |p| p[0] == "r" }
    swings = door.select { |p| p[0] == "a" }
    assert_in_delta leaf[1] + leaf[3] / 2.0, pivot[1], 1e-9, "the leaf is centred on the pivot"
    assert_operator leaf[2], :<, pivot[2]
    assert_operator leaf[2] + leaf[4], :>, pivot[2]
    assert_equal [[pivot[1], pivot[2]]], swings.map { |a| [a[1], a[2]] }.uniq, "both swings turn about the pivot"
    assert_in_delta leaf[4], swings.sum { |a| a[3] }, 1e-9, "swing and counter-swing make up the leaf"
  end

  def test_redesign_does_not_reprocess_or_mutate_a_finished_symbol
    CD::BLOCKS.each do |block|
      before = Marshal.dump(block)
      assert_same block, CD.draft_symbol(block)
      assert_equal before, Marshal.dump(block)
      assert_equal block, CD.draft_linework(block), block["id"]
    end
  end

  private

  def crossings_in(block, label)
    parts = block["prims"].each_with_object([]) do |p, out|
      style = p[-1].is_a?(String) ? p[-1] : "normal"
      next if style == "dashed"
      segs = CD.append_primitive_coords([], p, 0, 0)
      xs = segs.flat_map { |s| [s[0], s[2]] }
      ys = segs.flat_map { |s| [s[1], s[3]] }
      out << [p, style, segs, [xs.min, ys.min, xs.max, ys.max]]
    end
    found = []
    parts.combination(2) do |a, b|
      next if a[3][2] < b[3][0] || b[3][2] < a[3][0] || a[3][3] < b[3][1] || b[3][3] < a[3][1]
      if a[2].any? { |s| b[2].any? { |t| crossing?(s, t) } }
        found << "#{label}: #{a[0].inspect[0, 50]} x #{b[0].inspect[0, 50]}"
      end
    end
    found
  end

  # A proper crossing: the segments meet at least 0.5 mm inside both, so
  # parts that share an edge or touch at an end are not crossings.
  def crossing?(a, b)
    x1, y1, x2, y2 = a
    x3, y3, x4, y4 = b
    den = (x2 - x1) * (y4 - y3) - (y2 - y1) * (x4 - x3)
    return false if den.abs < 1e-9
    t = ((x3 - x1) * (y4 - y3) - (y3 - y1) * (x4 - x3)) / den
    u = ((x3 - x1) * (y2 - y1) - (y3 - y1) * (x2 - x1)) / den
    te = 0.5 / [Math.hypot(x2 - x1, y2 - y1), 1e-9].max
    ue = 0.5 / [Math.hypot(x4 - x3, y4 - y3), 1e-9].max
    t > te && t < 1 - te && u > ue && u < 1 - ue
  end
end
