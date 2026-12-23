require_relative 'test_helper'

# The "In model" banner and the dialog's size chips.
class SelectionBannerTest < Minitest::Test
  CD = Demchenko::CadDrawer

  class FakeSelection
    attr_reader :observers, :removed
    def initialize(items); @items = items; @observers = []; @removed = []; end
    def to_a; @items; end
    def add_observer(observer); @observers << observer; true; end
    def remove_observer(observer); @removed << observer; @observers.delete(observer); true; end
  end

  def setup
    Sketchup.reset_runtime!
    @model = Sketchup::Test::Model.new
    Sketchup.active_model = @model
    @scripts = []
    scripts = @scripts
    @dialog = Object.new
    @dialog.define_singleton_method(:execute_script) { |script| scripts << script; true }
    CD.instance_variable_set(:@dialog, @dialog)
    CD.instance_variable_set(:@last_selection_summary, nil)
  end

  def teardown
    CD.stop_selection_watch
    CD.instance_variable_set(:@dialog, nil)
  end

  def select(items)
    selection = FakeSelection.new(items)
    @model.define_singleton_method(:selection) { selection }
    selection
  end

  def placed(id)
    definition = CD.definition_for(CD.block_by_id(id))
    @model.active_entities.add_instance(definition, Geom::Transformation.new)
  end

  def test_summary_names_one_plan_crafter_block_type
    assert_equal({ 'count' => 0 }, CD.selection_summary(@model.tap { select([]) }))
    first = placed('bed_queen')
    second = placed('bed_queen')
    select([first, second])
    summary = CD.selection_summary(@model)
    assert_equal true, summary['editable']
    assert_equal 2, summary['count']
    assert_equal 'bed_queen', summary['id']
    assert_equal 'Bed + Nightstands', summary['name']
    assert_equal [2630, 2030], [summary['w'], summary['d']]
    assert_equal false, summary['locked']
  end

  def test_mixed_foreign_or_huge_selections_are_not_offered_for_editing
    select([placed('bed_queen'), placed('sofa_3')])
    assert_equal({ 'count' => 2, 'editable' => false, 'replaceable' => true, 'mixed' => true }, CD.selection_summary(@model))
    select([Object.new])
    assert_equal({ 'count' => 1, 'editable' => false }, CD.selection_summary(@model))
    select([placed('chair')] * (CD::MAX_SUMMARY_SELECTION + 1))
    assert_equal false, CD.selection_summary(@model)['editable']
  end

  def back_of(instance)
    CD.back_anchor(instance.definition).transform(instance.transformation)
  end

  def determinant(transformation)
    m = transformation.matrix
    m[0][0] * m[1][1] - m[0][1] * m[1][0]
  end

  def test_replace_keeps_the_back_edge_rotation_and_mirror_but_not_scale
    turned = Geom::Transformation.new(Geom::Point3d.new(3000, 1000, 0)) *
             Geom::Transformation.rotation(ORIGIN, nil, 90.degrees)
    rotated = @model.active_entities.add_instance(CD.definition_for(CD.block_by_id('toilet')), turned)
    mirrored = @model.active_entities.add_instance(CD.definition_for(CD.block_by_id('toilet')),
                                                   Geom::Transformation.scaling(ORIGIN, -2, 2, 1))
    backs = [back_of(rotated), back_of(mirrored)]
    select([rotated, mirrored])
    replacement = CD.block_by_id('toilet_wall')
    assert_equal 2, CD.replace_selection(replacement, @model)

    [rotated, mirrored].each_with_index do |item, index|
      assert_equal replacement['id'], JSON.parse(item.definition.get_attribute(CD::PREF_KEY, 'block_json'))['id']
      assert_in_delta backs[index].x, back_of(item).x, 1e-6, 'the back edge stays against the wall'
      assert_in_delta backs[index].y, back_of(item).y, 1e-6
    end
    assert_in_delta(-1.0, rotated.transformation.matrix[0][1], 1e-9, 'rotation carries over')
    assert_in_delta(-1.0, determinant(mirrored.transformation), 1e-9, 'mirror kept, scale dropped')
    assert_equal [[:start, 'Replace with Plan Crafter Block', true], [:commit]], @model.operations
    assert_equal 'toilet_wall', CD.recents.first
  end

  def test_replace_refuses_locked_or_foreign_entities_without_an_operation
    locked = placed('toilet')
    locked.define_singleton_method(:locked?) { true }
    [[locked], [Object.new], []].each do |items|
      select(items)
      assert_raises(ArgumentError) { CD.replace_selection(CD.block_by_id('toilet_wall'), @model) }
    end
    assert_empty @model.operations
    select([Object.new])
    assert_nil CD.replace_request(JSON.generate('id' => 'toilet_wall'))
    assert_match(/CD\.dimensionStatus\(.*, true\)/, @scripts.last)
  end

  def test_watching_pushes_changes_once_and_detaches_on_close
    selection = select([placed('chair')])
    CD.watch_selection(@model)
    assert_equal 1, selection.observers.length
    assert_kind_of CD::SelectionWatcher, selection.observers.first
    pushes = @scripts.grep(/\ACD\.modelSelection\(/)
    assert_equal 1, pushes.length
    assert_includes pushes.first, '"editable":true'
    CD.push_selection_summary(@model)
    assert_equal 1, @scripts.grep(/\ACD\.modelSelection\(/).length, 'an unchanged selection is not resent'
    CD.stop_selection_watch
    assert_equal 1, selection.removed.length, 'closing the dialog removes the observer'
    assert_empty selection.observers
  end

  def test_observer_events_are_coalesced_through_one_timer
    select([placed('chair')])
    timers = []
    UI.define_singleton_method(:start_timer) { |_seconds, _repeat, &block| timers << block; timers.length }
    watcher = CD::SelectionWatcher.new
    3.times { watcher.onSelectionAdded(nil, nil) }
    assert_equal 1, timers.length, 'rubber-band selections schedule one refresh'
    timers.first.call
    assert_equal 1, @scripts.grep(/\ACD\.modelSelection\(/).length
  ensure
    UI.singleton_class.send(:remove_method, :start_timer) if UI.singleton_class.method_defined?(:start_timer)
    CD.instance_variable_set(:@selection_timer, nil)
  end

  def test_full_refresh_sends_builtin_drawings_only_once
    select([])
    assert CD.refresh_dialog
    script = @scripts.last
    payload = JSON.parse(script.delete_prefix('CD.init(').delete_suffix(')'))
    assert_equal CD::BLOCKS.length, payload.fetch('libraries').fetch('built_in').size
    refute payload.key?('blocks')
  end

  def test_removal_callback_refreshes_the_selected_count
    items = [placed('chair'), placed('chair')]
    selection = select(items)
    CD.watch_selection(@model)
    removed = items.pop
    callback = nil
    UI.define_singleton_method(:start_timer) { |*_, &work| callback = work; 1 }
    selection.observers.first.onSelectedRemoved(selection, removed)
    callback.call
    assert_includes @scripts.last, '"count":1'
  ensure
    UI.singleton_class.send(:remove_method, :start_timer) if UI.singleton_class.method_defined?(:start_timer)
    CD.instance_variable_set(:@selection_timer, nil)
  end

  def test_viewport_preferences_reach_the_dialog_when_placement_ends
    tool = CD::PlaceTool.new(CD.block_by_id('chair'))
    tool.activate
    tool.onKeyDown(82, false, 0, @model.active_view)
    tool.onKeyDown(70, false, 0, @model.active_view)
    CD.placement_tool_deactivated(tool)
    payload = JSON.parse(@scripts.last.delete_prefix('CD.updatePlacement(').delete_suffix(')'))
    assert_equal [true,true], payload.fetch('preferences').values_at('repeat','flip')
  end

  def test_cancelled_wardrobe_width_prompt_returns_quietly
    UI.queue_inputbox(nil)
    assert_nil CD.place_request('custom_wardrobe')
    assert_empty UI.messages
    assert_empty @model.selected_tools
  end

  def test_dialog_payload_carries_selection_and_standard_sizes
    select([])
    payload = CD.dialog_payload
    assert_equal({ 'count' => 0 }, payload['modelSelection'])
    cards = payload['libraries']['built_in']
    bed = cards.find { |card| card['id'] == 'bed_queen' }
    assert_equal 11, bed['standardSizes'].length
    assert_equal({ 'bed_width' => 1500, 'bed_length' => 2000 }, bed['standardSizes'].find { |s| s['label'] == 'King' }['dimensions'])
    # One Bed, Door, Double Door and Window card each; their old size cards
    # are flagged so the library lists them only through that card.
    assert_equal true, bed['family']
    %w[bed_single bed_king bed_cal_king bed_twin_xl].each { |id| assert_equal 'bed_queen', cards.find { |c| c['id'] == id }['variantOf'], id }
    assert_equal 'custom_door', cards.find { |c| c['id'] == 'door_900' }['variantOf']
    assert_equal 'custom_window', cards.find { |c| c['id'] == 'window_1200' }['variantOf']
    door = cards.find { |c| c['id'] == 'custom_door' }
    assert_equal ['Door', true], [door['name'], door['family']]
    assert_equal [600, 700, 800, 900, 1000], door['standardSizes'].map { |s| s['dimensions']['width'] }
    assert_nil cards.find { |c| c['id'] == 'custom_wardrobe' }['family'], 'other width cards stay as they are'
    sofa = cards.find { |card| card['id'] == 'sofa_3' }
    assert_equal [2, 3, 4], sofa['standardSizes'].map { |s| s['options']['seats'] }
    pocket = cards.find { |card| card['id'] == 'custom_pocket_door' }
    assert_equal 900, pocket['clear_w'], 'the pocket door preview dimensions its clear width'
    wardrobe = cards.find { |card| card['id'] == 'custom_wardrobe' }
    assert_equal [1000, 1500, 2000, 2400], wardrobe['standardSizes'].map { |s| s['dimensions']['width'] }
    assert_empty cards.find { |card| card['id'] == 'toilet' }['standardSizes']
  end

  def test_every_standard_size_regenerates_a_valid_block
    CD::BLOCKS.each do |card|
      sizes = CD.dialog_block(card)['standardSizes']
      sizes.each do |size|
        if card['custom'] && CD.smart_family(CD.custom_block(card['id'].sub('custom_', ''), 1000)).nil?
          block = CD.custom_block(card['id'].sub('custom_', ''), size['dimensions']['width'])
          assert CD.validate_block!(block), "#{card['id']} #{size['label']}"
          next
        end
        base = card['custom'] ? CD.custom_block(card['id'].sub('custom_', ''), CD::CUSTOM_BASES[card['id'].sub('custom_', '')]['default']) : card
        resized = CD.resized_block(base, size['dimensions'], size['options'])
        size['dimensions'].each { |key, value| assert_in_delta value, CD.edit_dimensions(resized)[key], 0.001, "#{card['id']} #{size['label']} #{key}" }
      end
    end
  end
end
