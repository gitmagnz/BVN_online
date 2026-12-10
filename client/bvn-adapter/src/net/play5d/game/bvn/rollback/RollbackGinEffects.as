package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.utils.getQualifiedClassName;

   internal final class RollbackGinEffects
   {
      public static const KIND:String="gin_fla::牢银全动作_23";
      public static const COPY_NAME:String="市丸银隐藏大复制人物贴图";
      private static const ATTACHMENTS:Array=["motChinMotChin","longShinsou","kaidonger"];

      public static function owns(field:String) : Boolean
      {return ATTACHMENTS.indexOf(field)>=0;}

      public static function capture(clip:MovieClip,bindings:Array,refs:RollbackCombatReferences) : Object
      {
         var parent:DisplayObjectContainer=clip.parent;
         if(!parent)throw new Error("Missing Gin effect layer");
         var owner:Object=parent===refs.ginLayer?null:refs.binding(parent);
         if(!owner && parent!==refs.ginLayer)throw new Error("Unexpected Gin effect layer");
         var resource:String=clip.name==COPY_NAME?RollbackContext.resourceFor(parent):"gin";
         var saved:Object=RollbackPose.capture(clip,RollbackArt.symbolFor(getQualifiedClassName(clip),resource),resource,refs);
         var target:DisplayObject=parent.getChildByName("mc");
         var state:Object={binding:bindings.length,pose:saved.pose,owner:owner,index:parent.getChildIndex(clip),
            masked:Boolean(target && target.mask===clip),playing:clip.isPlaying};
         bindings.push({clip:clip,bindings:saved.bindings});
         return state;
      }

      public static function queue(state:Object,bindings:Array,refs:RollbackCombatReferences) : MovieClip
      {
         var history:Object=bindings[state.binding];
         refs.restoredGinEffects.push({state:state,history:history});
         return history.clip;
      }

      public static function restore(refs:RollbackCombatReferences) : void
      {
         refs.restoredGinEffects.sort(function(a:Object,b:Object):int{return a.state.index-b.state.index;});
         for each(var row:Object in refs.restoredGinEffects){
            var saved:Object=row.state,clip:MovieClip=row.history.clip;
            var parent:DisplayObjectContainer=saved.owner?refs.restoreBinding(saved.owner) as DisplayObjectContainer:refs.ginLayer;
            RollbackPose.restore(clip,{pose:saved.pose,bindings:row.history.bindings},refs);
            parent.addChildAt(clip,saved.index);
            if(saved.masked)parent.getChildByName("mc").mask=clip;
            if(saved.playing)clip.play();
         }
         refs.restoredGinEffects.length=0;
      }

      public static function clear(actor:MovieClip,restoreTarget:Boolean) : void
      {
         if(getQualifiedClassName(actor)!=KIND)return;
         for each(var field:String in ATTACHMENTS){
            var clip:MovieClip=Object(actor)[field] as MovieClip;
            if(!clip || !clip.parent)continue;
            var parent:DisplayObjectContainer=clip.parent;
            var target:DisplayObject=parent.getChildByName("mc");
            if(target && target.mask===clip)target.mask=null;
            if(target && restoreTarget && field=="motChinMotChin")target.visible=true;
            parent.removeChild(clip);
         }
      }

      public static function step(actor:MovieClip,advance:Boolean,endOfRound:Boolean) : void
      {
         if(getQualifiedClassName(actor)!=KIND)return;
         for each(var field:String in ["longShinsou","kaidonger"]){
            var clip:MovieClip=Object(actor)[field] as MovieClip;
            if(!clip || !clip.parent)continue;
            if(!RollbackContext.knownResource(clip))RollbackContext.registerResource(clip,"gin");
            var playing:Boolean=clip.isPlaying;
            RollbackTimelineDriver.runFrame(clip);
            if(!playing)continue;
            var stopped:Boolean=field=="longShinsou"?clip.currentFrame>=3:clip.currentFrame%2==0;
            if(stopped || endOfRound)continue;
            if(advance)RollbackTimelineDriver.next(clip);
            stopped=field=="longShinsou"?clip.currentFrame>=3:clip.currentFrame%2==0;
            if(!stopped)clip.play();
         }
      }
   }
}
