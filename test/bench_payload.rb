root = File.expand_path("..", __dir__)
$LOAD_PATH.unshift(File.join(__dir__, "stubs"))
require "sketchup"
load File.join(root, "cad_drawer.rb") unless defined?(Demchenko::CadDrawer::VERSION)
load File.join(root, "cad_drawer", "main.rb") unless defined?(Demchenko::CadDrawer::PlaceTool)
CD = Demchenko::CadDrawer
t0 = Time.now
payload = CD.dialog_payload
t1 = Time.now
require "json"
json = JSON.generate(payload)
t2 = Time.now
blocks = payload["libraries"].values.flatten.length
puts "blocks=#{blocks} payload=#{(t1-t0).round(3)}s json=#{(t2-t1).round(3)}s bytes=#{json.bytesize}"
