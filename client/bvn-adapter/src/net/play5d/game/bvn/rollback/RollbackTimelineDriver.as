package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.utils.Dictionary;

   public final class RollbackTimelineDriver
   {
      private static var last:Dictionary=new Dictionary(true);
      private static var depth:int=0;
      private static var executing:MovieClip;
      public static function isExecuting(clip:MovieClip) : Boolean {return executing===clip;}
      public static function isDetachedTemplate(node:DisplayObject) : Boolean
      {
         return node!=null && Object(node).hasOwnProperty("$rollbackTemplate") && Object(node)["$rollbackTemplate"];
      }
      public static function inheritFrame(source:MovieClip,clone:MovieClip) : void
      {if(last[source]===source.currentFrame)last[clone]=clone.currentFrame;}
      public static function next(mc:MovieClip) : void
      {
         mc.nextFrame();
         if(RollbackContext.manualFrameScripts && !RollbackContext.restoring) runFrame(mc);
      }
      public static function go(mc:MovieClip, frame:Object) : void
      {
         mc.gotoAndStop(frame);
         if(RollbackContext.manualFrameScripts && !RollbackContext.restoring) runFrame(mc);
      }
      public static function runFrame(mc:MovieClip) : void
      {
         if(isDetachedTemplate(mc) || mc.name==RollbackGinEffects.COPY_NAME){mc.stopAllMovieClips();return;}
         if(++depth>64) { depth--; throw new Error("Recursive fighter frame script"); }
         try
         {
            var steps:int=0;
            while(last[mc]!==mc.currentFrame)
            {
               if(++steps>64) throw new Error("Fighter frame transition loop");
               last[mc]=mc.currentFrame;
               RollbackAuthoredMotion.enterFrame(mc);
               RollbackTimelineAudio.frame(mc);
               var name:String="rollback_frame"+mc.currentFrame;
               var fn:Function=name in mc ? Object(mc)[name] as Function : null;
               if(fn!=null) {
                  RollbackContext.registerResource(mc,RollbackContext.resourceFor(mc));
                  var parents:Array=[],ancestor:MovieClip=mc.parent as MovieClip;
                  while(ancestor){parents.push(ancestor);ancestor=ancestor.parent as MovieClip;}
                  var previous:MovieClip=executing;executing=mc;
                  try{
                     RollbackContext.dispatchedScripts++;
                     if(mc.currentFrame!=610 || !RollbackContext.combat || !RollbackContext.combat.runItachiReturnFrame(mc))fn();
                  }
                  finally{executing=previous;}
                  // Original scripts can change parent frames directly. Dispatch their guarded initialization synchronously.
                  for each(ancestor in parents)if(last[ancestor]!==ancestor.currentFrame)runFrame(ancestor);
               }
            }
            mc.stop();
            for(var i:int=0;i<mc.numChildren;i++)
            {
               var child:MovieClip=mc.getChildAt(i) as MovieClip;
               if(child)
               {
                  // Match MCUtils: AI probes and collision clips are data, not independently stepped actors.
                  if(child.name=="AImain" || child.name=="bdmn" || child.name=="assistmian" || child.name.indexOf("atm")>=0){if(child.name=="assistmian")child.visible=false;child.stopAllMovieClips();}
                  else runFrame(child);
               }
            }
         }
         finally { depth--; }
      }
      public static function restored(mc:MovieClip) : void
      {
         last[mc]=mc.currentFrame;
         for(var i:int=0;i<mc.numChildren;i++)
         {
            var child:MovieClip=mc.getChildAt(i) as MovieClip;
            if(child) restored(child);
         }
      }
   }
}
