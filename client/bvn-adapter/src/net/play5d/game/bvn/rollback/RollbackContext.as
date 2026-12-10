package net.play5d.game.bvn.rollback
{
   import flash.display.MovieClip;
   import flash.utils.Dictionary;
   import flash.display.DisplayObject;
   import flash.display.Sprite;
   import flash.geom.Matrix;
   import flash.system.ApplicationDomain;
   import flash.utils.getQualifiedClassName;
   import net.play5d.game.bvn.interfaces.IGameSprite;
   // Read by the opt-in instrumented fighter frame handlers during pose restoration.
   public final class RollbackContext
   {
      private static var _restoring:Boolean = false;
      public static var suppressedScripts:int = 0;
      public static var frameScriptChecks:int = 0;
      public static function get restoring() : Boolean
      {
         return _restoring;
      }
      public static function set restoring(value:Boolean) : void { _restoring = value; }
      public static var resimulating:Boolean = false;
      public static var manualFrameScripts:Boolean = false;
      public static var dispatchedScripts:int = 0;
      public static var effects:RollbackEffectJournal;
      public static var effectOwner:String="global";
      public static var visualSink:Function;
      public static var simulationFrame:int=-1;
      public static var combat:RollbackCombatWorld;
      public static var snapshotReferences:RollbackCombatReferences;
      public static const calendarEpoch:Number=946728000000;
      private static var scriptBudget:int=0;
      public static function resetScriptBudget() : void {scriptBudget=0;}
      public static function checkScriptBudget(location:String) : void
      {if(++scriptBudget>100000)throw new Error("Resource script loop budget exceeded: "+location);}
      public static function visual(kind:String,data:Object) : Boolean
      {
         if(visualSink==null) return false;
         if(combat && (kind=="shadow.start" || kind=="shadow.end"))combat.observeShadowCommand(kind,data);
         var event:Object={frame:simulationFrame,owner:effectOwner,kind:kind,data:RollbackState.copy(data)};
         if(effects!=null) effects.record(effectOwner,"visual."+kind,event,visualSink);
         else visualSink(event);
         return true;
      }
      public static function onokiTrail(clip:MovieClip,clear:Boolean) : void
      {
         if(!combat || !visualSink || restoring || !clear && clip.currentLabel!="招31")return;
         var actor:IGameSprite=Object(clip).$self_main as IGameSprite;
         if(!actor)return;
         var id:String=combat.entityKey(actor);
         if(clear){visual("onoki.trail.clear",{target:id});return;}
         var source:DisplayObject=actor.getDisplay();
         combat.requireEffectPose(id);
         visual("onoki.trail",{target:id,x:source.x,y:source.y,direct:actor.direct,scaleX:source.scaleX,scaleY:source.scaleY});
      }
      public static function onokiSpin(clip:MovieClip) : void
      {
         var body:DisplayObject=Object(clip).onoki as DisplayObject;
         if(!body)return;
         // Depth 23 in frames 486–513 uses unit scale and a fixed anchor.
         // A rotation setter would reuse Flash's decomposition of a restored 16.16 matrix.
         var radians:Number=Object(clip).get_arc()*Math.PI/180;
         var cosine:Number=Math.cos(radians),sine:Number=Math.sin(radians);
         var placement:Matrix=body.transform.matrix;
         body.transform.matrix=new Matrix(cosine,sine,-sine,cosine,placement.tx,placement.ty);
      }
      public static function animateRukiaSnow(generator:MovieClip,particle:Sprite) : void
      {RollbackDynamicArtwork.animateSnowflake(generator,particle);}
      public static function placeScriptEffect(clip:DisplayObject,depth:int) : void
      {
         if(clip.parent)clip.parent.setChildIndex(clip,Math.min(depth,clip.parent.numChildren-1));
      }
      public static function defer(kind:String,payload:Object,handler:Function) : Boolean
      {
         if(effects==null) return false;
         effects.record(effectOwner,kind,payload,handler);return true;
      }
      public static function get skipAutomaticFrame() : Boolean
      {
         frameScriptChecks++;
         if(_restoring || manualFrameScripts) { suppressedScripts++; return true; }
         return false;
      }
      private static var guarded:Dictionary = new Dictionary(true);
      private static var resourceNames:Dictionary=new Dictionary(true);
      private static var resourceDomains:Dictionary=new Dictionary(true);
      private static var definitionResources:Dictionary=new Dictionary(true);
      public static function registerResourceDomain(domain:ApplicationDomain,name:String) : void
      {resourceDomains[domain]=name;}
      public static function templateResource(node:MovieClip) : String
      {
         if(resourceNames[node])return resourceNames[node];
         var type:Class=Object(node).constructor as Class;
         if(definitionResources[type])return definitionResources[type];
         var name:String=getQualifiedClassName(node).replace("::",".");
         for(var key:Object in resourceDomains)
         {
            var domain:ApplicationDomain=key as ApplicationDomain;
            if(!domain.hasDefinition(name) || domain.getDefinition(name)!==type)continue;
            var parent:ApplicationDomain=domain.parentDomain;
            if(parent && parent.hasDefinition(name) && parent.getDefinition(name)===type)continue;
            definitionResources[type]=resourceDomains[domain];return definitionResources[type];
         }
         return knownResource(node);
      }
      public static function registerResource(root:DisplayObject,name:String) : void
      {resourceNames[root]=name;if(root is flash.display.DisplayObjectContainer){var container:flash.display.DisplayObjectContainer=root as flash.display.DisplayObjectContainer;for(var i:int=0;i<container.numChildren;i++){var child:DisplayObject=container.getChildAt(i);registerResource(child,resourceNames[child] || name);}}}
      public static function resourceFor(node:DisplayObject) : String
      {return knownResource(node) || "byakuya";}
      public static function knownResource(node:DisplayObject) : String
      {while(node){if(resourceNames[node])return resourceNames[node];node=node.parent;}return null;}
      public static function registerGuardedFighter(root:MovieClip) : void { guarded[root]=true; }
      public static function requireGuardedFighter(root:MovieClip) : void
      {
         if(!guarded[root]) throw new Error("Snapshot requires an explicitly guard-instrumented fighter resource");
      }
   }
}
