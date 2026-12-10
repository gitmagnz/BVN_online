package net.play5d.game.bvn.rollback
{
   import flash.display.*;
   import flash.events.Event;
   import flash.geom.Matrix;
   import flash.geom.Rectangle;
   import flash.system.ApplicationDomain;
   import net.play5d.game.bvn.data.EffectVO;
   import net.play5d.game.bvn.data.BitmapDataCacheVO;

   // Cache actual original effect SWF frames at native EXIT_FRAME boundaries.
   public final class RollbackEffectBank
   {
      public var entries:Object={};
      public var evidence:Array=[];
      public var onProgress:Function;
      private var names:Array=[["dash","XG_rush","snd_dash_air","normal"],["dash_air","XG_rush_air","snd_dash_air","normal"],["jump","XG_jump","snd_jump","normal"],["jump_air","XG_jump_air","snd_jump","add"],["touch_floor","XG_luodi","snd_luodi","normal"]];
      public function RollbackEffectBank(definitions:Array=null){if(definitions)names=definitions;}
      public function build(root:Sprite,domain:ApplicationDomain,complete:Function,failed:Function) : void
      {
         var index:int=0,frame:int=1,clip:MovieClip,vo:EffectVO,visibleFrames:int=0;
         var enter:Function,exit:Function,next:Function;
         next=function():void
         {
            if(onProgress!=null)onProgress(index,names.length);
            if(index==names.length){root.stage.removeEventListener(Event.ENTER_FRAME,enter);root.stage.removeEventListener(Event.EXIT_FRAME,exit);complete();return;}
            var cls:Class=domain.getDefinition(names[index][1]) as Class;clip=new cls() as MovieClip;
            clip.x=-2000;root.addChild(clip);frame=1;visibleFrames=0;
            vo=new EffectVO(names[index][1]);vo.bitmapDataCache=new Vector.<BitmapDataCacheVO>();vo.frameLabelCache={};
            vo.sound=names[index][2];vo.blendMode=names[index][3];
            entries[names[index][0]]=vo;
         };
         enter=function(e:Event):void {try{clip.gotoAndStop(frame);}catch(err:Error){failed(err);}};
         exit=function(e:Event):void
         {
            try
            {
               if(frame<clip.totalFrames)
               {
                  var r:Rectangle=clip.getBounds(clip),cache:BitmapDataCacheVO;
                  if(r.width<1 || r.height<1) vo.bitmapDataCache.push(null);
                  else
                  {
                     cache=new BitmapDataCacheVO();cache.offsetX=r.x;cache.offsetY=r.y;
                     cache.bitmapData=new BitmapData(Math.ceil(r.width),Math.ceil(r.height),true,0);
                     cache.bitmapData.draw(clip,new Matrix(1,0,0,1,-r.x,-r.y));
                     if(cache.bitmapData.getColorBoundsRect(0xff000000,0,false).width>0)visibleFrames++;
                     vo.bitmapDataCache.push(cache);
                  }
                  if(clip.currentFrameLabel)vo.frameLabelCache[frame]=clip.currentFrameLabel;
               }
               if(++frame>clip.totalFrames)
               {
                  evidence.push({id:names[index][0],className:names[index][1],nativeFrames:clip.totalFrames,cachedFrames:vo.bitmapDataCache.length,visibleFrames:visibleFrames,sound:vo.sound,blendMode:vo.blendMode});
                  root.removeChild(clip);clip.stopAllMovieClips();index++;next();
               }
            }
            catch(err:Error){root.stage.removeEventListener(Event.ENTER_FRAME,enter);root.stage.removeEventListener(Event.EXIT_FRAME,exit);failed(err);}
         };
         next();root.stage.addEventListener(Event.ENTER_FRAME,enter);root.stage.addEventListener(Event.EXIT_FRAME,exit);
      }
   }
}
