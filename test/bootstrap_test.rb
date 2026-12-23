# frozen_string_literal: true
require_relative "test_helper"

class BootstrapTest < Minitest::Test
  CD = Demchenko::CadDrawer
  ROOT_LOADER = File.expand_path("../cad_drawer.rb", __dir__)
  MAIN_LOADER = File.expand_path("../cad_drawer/main.rb", __dir__)

  def test_extension_registration_metadata_and_loader
    assert_equal 1, Sketchup.registered_extensions.length

    extension, load_on_start = Sketchup.registered_extensions.first
    assert_equal "Plan Crafter", extension.name
    assert_equal File.expand_path("../cad_drawer/main", __dir__), extension.loader
    assert_equal CD::VERSION, extension.version
    assert_equal "Bogdan Demchenko", extension.creator
    assert_match(/Rich catalog of accurate 2D plan blocks/, extension.description)
    assert_equal true, load_on_start
  end

  def test_command_menu_toolbar_and_icons_are_registered
    assert_equal 1, UI.commands.length
    command = UI.commands.first
    assert_equal "Plan Crafter", command.name
    assert_equal "Plan Crafter", command.tooltip
    assert_match(/2D block catalog/, command.status_bar_text)
    assert_equal File.expand_path("../cad_drawer/icons/cad_drawer.pdf", __dir__), command.small_icon
    assert_equal command.small_icon, command.large_icon

    assert_equal [command], UI.menus.fetch("Extensions").items
    assert_equal 1, UI.toolbars.length
    toolbar = UI.toolbars.first
    assert_equal "Plan Crafter", toolbar.name
    assert_equal [command], toolbar.items
    assert toolbar.restored?
    assert_equal 1, UI.context_menu_handlers.length
  end

  def test_context_menu_offers_add_selection_for_a_non_empty_selection
    model = Sketchup::Test::Model.new
    model.define_singleton_method(:selection) { [Object.new] }
    Sketchup.active_model = model
    menu = UI::Menu.new("Context")

    UI.context_menu_handlers.first.call(menu)

    assert_equal ["Add Selection to Plan Crafter"], menu.items.map(&:name)
  end

  def test_loading_entry_points_again_is_idempotent
    assert Sketchup.file_loaded?(ROOT_LOADER)
    assert Sketchup.file_loaded?(MAIN_LOADER)
    before = registration_counts
    verbose = $VERBOSE
    $VERBOSE = nil
    load ROOT_LOADER
    load MAIN_LOADER
    assert_equal before, registration_counts
  ensure
    $VERBOSE = verbose
  end

  private

  def registration_counts
    {
      extensions: Sketchup.registered_extensions.length,
      commands: UI.commands.length,
      menu_items: UI.menus.fetch("Extensions").items.length,
      toolbars: UI.toolbars.length,
      context_menu_handlers: UI.context_menu_handlers.length,
      loaded_files: Sketchup.loaded_files.length
    }
  end
end
