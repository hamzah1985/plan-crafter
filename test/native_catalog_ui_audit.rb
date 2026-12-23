# Development only. Requires native_catalog_audit.rb. Run only in an unsaved
# test document. Each actual Place callback inserts one component, then Undo
# restores the document before the next card. Preferences are restored at end.
module PlanCrafterCatalogAudit
  def self.ui_start
    cd = Demchenko::CadDrawer
    model = Sketchup.active_model
    check(model.path.to_s.empty?, 'Use an unsaved test document for the UI audit')
    check(model.active_entities == model.entities, 'Close the editing context before running the audit')
    @ui_model = model
    @ui_before = model.entities.map(&:entityID).sort
    @ui_preferences = Sketchup.read_default(cd::PREF_KEY, 'preferences', '{}')
    @ui_recents = Sketchup.read_default(cd::PREF_KEY, 'recents', '[]')
    @report['ui'] = []
    tool = cd.instance_variable_get(:@placement_tool)
    tool.perform_action('done') if tool
    cd.reset_dialog_reference
    cd.show_dialog
    @ui_dialog = cd.instance_variable_get(:@dialog)
    @ui_dialog.add_action_callback('sync') do |_ctx, raw = nil|
      if raw.is_a?(String) && raw.start_with?('catalog-audit:')
        ui_result(JSON.parse(raw.sub('catalog-audit:', '')))
      else
        cd.sync_dialog_state
      end
    end
    ids = cd::BLOCKS.reject { |b| cd::VARIANT_CARDS.key?(b['id']) }.map { |b| b['id'] }
    @report['ui_expected'] = ids.length
    @report['ui_complete'] = false
    script = File.read(File.expand_path('native_catalog_ui_audit.js', __dir__)) +
      "\nwindow.planCatalogAudit(#{JSON.generate(ids)});"
    UI.start_timer(2, false) { @ui_dialog.execute_script(script) }
    {'started' => ids.length}
  end

  def self.ui_result(entry)
    if entry['done']
      ui_finish
      return
    end
    cd = Demchenko::CadDrawer
    model = Sketchup.active_model
    begin
      check(model == @ui_model, 'Active document changed during audit')
      check(model.active_entities == model.entities, 'Editing context changed during audit')
      check(model.entities.map(&:entityID).sort == @ui_before, 'Test document changed during audit')
      check(!entry['error'], entry['error'])
      check(entry['button_preserved'], 'Status update detached the pressed Place button')
      tool = cd.instance_variable_get(:@placement_tool)
      check(tool && tool.instance_variable_get(:@catalog_id) == entry['id'], 'Place button did not activate the requested symbol')
      tool.instance_variable_set(:@repeat, false)
      tool.instance_variable_set(:@pos, Geom::Point3d.new(0, 0, 0))
      begin
        tool.onLButtonDown(0, 0, 0, model.active_view)
        added = model.entities.reject { |item| @ui_before.include?(item.entityID) }
        check(added.length == 1 && added.first.is_a?(Sketchup::ComponentInstance), 'Viewport click did not place exactly one component')
        check(cd.owned_definition?(added.first.definition), 'Placed component is not owned by Plan Crafter')
        entry['edges'] = cd.definition_segments(added.first.definition).length
      ensure
        Sketchup.undo if model.entities.any? { |item| !@ui_before.include?(item.entityID) }
      end
      check(model.entities.map(&:entityID).sort == @ui_before, 'Undo did not restore the test document')
      entry['passed'] = true
    rescue StandardError => error
      entry['error'] = error.message
      entry['backtrace'] = error.backtrace[0, 4]
    end
    tool = cd.instance_variable_get(:@placement_tool)
    tool.perform_action('done') if tool
    @report['ui'] << entry
    save if @report['ui'].length % 20 == 0
    @ui_dialog.execute_script('window.setTimeout(window.planCatalogAuditNext, 30);')
  end

  def self.ui_finish
    @report['ui_complete'] = true
    @report['model_entities_preserved'] = @ui_model.entities.map(&:entityID).sort == @ui_before
    # Let the last search's debounced preference write land before restoring it.
    UI.start_timer(0.5, false) do
      cd = Demchenko::CadDrawer
      Sketchup.write_default(cd::PREF_KEY, 'preferences', @ui_preferences)
      Sketchup.write_default(cd::PREF_KEY, 'recents', @ui_recents)
      @ui_dialog.add_action_callback('sync') { |_ctx| cd.sync_dialog_state }
      @report['preferences_restored'] = true
      @report['passed'] = @report['model_entities_preserved'] &&
        geometry_complete?(cd::BLOCKS, @report['geometry']) &&
        @report['ui'].length == @report['ui_expected'] &&
        @report['ui'].all? { |entry| entry['passed'] }
      save
    end
    save
  end
end
