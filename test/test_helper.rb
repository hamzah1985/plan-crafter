# frozen_string_literal: true
require "minitest/autorun"
require "minitest/mock"

$LOAD_PATH.unshift(File.join(__dir__, "stubs"))
require "sketchup"

PLUGIN_DIR = File.expand_path("../cad_drawer", __dir__)
load File.join(PLUGIN_DIR, "..", "cad_drawer.rb") unless defined?(Demchenko::CadDrawer::VERSION)
load File.join(PLUGIN_DIR, "main.rb") unless defined?(Demchenko::CadDrawer::PlaceTool)
