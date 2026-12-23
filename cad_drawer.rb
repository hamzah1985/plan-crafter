# cad_drawer.rb — registrar for Plan Crafter
# A catalog of 2D CAD blocks (plan-view architectural symbols).
# by Bogdan Demchenko

require "sketchup.rb"
require "extensions.rb"

module Demchenko
  module CadDrawer
    EXTENSION_NAME = "Plan Crafter".freeze
    VERSION = "1.10.0".freeze
    BUILD   = 34

    PLUGIN_DIR = File.dirname(__FILE__.dup.force_encoding("UTF-8"))

    unless file_loaded?(__FILE__)
      extension = SketchupExtension.new(
        EXTENSION_NAME,
        File.join(PLUGIN_DIR, "cad_drawer", "main")
      )
      extension.description = "Rich catalog of accurate 2D plan blocks — beds, sofas, " \
                              "closets, bathroom fixtures, kitchens, doors, windows " \
                              "and more — with personal libraries and smart placement."
      extension.version     = VERSION
      extension.creator     = "Bogdan Demchenko"
      extension.copyright   = "© 2026 Bogdan Demchenko"
      Sketchup.register_extension(extension, true)
      file_loaded(__FILE__)
    end
  end
end
