# Development browser bridge; never shipped.
require_relative '../test/test_helper'

# SketchUp's String#to_l, for explicit units typed into the browser harness.
unless ''.respond_to?(:to_l)
  class String
    def to_l
      m = strip.match(/\A([+-]?\d+(?:[.,]\d+)?)\s*(mm|cm|m|in|"|ft|')\z/)
      raise ArgumentError, "Cannot convert \"#{self}\" to Length" unless m
      factor = { 'mm' => 1.0 / 25.4, 'cm' => 10.0 / 25.4, 'm' => 1000.0 / 25.4, 'in' => 1.0, '"' => 1.0, 'ft' => 12.0, "'" => 12.0 }
      m[1].tr(',', '.').to_f * factor.fetch(m[2])
    end
  end
end

request=JSON.parse(STDIN.read)
Sketchup.active_model=Sketchup::Test::Model.new
begin
  block=Demchenko::CadDrawer.dimension_request(request)
  puts 'RESULT:'+JSON.generate({'sequence'=>request['sequence'],'id'=>request['id'].to_s,'block'=>Demchenko::CadDrawer.dialog_block(block)})
rescue StandardError=>e
  puts 'RESULT:'+JSON.generate({'sequence'=>request['sequence'],'error'=>e.message})
end
