package net.play5d.game.bvn.rollback
{
   import flash.display.Bitmap;
   import flash.display.DisplayObject;
   import flash.display.MovieClip;
   import flash.display.Sprite;
   import flash.geom.ColorTransform;
   import flash.geom.Matrix;
   import flash.utils.getQualifiedClassName;

   internal final class RollbackDynamicArtwork
   {
      public static function usesCurtain(kind:String) : Boolean
      {return kind=="tobi_fla::Main_2" || kind=="rukia_fla::始露全动作_10";}

      public static function isCopiedTarget(clip:MovieClip) : Boolean
      {return getQualifiedClassName(clip)=="net.play5d.game.bvn.rollback.symbols::R5_pain_1859";}

      public static function animateSnowflake(generator:Object,particle:Sprite) : void
      {
         if(particle.alpha<0.05){generator.removeChild(particle);return;}
         var direction:Number=0.25*Math.PI*generator.dir_move;
         particle.x+=(RollbackMath.random()*0.5+0.5)*(generator.WIDTH*generator.speed_move)*Math.sin(direction);
         particle.y+=(RollbackMath.random()*0.5+0.5)*(generator.HEIGHT*generator.speed_move)*Math.cos(direction);
         // Preserve the authored rotation and scale across a restore of Flash's quantized matrix.
         var state:Object=particle;
         var scale:Number=(state.hasOwnProperty("rollbackSnowScale")?Number(state.rollbackSnowScale):particle.scaleX)-generator.speed_zoom;
         var rotation:Number=(state.hasOwnProperty("rollbackSnowRotation")?Number(state.rollbackSnowRotation):particle.rotation)+generator.speed_rota;
         state.rollbackSnowScale=scale;state.rollbackSnowRotation=rotation;
         var angle:Number=rotation*Math.PI/180,cosine:Number=Math.cos(angle)*scale,sine:Number=Math.sin(angle)*scale;
         var current:Matrix=particle.transform.matrix;
         particle.transform.matrix=new Matrix(cosine,sine,-sine,cosine,current.tx,current.ty);
         particle.alpha-=generator.speed_alpha;
      }

      public static function captureCurtain(clip:Object,bitmap:Bitmap,bindings:Array) : Object
      {
         var target:DisplayObject=clip.masked_mc as DisplayObject;
         var attached:Boolean=Boolean(bitmap.parent),linked:Boolean=target && target.mask===bitmap;
         if(attached && (!target || target.parent!==bitmap.parent))throw new Error("Curtain is outside the target's display layer");
         var saved:Object={binding:bindings.length,attached:attached,linked:linked,cache:bitmap.cacheAsBitmap,
            matrix:RollbackValues.pack(bitmap.transform.matrix),color:RollbackValues.pack(bitmap.transform.colorTransform)};
         bindings.push(bitmap);
         return saved;
      }

      public static function restoreCurtain(saved:Object,clip:DisplayObject,bindings:Array,refs:RollbackCombatReferences) : Bitmap
      {
         var bitmap:Bitmap=bindings[saved.binding] as Bitmap;
         bitmap.transform.matrix=RollbackValues.unpack(saved.matrix) as Matrix;
         bitmap.transform.colorTransform=RollbackValues.unpack(saved.color) as ColorTransform;
         if(bitmap.cacheAsBitmap!=saved.cache)bitmap.cacheAsBitmap=saved.cache;
         if(saved.attached || saved.linked)refs.restoredCurtains.push({clip:clip,bitmap:bitmap,attached:saved.attached,linked:saved.linked});
         return bitmap;
      }

      public static function linkCurtain(saved:Object) : void
      {
         var target:DisplayObject=saved.clip.masked_mc as DisplayObject;
         if(!target || !target.parent)throw new Error("Missing restored curtain target");
         if(saved.attached)target.parent.addChild(saved.bitmap);
         if(saved.linked)target.mask=saved.bitmap;
      }

      public static function clearCurtain(clip:MovieClip) : void
      {
         if(!usesCurtain(getQualifiedClassName(clip)))return;
         var bitmap:Bitmap=Object(clip).curtain as Bitmap;
         if(!bitmap)return;
         var target:DisplayObject=Object(clip).masked_mc as DisplayObject;
         if(target && target.mask===bitmap)target.mask=null;
         if(bitmap.parent)bitmap.parent.removeChild(bitmap);
      }
   }
}
