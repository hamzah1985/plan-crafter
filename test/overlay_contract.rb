# Run independently so Overlay is available before the runtime loads.
require_relative 'stubs/sketchup'
module Sketchup
  class Overlay
    attr_accessor :enabled, :valid
    attr_reader :overlay_id
    def initialize(id, name); @overlay_id=id; @valid=true; end
    def valid?; @valid; end
    def enabled?; @enabled; end
  end
end
require_relative 'test_helper'
class OverlayContract < Minitest::Test
  CD = Demchenko::CadDrawer
  class Manager < Array
    def add(overlay); return false if any? { |x| x.overlay_id == overlay.overlay_id }; self << overlay; true; end
    def remove(overlay); delete(overlay); overlay.valid=false; true; end
  end
  def test_handoff_preserves_overlay_until_explicit_cancel
    model = Sketchup::Test::Model.new
    manager = Manager.new
    model.define_singleton_method(:overlays) { manager }
    Sketchup.active_model = model
    tool = CD::PlaceTool.new(CD.block_by_id('chair'))
    tool.activate
    overlay = manager.first
    assert overlay.enabled?
    tool.deactivate(model.active_view)
    assert_equal [overlay], manager
    assert_same tool, CD.instance_variable_get(:@placement_tool)
    tool.apply_preference('flip',true)
    assert overlay.enabled?
    tool.perform_action('cancel')
    assert_empty manager
    assert_empty model.operations
    refute CD.placement_overlay_active?
  end
end
