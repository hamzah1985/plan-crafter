# Development-only HtmlDialog probe; does not change model geometry or settings.
module PlanCrafterDialogAcceptance
  def self.run
    cd=Demchenko::CadDrawer
    cd.show_dialog
    dialog=cd.instance_variable_get(:@dialog)
    output=File.expand_path('../design/native-dialog-'+Sketchup.version.to_i.to_s+'.json',__dir__)
    dialog.add_action_callback('acceptance_probe') do |_ctx,raw|
      File.write(output,raw)
      puts 'Plan Crafter dialog acceptance: '+output
    end
    UI.start_timer(2,false) do
      block=cd.dialog_block(cd.resized_block(cd.block_by_id('dining_6'),{'width'=>2400},{'seats'=>8,'clearance'=>'chair'}))
      script="CD.editSelection(#{cd.json_for_script(block)});"+
        "sketchup.acceptance_probe(JSON.stringify({host:#{cd.json_for_script(Sketchup.version)},"+
        "width:window.innerWidth,overflow:document.documentElement.scrollWidth>window.innerWidth,"+
        "dimensionTargets:document.querySelectorAll('[data-dimension-jump]').length,"+
        "optionControls:document.querySelectorAll('[data-option]').length,"+
        "sheetMenu:!!document.getElementById('sheetMenuButton'),"+
        "sheetOpen:document.getElementById('sheet').className.indexOf('open')>=0,"+
        "clearancePaths:document.querySelectorAll('#detailPreview .guide').length,"+
        "sizeChips:document.querySelectorAll('.size-chip').length}));"
      dialog.execute_script(script)
    end
  end
end
PlanCrafterDialogAcceptance.run
