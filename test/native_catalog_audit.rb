# Development only. Load in SketchUp, then run batches with
# PlanCrafterCatalogAudit.geometry_batch(offset, count). All test geometry
# is rolled back in the same operation; existing model entities are preserved.
require 'json'

module PlanCrafterCatalogAudit
  OUTPUT = File.expand_path('../design/native-catalog-audit.json', __dir__)

  def self.start
    @report = {'host' => Sketchup.version, 'ruby' => RUBY_VERSION,
               'catalog_count' => Demchenko::CadDrawer::BLOCKS.length,
               'geometry' => [], 'ui' => []}
  end

  def self.report
    @report
  end

  def self.save
    File.write(OUTPUT, JSON.pretty_generate(@report))
  end

  def self.check(condition, message)
    raise message unless condition
  end

  def self.variants(card)
    cd = Demchenko::CadDrawer
    if card['custom']
      base = card['id'].sub('custom_', '')
      spec = cd::CUSTOM_BASES.fetch(base)
      block = cd.custom_block(base, spec['default'])
      result = [['default', block], ['minimum', cd.custom_block(base, spec['min'])],
                ['maximum', cd.custom_block(base, spec['max'])]]
    else
      block = card
      result = [['default', block]]
    end
    result << ['simple', cd.resized_block(block, {}, {'detail' => 'simple'})]
    dims = cd.edit_dimensions(block).each_with_object({}) do |(key, value), out|
      out[key] = key == 'gap' ? value : value * 1.15
    end
    result << ['resized', cd.resized_block(block, dims, {})]
    result
  end

  def self.geometry_complete?(cards, entries)
    return false if cards.empty? || entries.any? { |entry| !entry['passed'] }
    covered = entries.each_with_object({}) { |entry, pairs| pairs[[entry['id'], entry['variant']]] = true }
    cards.all? do |card|
      labels = card['custom'] ? %w[default minimum maximum simple resized] : %w[default simple resized]
      labels.all? { |label| covered[[card['id'], label]] }
    end
  end

  def self.geometry_batch(offset, count = 20)
    start unless @report
    cd = Demchenko::CadDrawer
    model = Sketchup.active_model
    before = model.entities.map(&:entityID).sort
    cards = cd::BLOCKS[offset, count] || []
    model.start_operation('Plan Crafter disposable catalog audit', true)
    begin
      cards.each do |card|
        begin
          cases = variants(card)
        rescue StandardError => error
          @report['geometry'] << {'id' => card['id'], 'variant' => 'generate', 'error' => error.message}
          next
        end
        cases.each do |label, block|
          entry = {'id' => card['id'], 'variant' => label}
          begin
            cd.validate_block!(block)
            payload = cd.dialog_block(block)
            coords, styles = cd.expanded_coords_and_styles(block)
            check(payload['segments'] == coords && payload['lineStyles'] == styles, 'Preview differs from placement')
            definition = cd.definition_for(block)
            native = cd.definition_segments(definition)
            check(native && !native.empty?, 'Empty native geometry')
            check(cd.definition_geometry_matches?(definition, block), 'Native geometry verification failed')
            check(native.flatten.all? { |point| point.z.abs < 1.0e-6 }, 'Geometry is not in the plan plane')
            expected = Geom::BoundingBox.new
            cd.segments_for(block).each { |point| expected.add(point) }
            actual = definition.bounds
            check(expected.min.distance(actual.min) < 0.5.mm && expected.max.distance(actual.max) < 0.5.mm,
                  'Native geometry bounds differ from the preview')
            tool = cd::PlaceTool.new(block, 'repeat' => false)
            tool.instance_variable_set(:@pos, Geom::Point3d.new(0, 0, 0))
            instance = model.active_entities.add_instance(definition, tool.send(:placement_transformation, model))
            instance.layer = cd.tag_for(model)
            check(instance.valid? && instance.definition == definition, 'Could not insert native component')
            entry['edges'] = native.length
            entry['passed'] = true
          rescue StandardError => error
            entry['error'] = error.message
            entry['backtrace'] = error.backtrace[0, 4]
          end
          @report['geometry'] << entry
        end
      end
    ensure
      model.abort_operation
    end
    check(before == model.entities.map(&:entityID).sort, 'Audit changed existing model entities')
    @report['model_entities_preserved'] = true
    save
    {'offset' => offset, 'cards' => cards.length, 'variants_checked' => @report['geometry'].length,
     'failures' => @report['geometry'].select { |entry| entry['error'] }}
  end
end
