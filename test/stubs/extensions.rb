# frozen_string_literal: true
# Recording stub of SketchUp's extensions.rb for terminal tests.

class SketchupExtension
  attr_accessor :description, :version, :creator, :copyright
  attr_reader :name, :loader

  def initialize(name, loader)
    @name = name
    @loader = loader
  end
end

module Sketchup
  class << self
    attr_reader :registered_extensions

    def register_extension(extension, load_on_start)
      @registered_extensions << [extension, load_on_start]
      extension
    end
  end

  @registered_extensions ||= []
end
