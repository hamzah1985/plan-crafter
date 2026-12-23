# frozen_string_literal: true

# Regenerates cad_drawer/icons/cad_drawer.pdf, the macOS toolbar vector, from
# the geometry of cad_drawer/icons/cad_drawer.svg (64-unit master).
#
# SketchUp scales a PDF command icon to the toolbar button by its MediaBox, so
# the artwork must fill the whole page. The previous converter drew the 64-unit
# master at 24 pt inside a 32 pt page, pinned to the bottom-left corner, and
# Mac toolbars showed a shrunken, off-centre glyph.
#
#   ruby scripts/build_icon_pdf.rb
#
# Keep the paths below in step with cad_drawer.svg.

PAGE = 32 # pt; the 64-unit viewBox maps onto it at 0.5 scale
MASTER = 64

BLUE = "0.192157 0.372549 0.529412"
AMBER = "0.819608 0.545098 0.223529"

# [colour, stroke width in master units, path operators in master units]
STROKES = [
  [BLUE, 6, "10 54 m 10 10 l 54 10 l 54 38 l 32 38 l 32 54 l"],
  [BLUE, 4, "32 10 m 32 20 l 32 38 m 32 30 l 54 30 l"],
  # SVG: M10 32H26 M10 32 A16 16 0 0 0 26 16 (quarter arc as one cubic)
  [AMBER, 3, "10 32 m 26 32 l 10 32 m 18.83656 32 26 24.83656 26 16 c"],
  [AMBER, 3, "42 48 m 54 48 l 48 42 m 48 54 l"]
].freeze

def content_stream
  scale = PAGE.to_f / MASTER
  ops = ["q", format("%g 0 0 %g 0 %d cm", scale, -scale, PAGE)]
  STROKES.each do |colour, width, path|
    # SVG stroke-linecap="square" -> 2 J; stroke-linejoin="miter" -> 0 j;
    # SVG default miter limit is 4.
    ops << "q #{colour} RG #{width} w 2 J 0 j 4 M #{path} S Q"
  end
  ops << "Q"
  ops.join("\n") + "\n"
end

def build_pdf
  stream = content_stream
  objects = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 #{PAGE} #{PAGE}] " \
      "/Resources << >> /Contents 4 0 R >>",
    "<< /Length #{stream.bytesize} >>\nstream\n#{stream}endstream"
  ]

  pdf = +"%PDF-1.4\n"
  offsets = objects.each_with_index.map do |body, index|
    offset = pdf.bytesize
    pdf << "#{index + 1} 0 obj\n#{body}\nendobj\n"
    offset
  end
  xref = pdf.bytesize
  pdf << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n"
  offsets.each { |offset| pdf << format("%010d 00000 n \n", offset) }
  pdf << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R >>\n"
  pdf << "startxref\n#{xref}\n%%EOF\n"
  pdf
end

target = File.expand_path("../cad_drawer/icons/cad_drawer.pdf", __dir__)
File.binwrite(target, build_pdf)
puts "Wrote #{target}"
