# Development browser bridge for custom-width previews; never shipped.
require_relative '../test/test_helper'
request = JSON.parse(STDIN.read)
Sketchup.active_model = Sketchup::Test::Model.new
cd = Demchenko::CadDrawer
begin
  card = cd.block_by_id(request['id'].to_s)
  width = cd.normalized_custom_width(card, request['width'])
  block = cd.custom_block_for_width(card, request['width'])
  puts 'RESULT:' + JSON.generate({ 'id' => request['id'], 'width' => width, 'block' => cd.dialog_block(block) })
rescue StandardError => e
  puts 'RESULT:' + JSON.generate({ 'id' => request['id'], 'width' => request['width'], 'error' => e.message })
end
