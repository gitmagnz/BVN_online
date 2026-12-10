package net.play5d.game.bvn.rollback
{
   import flash.display.Bitmap;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.geom.ColorTransform;
   import flash.geom.Matrix;
   import flash.utils.getQualifiedClassName;
   import net.play5d.game.bvn.GameConfig;
   import net.play5d.game.bvn.data.EffectModel;
   import net.play5d.game.bvn.data.EffectVO;
   import net.play5d.game.bvn.fighter.FighterMain;
   import net.play5d.game.bvn.interfaces.IGameSprite;

   // Authored target overlays keep their immutable bitmap in local snapshot bindings.
   internal final class RollbackFrozenPose
   {
      private static const STEEL_HITS:Array=["steel_hit_kan","steel_hit_qdj","steel_hit_mfdj"];
      public static function usesTargetBitmap(kind:String) : Boolean
      {return kind=="IceMass" || kind=="kenpachi_fla::剑八_4";}

      public static function capture(bitmap:Bitmap,bindings:Array,refs:RollbackCombatReferences) : Object
      {
         var parent:DisplayObjectContainer=bitmap.parent;
         var owner:Object=parent?refs.binding(parent):null;
         if(parent && !owner)throw new Error("Frozen pose attached outside the battle");
         var result:Object={binding:bindings.length,owner:owner,index:parent?parent.getChildIndex(bitmap):-1,
            visible:bitmap.visible,matrix:RollbackValues.pack(bitmap.transform.matrix),
            color:RollbackValues.pack(bitmap.transform.colorTransform)};
         bindings.push(bitmap);
         return result;
      }
      public static function restore(state:Object,bindings:Array,refs:RollbackCombatReferences) : Bitmap
      {
         var bitmap:Bitmap=bindings[state.binding] as Bitmap;
         bitmap.transform.matrix=RollbackValues.unpack(state.matrix) as Matrix;
         bitmap.transform.colorTransform=RollbackValues.unpack(state.color) as ColorTransform;
         bitmap.visible=state.visible;
         if(state.owner){
            var parent:DisplayObjectContainer=refs.restoreBinding(state.owner) as DisplayObjectContainer;
            parent.addChildAt(bitmap,state.index);
         }
         return bitmap;
      }
      public static function clear(entity:IGameSprite,restoreTarget:Boolean) : void
      {
         var fighter:FighterMain=entity as FighterMain;
         var clip:Object=fighter?fighter.getMC().mc:entity.getDisplay();
         var kind:String=getQualifiedClassName(clip);
         if(!usesTargetBitmap(kind))return;
         var bitmap:Bitmap=clip.targetBitmap as Bitmap;
         if(!bitmap || !bitmap.parent)return;
         if(restoreTarget && bitmap.visible)
         {
            var action:DisplayObject=bitmap.parent.getChildByName("mc");
            if(action)action.visible=true;
            if(kind=="IceMass"){
               var target:FighterMain=clip.target as FighterMain;
               if(target){
                  target.allowSteelCatch=true;
                  target.getCtrler().getMcCtrl().setSteelBody(false);
               }
            }
         }
         bitmap.parent.removeChild(bitmap);
      }
      public static function visibleOn(fighter:FighterMain) : Boolean
      {
         if(fighter.getMC().mc.visible)return false;
         for(var i:int=0;i<fighter.mc.numChildren;i++){
            var display:DisplayObject=fighter.mc.getChildAt(i);
            if(display && (display is Bitmap || display.name==RollbackGinEffects.COPY_NAME) && display.visible)return true;
         }
         return false;
      }
      public static function captureEffects() : Array
      {
         var result:Array=[GameConfig.FPS_SHINE_EFFECT];
         for each(var name:String in STEEL_HITS){
            var effect:EffectVO=EffectModel.I.getEffect(name);
            result.push(effect.freeze,effect.isSteelHit);
         }
         return result;
      }
      public static function restoreEffects(state:Array) : void
      {
         GameConfig.FPS_SHINE_EFFECT=state[0];
         var at:int=1;
         for each(var name:String in STEEL_HITS){
            var effect:EffectVO=EffectModel.I.getEffect(name);
            effect.freeze=state[at++];effect.isSteelHit=state[at++];
         }
      }
   }
}
