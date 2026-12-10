package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import flash.display.MovieClip;
   import flash.events.Event;
   import flash.utils.Dictionary;
   import flash.utils.describeType;
   import net.play5d.game.bvn.events.GameEvent;
   // Named subscriptions are simulation data. Native resource inheritance remains intact.
   public final class RollbackResourceEvents
   {
      private static var subscriptions:Dictionary=new Dictionary(true);
      private static const clipsByType:Object={};
      public static function hasType(type:String) : Boolean
      {
         for(var clip:Object in clipsByType[type])return true;
         return false;
      }
      private static function index(clip:MovieClip,type:String,active:Boolean) : void
      {
         var clips:Dictionary=clipsByType[type] as Dictionary;
         if(active){
            if(!clips){clips=new Dictionary(true);clipsByType[type]=clips;}
            clips[clip]=true;
         }else if(clips)delete clips[clip];
      }
      private static function methodName(clip:MovieClip,listener:Function) : String
      {for each(var entry:XML in describeType(clip).method){var name:String=String(entry.@name);if(Object(clip)[name]===listener)return name;}return null;}
      public static function bindLogic(clip:MovieClip,type:String,listener:Function,remove:Boolean=false,priority:int=0,capture:Boolean=false) : Boolean
      {
         var name:String=methodName(clip,listener),wrapped:Object=RollbackCallable.info(listener);if(!name && !(wrapped && wrapped.owner===clip))return false;
         var rows:Array=subscriptions[clip] || [];subscriptions[clip]=rows;
         for(var i:int=0;i<rows.length;i++)if(rows[i].type==type && (name?rows[i].method==name:rows[i].fn===listener) && rows[i].capture==capture){
            if(remove){
               rows.splice(i,1);
               for each(var remaining:Object in rows)if(remaining.type==type)return true;
               index(clip,type,false);
            }
            return true;
         }
         if(!remove){
            rows.push({type:type,method:name,fn:name?null:listener,priority:priority,capture:capture,order:RollbackContext.combat.nextCallbackOrder()});
            index(clip,type,true);
         }
         return true;
      }
      public static function addAny(receiver:Object,type:String,listener:Function,capture:Boolean=false,priority:int=0,weak:Boolean=false) : void
      {
         if(receiver===GameEvent && RollbackContext.manualFrameScripts){if(RollbackContext.combat)RollbackContext.combat.bindResourceCallback("game."+type,listener,false,priority,capture);return;}
         if(type==Event.ENTER_FRAME && RollbackContext.manualFrameScripts){
            if(!RollbackContext.combat)return;
            var entry:Object=RollbackCallable.info(listener),clip:MovieClip=entry?entry.owner as MovieClip:receiver as MovieClip;
            if(clip && bindLogic(clip,type,listener,false,priority,capture))return;
            RollbackContext.combat.bindResourceCallback(type,listener,false,priority,capture);return;
         }
         if((type==Event.ADDED_TO_STAGE || type==Event.REMOVED_FROM_STAGE) && RollbackContext.manualFrameScripts && receiver is MovieClip){if(RollbackContext.combat)bindLogic(receiver as MovieClip,type,listener,false,priority,capture);return;}
         receiver.addEventListener(type,listener,capture,priority,weak);
      }
      public static function removeAny(receiver:Object,type:String,listener:Function,capture:Boolean=false) : void
      {if(receiver===GameEvent && RollbackContext.manualFrameScripts){if(RollbackContext.combat)RollbackContext.combat.bindResourceCallback("game."+type,listener,true,0,capture);return;}if(type==Event.ENTER_FRAME && RollbackContext.manualFrameScripts){if(!RollbackContext.combat)return;var entry:Object=RollbackCallable.info(listener),clip:MovieClip=entry?entry.owner as MovieClip:receiver as MovieClip;if(clip && bindLogic(clip,type,listener,true,0,capture))return;RollbackContext.combat.bindResourceCallback(type,listener,true,0,capture);return;}receiver.removeEventListener(type,listener,capture);}
      public static function add(clip:MovieClip,type:String,listener:Function) : void
      {if(RollbackContext.combat && type==Event.ENTER_FRAME){if(!bindLogic(clip,type,listener))throw new Error("Resource callback needs a named method");}else clip.addEventListener(type,listener);}
      public static function remove(clip:MovieClip,type:String,listener:Function) : void
      {if(subscriptions[clip] && type==Event.ENTER_FRAME)bindLogic(clip,type,listener,true);clip.removeEventListener(type,listener);}
      public static function capture(clip:MovieClip) : Array
      {var out:Array=[];for each(var row:Object in subscriptions[clip]){var copy:Object={type:row.type,method:row.method,priority:row.priority,capture:row.capture,order:row.order};if(row.fn){if(RollbackContext.snapshotReferences)copy.callback=RollbackContext.snapshotReferences.functionRef(row.fn);else copy.fn=row.fn;}out.push(copy);}return out;}
      public static function jobsIn(type:String,roots:Array) : Array
      {
         var rootCounts:Dictionary=new Dictionary();
         for each(var root:DisplayObject in roots)rootCounts[root]=int(rootCounts[root])+1;
         var jobs:Array=[];
         for(var key:Object in clipsByType[type]){
            var clip:MovieClip=key as MovieClip;
            var visits:int=0;
            // Keep one visit per reachable root, including overlapping roots.
            for(var node:DisplayObject=clip;node;node=node.parent){
               if(RollbackTimelineDriver.isDetachedTemplate(node))break;
               visits+=int(rootCounts[node]);
            }
            if(!visits)continue;
            appendJobs(clip,type,jobs,visits);
         }
         return jobs;
      }
      private static function appendJobs(clip:MovieClip,type:String,jobs:Array,visits:int) : void
      {
         // Rows are replaced or removed, never edited during callback dispatch.
         for each(var row:Object in subscriptions[clip])if(row.type==type)
            for(var copy:int=0;copy<visits;copy++)jobs.push({clip:clip,row:row});
      }
      public static function restore(clip:MovieClip,rows:Array) : void
      {
         var copy:Array=RollbackState.copy(rows) as Array;
         for each(var prior:Object in subscriptions[clip])index(clip,prior.type,false);
         for each(var row:Object in copy){
            if(row.hasOwnProperty("callback")){row.fn=RollbackContext.snapshotReferences.restoreFunction(row.callback);delete row.callback;}
            index(clip,row.type,true);
         }
         subscriptions[clip]=copy;
      }
      public static function invoke(clip:MovieClip,row:Object) : void
      {var fn:Function=row.fn || Object(clip)[row.method] as Function;if(!fn)throw new Error("Missing resource callback "+row.method);if(row.type==Event.ENTER_FRAME || row.type==Event.ADDED_TO_STAGE || row.type==Event.REMOVED_FROM_STAGE)fn(new Event(row.type));else if(String(row.type).indexOf("game.")==0)fn(new GameEvent(String(row.type).substr(5)));else fn();}
   }
}
