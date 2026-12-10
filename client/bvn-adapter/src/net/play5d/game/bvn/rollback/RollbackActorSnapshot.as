package net.play5d.game.bvn.rollback
{
   import net.play5d.game.bvn.fighter.FighterMain;
   import net.play5d.game.bvn.fighter.FighterMC;
   import net.play5d.game.bvn.fighter.FighterAction;
   import net.play5d.game.bvn.fighter.ctrler.FighterMcCtrler;
   import net.play5d.game.bvn.fighter.ctrler.FighterAICtrl;
   import flash.utils.getQualifiedClassName;

   // In-process actor memento. Unsupported combat references and callbacks are rejected explicitly.
   public final class RollbackActorSnapshot
   {
      private static const CAPTURED:Array=["timelineData","pose","rootHeader"];
      public static function capture(fighter:FighterMain,refs:RollbackCombatReferences=null) : Object
      {
         RollbackContext.requireGuardedFighter(fighter.mc);
         fighter.requireRollbackFighterData(refs!=null);
         var ctrl:FighterMcCtrler=fighter.getCtrler().getMcCtrl();
         ctrl.requireRollbackControllerData(refs!=null);
         var timeline:FighterMC=fighter.getMC(), action:FighterAction=ctrl.getAction();
         var resource:String=RollbackContext.resourceFor(fighter.mc);
         var pose:Object=RollbackPose.capture(timeline.mc,RollbackArt.symbolFor(getQualifiedClassName(timeline.mc),resource),resource,refs);
         var header:Object=refs?RollbackPose.captureHeader(fighter.mc,refs):null;
         var state:Object=RollbackValues.packExcept({schema:1,id:fighter.id,rootFrame:fighter.mc.currentFrame,rootAlpha:fighter.mc.alpha,rootVisible:fighter.mc.visible,
            definition:fighter.data?{id:fighter.data.id,comicType:fighter.data.comicType,startFrame:fighter.data.startFrame}:null,
            base:fighter.captureRollbackBaseScalars(),motion:fighter.captureRollbackBaseData(),
            fighter:fighter.captureRollbackFighterScalars(),owner:fighter.getCtrler().captureRollbackOwnerScalars(),
            controller:ctrl.captureRollbackControllerScalars(),action:action.captureRollbackActionScalars(),
            actionData:action.captureRollbackActionData(),timeline:timeline.captureRollbackTimelineScalars(),
            timelineData:timeline.captureRollbackTimelineData(refs),effects:ctrl.effectCtrler.captureRollbackEffectState(),
            pose:pose.pose,rootHeader:header?header.pose:null,
            geometry:refs?fighter.getCtrler().captureRollbackGeometry(refs):null,
            ai:refs && fighter.getActionCtrl() is FighterAICtrl?FighterAICtrl(fighter.getActionCtrl()).captureRollbackState(refs):null,
            combat:refs?{fighter:fighter.captureRollbackCombat(refs),controller:ctrl.captureRollbackCombat(refs),hits:fighter.getCtrler().hitModel.captureRollbackState(refs)}:null},CAPTURED);
         return {state:state,bindings:refs?{pose:pose.bindings,root:header.bindings}:pose.bindings};
      }

      public static function prepare(fighter:FighterMain,packed:Object) : void
      {
         RollbackContext.requireGuardedFighter(fighter.mc);
         var s:Object=packed;
         if(s.ai && !(fighter.getActionCtrl() is FighterAICtrl)){var ai:FighterAICtrl=new FighterAICtrl();ai.fighter=fighter;ai.AILevel=s.ai.level;fighter.setActionCtrl(ai);}
         if(s.schema != 1 || s.id != fighter.id)throw new Error("Actor snapshot identity mismatch");
         if(s.rootFrame != fighter.mc.currentFrame){
            var previous:Boolean=RollbackContext.restoring;RollbackContext.restoring=true;
            try{fighter.mc.gotoAndStop(s.rootFrame);fighter.getCtrler().getMcCtrl().restoreRollbackMc(Object(fighter.mc).mc);RollbackTimelineDriver.restored(fighter.mc);}
            finally{RollbackContext.restoring=previous;}
         }
      }
      public static function restore(fighter:FighterMain, snapshot:Object,refs:RollbackCombatReferences=null) : void
      {
         prepare(fighter,snapshot.state);var s:Object=RollbackValues.unpackWithPose(snapshot.state);
         if(s.definition && (!fighter.data || s.definition.id!=fighter.data.id || s.definition.comicType!=fighter.data.comicType || s.definition.startFrame!=fighter.data.startFrame))
            throw new Error("Actor snapshot configuration mismatch");
         if(s.combat){if(!refs)throw new Error("Combat reference table is required");fighter.getCtrler().hitModel.restoreRollbackState(s.combat.hits,refs);}
         RollbackPose.restore(fighter.getMC().mc,{pose:s.pose,bindings:snapshot.bindings is Array?snapshot.bindings:snapshot.bindings.pose},refs);
         if(s.rootHeader)RollbackPose.restoreHeader(fighter.mc,{pose:s.rootHeader,bindings:snapshot.bindings.root},refs);
         fighter.restoreRollbackBaseScalars(s.base);
         // The root header already restored the current tint. Base color is still used by resumeColor().
         fighter.restoreRollbackBaseData(s.motion,s.rootHeader==null);
         fighter.mc.alpha=s.rootAlpha;fighter.mc.visible=s.rootVisible;
         fighter.restoreRollbackFighterScalars(s.fighter);
         fighter.getCtrler().restoreRollbackOwnerScalars(s.owner);
         if(!refs)fighter.getCtrler().clearRollbackGeometryCache();
         var ctrl:FighterMcCtrler=fighter.getCtrler().getMcCtrl();
         ctrl.restoreRollbackControllerScalars(s.controller);
         if(s.combat){fighter.restoreRollbackCombat(s.combat.fighter,refs);ctrl.restoreRollbackCombat(s.combat.controller,refs);}
         ctrl.effectCtrler.restoreRollbackEffectState(s.effects);
         ctrl.getAction().restoreRollbackActionScalars(s.action);
         ctrl.getAction().restoreRollbackActionData(s.actionData);
         fighter.getMC().restoreRollbackTimelineScalars(s.timeline);
         fighter.getMC().restoreRollbackTimelineData(s.timelineData,refs);
         if(s.ai)FighterAICtrl(fighter.getActionCtrl()).restoreRollbackState(s.ai,refs);
      }
   }
}
