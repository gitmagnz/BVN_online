package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import flash.display.MovieClip;
   import flash.geom.Matrix3D;
   import flash.utils.Dictionary;
   import flash.utils.getQualifiedClassName;

   public final class RollbackAuthoredMotion
   {
      // These two exported symbols use single-frame constructor recipes for screen-blended children.
      private static const PARTS:Object={"aizen_captain_fla::上必杀2特效元件_125":8,"aizen_captain_fla::wi防反分身元件_131":4};
      private static const RECIPE:RegExp=/^(?:__animFactory___id|__animArray___id|__motion___id)\d+_af1$|^____motion___id\d+_af1_mat(?:3DVec|Array)__$/;
      private static var paused:Dictionary=new Dictionary(true);

      public static function recipeField(kind:String,key:String) : Boolean
      {return PARTS[kind] && RECIPE.test(key);}

      public static function enterFrame(clip:MovieClip) : void
      {
         if(clip.currentFrame!=1 || !("__animFactory___id0_af1" in clip))return;
         var count:int=int(PARTS[getQualifiedClassName(clip)]);
         if(!count)return;
         var data:Object=clip;
         for(var i:int=0;i<count;i++){
            var name:String="__id"+i+"_",suffix:String="id"+i+"_af1";
            var factory:Object=data["__animFactory___"+suffix];
            if(!paused[clip]){
               // Reuse and pause the library animator, then drive its frame-1 constants on the simulation clock.
               var animator:Object=factory.addTargetInfo(clip,name,0,true,0,true,null,-1);
               animator.pause();
            }
            var target:DisplayObject=data[name] as DisplayObject;
            if(!target || target.parent!==clip)continue;
            var matrix:Matrix3D=data["____motion___"+suffix+"_matArray__"][0] as Matrix3D;
            if(!matrix)throw new Error("Missing single-frame skill motion for "+name);
            target.transform.matrix3D=matrix.clone();target.blendMode="screen";
            target.visible=true;target.cacheAsBitmap=false;target.opaqueBackground=null;
         }
         paused[clip]=true;
      }
   }
}
