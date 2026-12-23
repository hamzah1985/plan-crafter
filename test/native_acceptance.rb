# Development only. Load from the Ruby Console; never packaged.
# macOS: creates a separate document and closes only that test document.
# Windows (one document per window): runs only in a fresh, empty, unmodified
# model, which it replaces with File > New when done.
require 'json'
require 'tmpdir'
module PlanCrafterNativeAcceptance
  ROOT=File.expand_path('..',__dir__)
  OUTPUT=File.join(ROOT,'design','native-acceptance-'+Sketchup.version.to_i.to_s+'.json')
  def self.check(condition,label)
    raise label unless condition
    @report['checks'] << label
  end
  def self.run
    @report={'host'=>Sketchup.version,'ruby'=>RUBY_VERSION,'checks'=>[],'passed'=>false}
    original=Sketchup.active_model
    original_ids=original.entities.map(&:entityID)
    original_modified=original.modified?
    if Sketchup.platform==:platform_osx
      Sketchup.file_new
      model=Sketchup.active_model
      raise 'A separate test document was not created.' if model==original
    else
      unless original.entities.size==0 && !original.modified? && original.path.to_s.empty?
        raise 'On Windows, run this in a fresh, empty, unsaved model: it becomes the test document.'
      end
      model=original
      @report['windows_blank_model']=true
    end
    operation=false
    begin
      # Reload only this plugin's source, without touching other plugins.
      file_loaded(File.join(ROOT,'cad_drawer','main.rb'))
      %w[parametric symbol_design blocks workflow main].each { |file| load File.join(ROOT,'cad_drawer',file+'.rb') }
      cd=Demchenko::CadDrawer
      model.start_operation('Plan Crafter Native Geometry Test',true); operation=true
      native=[]
      %w[bed_queen sofa_3 dresser custom_wardrobe living_set_family dining_8 dining_round_6 workstation_pair toilet door_900].each do |id|
        base=cd.block_by_id(id)
        base=cd.custom_block('wardrobe',1800) if id=='custom_wardrobe'
        ['simple','detailed'].each do |detail|
          b=cd.resized_block(base,{}, {'detail'=>detail})
          definition=cd.definition_for(b)
          native << [definition,b]
          check(definition.entities.all? { |e| e.is_a?(Sketchup::Edge) },id+' '+detail+' native edges only')
          unless cd.definition_geometry_matches?(definition,b)
            actual=cd.definition_segments(definition).map { |pair| cd.canonical_segment(*pair) }
            expected=cd.segments_for(b).each_slice(2).map { |pair| cd.canonical_segment(*pair) }
            @report['geometry_difference']={'actual'=>actual.size,'expected'=>expected.size,'missing'=>(expected-actual)[0,5],'extra'=>(actual-expected)[0,5]}
          end
          check(cd.definition_geometry_matches?(definition,b),id+' '+detail+' native geometry signature')
        end
      end
      definition,b=native.last
      definition.entities.add_line([9000.mm,9000.mm,0],[9100.mm,9150.mm,0])
      check(!cd.definition_geometry_matches?(definition,b),'Manual native geometry edits are rejected')
      model.abort_operation; operation=false
      @report['checks'] << 'Geometry test aborted cleanly'
      before=model.entities.size
      block=cd.resized_block(cd.block_by_id('dresser'),{'width'=>1800,'depth'=>600},{'bays'=>3,'layout'=>'drawers'})
      tool=cd::PlaceTool.new(block,cd.preferences.merge('repeat'=>false))
      view=model.active_view
      model.select_tool(tool)
      tool.instance_variable_set(:@pos,Geom::Point3d.new(0,0,0))
      check(model.entities.size==before,'Placement preview creates no entities')
      tool.onLButtonDown(0,0,0,view)
      inst=model.entities.grep(Sketchup::ComponentInstance).find { |i| cd.owned_definition?(i.definition) }
      check(inst && inst.valid?,'Native placement creates component')
      old_definition=inst.definition
      old_transform=inst.transformation.to_a
      model.selection.clear; model.selection.add(inst)
      cd.load_edit_selection
      check(cd.instance_variable_get(:@edit_target)==inst,'Load selected accepts freshly placed native geometry')
      cd.dimension_callback({'selected'=>true,'id'=>block['id'],'dimensions'=>{'width'=>'2400mm'},'configuration'=>{'bays'=>4}},'update')
      check(inst.definition!=old_definition,'Native selected resize replaces definition')
      check(inst.transformation.to_a==old_transform,'Native resize preserves transform')
      Sketchup.undo
      check(inst.definition==old_definition,'One Undo restores resize')
      Sketchup.redo
      check(inst.definition!=old_definition,'Redo restores resize')
      model.start_operation('Plan Crafter Batch Fixture',true)
      second=model.entities.add_instance(inst.definition,Geom::Transformation.new([5000.mm,0,0]))
      model.commit_operation
      model.selection.clear;model.selection.add(inst);model.selection.add(second)
      cd.load_edit_selection
      batch_before=inst.definition
      cd.dimension_callback({'selected'=>true,'dimensions'=>{'width'=>'3000mm'},'configuration'=>{'bays'=>5}},'update')
      check(inst.definition==second.definition && inst.definition!=batch_before,'Native batch updates both selected instances')
      Sketchup.undo
      check(inst.definition==batch_before && second.definition==batch_before,'One Undo restores the entire batch')
      Sketchup.redo
      check(inst.definition==second.definition && inst.definition!=batch_before,'Native batch redo restores both instances')
      # Actual inference picking on a native edge at its screen midpoint.
      model.start_operation('Plan Crafter Snap Test',true); operation=true
      edge=model.entities.add_line([10000.mm,10000.mm,0],[11000.mm,10000.mm,0])
      view.camera=Sketchup::Camera.new([10500.mm,10000.mm,10000.mm],[10500.mm,10000.mm,0],[0,1,0],false)
      view.zoom(edge)
      view.refresh
      screen=view.screen_coords(Geom::Point3d.new(10500.mm,10000.mm,0))
      ip=Sketchup::InputPoint.new; ip.pick(view,screen.x,screen.y)
      check(ip.valid? && ip.edge==edge,'Native inference snaps to test edge')
      anchored=cd::PlaceTool.new(block,{'anchor'=>'center'})
      anchored.instance_variable_set(:@ip,ip)
      anchored.onKeyDown(65,0,0,view)
      check(!anchored.instance_variable_get(:@wall_angle).nil?,'A locks the inferred wall edge')
      anchored.onKeyDown(65,0,0,view)
      check(anchored.instance_variable_get(:@wall_angle).nil?,'A unlocks wall alignment')
      5.times { anchored.onKeyDown(9,0,0,view); anchored.onKeyUp(9,0,0,view) }
      check(anchored.anchor=='right','Tab reaches all edge midpoint anchors')
      # 1.10: insertion points sit on the drawing's back edge.
      bed=cd.block_by_id('bed_queen')
      back_tool=cd::PlaceTool.new(bed,{'anchor'=>'back'})
      back_tool.instance_variable_set(:@pos,Geom::Point3d.new(0,0,0))
      back_mid=Geom::Point3d.new(0,bed['d']/2.0*cd::MM,0).transform(back_tool.send(:transformation))
      check(back_mid.distance(ORIGIN)<0.001,'Back center puts the headboard edge on the cursor')
      # 1.10: family options build native geometry.
      model.start_operation('Plan Crafter Options Test',true); operation=true
      [['sofa_3',{'arms'=>'rolled','cushions'=>'bench','back'=>'tight'}],['sofa_l',{'chaise'=>'right','arms'=>'slim'}],
       ['bed_king',{'headboard'=>'upholstered','pillows'=>'3','nightstands'=>'none'}],
       ['dining_6',{'shape'=>'oval','ends'=>'on','seats'=>8}]].each do |id,opts|
        dims=id=='dining_6' ? {'width'=>2200,'depth'=>1000} : {}
        b=cd.resized_block(cd.block_by_id(id),dims,opts)
        check(cd.definition_geometry_matches?(cd.definition_for(b),b),id+' '+opts.keys.join('/')+' builds native geometry')
      end
      run=cd.resized_block(cd.custom_block('base_cabinet',2400),{}, {'sink'=>'left','hob'=>'gas'})
      check(cd.definition_geometry_matches?(cd.definition_for(run),run),'Base run with sink and hob builds native geometry')
      model.abort_operation; operation=false
      # 1.10: the In model banner summary reads placed components.
      model.selection.clear; model.selection.add(inst)
      summary=cd.selection_summary(model)
      check(summary['editable']==true && summary['id']==block['id'],'Selection summary recognises a placed Plan Crafter component')
      model.selection.clear
      guided=cd.resized_block(block,{}, {'clearance'=>'walk','clearance_size'=>900})
      guided_tool=cd::PlaceTool.new(guided)
      guided_tool.instance_variable_set(:@pos,Geom::Point3d.new(0,0,0))
      count=model.entities.size
      guided_tool.draw_ghost(view)
      check(model.entities.size==count,'Native clearance overlay adds no entities')
      model.abort_operation; operation=false
      tool=cd::PlaceTool.new(block,cd.preferences)
      model.select_tool(tool)
      model.select_tool(nil)
      if defined?(Sketchup::Overlay)
        check(cd.placement_overlay_active?,'Overlay survives native tool handoff')
      end
      cd.placement_tool_deactivated(tool)
      path=File.join(Dir.tmpdir,'plan-crafter-native-'+Time.now.to_i.to_s+'.skp')
      check(model.save(path),'Native model saves')
      model.close(true)
      Sketchup.open_file(path)
      model=Sketchup.active_model
      check(model.path==path && (model!=original || Sketchup.platform!=:platform_osx),'Saved test model reopens separately')
      restored=model.entities.grep(Sketchup::ComponentInstance).find { |i| cd.owned_definition?(i.definition) }
      saved=JSON.parse(restored.definition.get_attribute(cd::PREF_KEY,'block_json'))
      check(saved['configuration']['bays']==5 && saved['w']==3000,'Reopened model preserves sizes and component controls')
      check(cd.definition_geometry_matches?(restored.definition,saved),'Reopened geometry remains editable')
      @report['test_model']=path
      @report['passed']=true
    rescue Exception=>e
      @report['error']=e.class.to_s+': '+e.message
      @report['backtrace']=e.backtrace[0,8]
      warn @report['error']
    ensure
      model.abort_operation if operation && model && model.valid?
      if Sketchup.platform==:platform_osx
        model.close(true) if model && model!=original && model.valid? && Sketchup.active_model==model
        @report['original_unchanged']=original.entities.map(&:entityID)==original_ids && original.modified? == original_modified
      else
        # The blank start-up model was the test document; leave a new empty one.
        Sketchup.active_model.close(true) if Sketchup.active_model && Sketchup.active_model.path.to_s.include?('plan-crafter-native-')
        @report['original_unchanged']='n/a (Windows blank start-up model used as the test document)'
      end
      File.write(OUTPUT,JSON.pretty_generate(@report))
    end
    puts 'Plan Crafter native report: '+OUTPUT
    @report['passed']
  end
end
PlanCrafterNativeAcceptance.run
