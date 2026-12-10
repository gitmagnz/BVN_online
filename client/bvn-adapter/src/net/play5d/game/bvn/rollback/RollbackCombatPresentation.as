package net.play5d.game.bvn.rollback
{
   import flash.display.*;
   import flash.geom.*;
   import flash.filters.GlowFilter;
   import flash.utils.ByteArray;
   import net.play5d.game.bvn.data.*;
   import net.play5d.game.bvn.views.effects.EffectView;
   import net.play5d.game.bvn.views.effects.ShadowEffectView;
   import net.play5d.kyo.utils.KyoUtils;
   // All creation happens after confirmation. Re-simulation cannot play or duplicate an effect.
   public final class RollbackCombatPresentation
   {
      private var bank:RollbackEffectBank,layer:Sprite=new Sprite(),pending:Object={},active:Array=[],clock:int=-1;
      private var created:int=0,visibleFrames:int=0,events:int=0;
      private var history:Object={},targets:Object={},shadows:Object={},buffs:Object={},filters:Object={},solos:Object={};
      private var actorHalos:Array=[null,null];
      private var black:Shape=new Shape(),flash:Shape=new Shape(),flashAlpha:Number=0,blackHold:int=0;
      private var flashActive:Boolean;
      private var rasterCount:int=0,shadowFrames:int=0;
      private var shadowStarts:int=0,shadowStamps:int=0,shadowRemovedTargets:int=0;
      private var onokiTrails:Object={},onokiTrailStamps:int;
      private var grayBackdropVisible:Boolean,grayBackdropHistory:Object={};
      private var grayBackdropFrames:int,grayBackdropStarts:int,grayBackdropEnds:int;
      private var backdropSample:BitmapData;
      private var faces:Object={},portraits:Object={};
      private var mapVisible:Boolean=true;
      private var blackoutStyle:int;
      private var timelineAudio:RollbackTimelineSoundPlayer=new RollbackTimelineSoundPlayer();
      private var shakes:Object={};
      public function shakeOffset() : Point
      {var out:Point=new Point();for(var id:String in shakes){var row:Object=shakes[id];if(row.until>=0 && clock>=row.until){delete shakes[id];continue;}var h:uint=parseInt(RollbackState.hash({frame:clock,owner:id}),16);out.x+=row.x*((h&255)/127.5-1);out.y+=row.y*(((h>>>8)&255)/127.5-1);}return out;}
      public var rasters:Object={};
      public var actorRasters:Object={};
      public function RollbackCombatPresentation(resources:RollbackEffectBank,parent:Sprite){bank=resources;parent.addChildAt(black,Math.min(1,parent.numChildren));parent.addChild(layer);layer.addChild(flash);}
      private function releaseViews(views:Object) : void
      {if(views)for each(var row:Object in views)if(row.native && !row.nativeTransferred)RollbackArt.disposeSnapshot(row.native);}
      public function remember(frame:int,views:Object,paused:Boolean,grayBackdrop:Boolean) : void
      {
         if(history[frame])releaseViews(history[frame].views);
         history[frame]={views:views,paused:paused,grayBackdrop:grayBackdrop};
      }
      public function grayBackdropAt(frame:int) : Object {return grayBackdropHistory[frame];}
      public function registerFace(id:String,bitmap:BitmapData) : void {if(!faces[id])faces[id]=bitmap;else if(faces[id]!==bitmap)bitmap.dispose();}
      public function enqueue(event:Object) : void
      {if(event.frame<=clock)throw new Error("Late committed combat presentation");if(!pending[event.frame])pending[event.frame]=[];pending[event.frame].push(RollbackState.copy(event));}
      public function advance(confirmed:int,verifyPixels:Boolean=false,verifyActors:Boolean=false) : void
      {
         while(clock<confirmed){
            clock++;var frame:Object=history[clock];if(!frame)throw new Error("Missing confirmed combat presentation pose");
            var views:Object=frame.views;
            for(var id:String in views){var row:Object=views[id];if(!row.native && !row.pose)continue;if(!targets[id])targets[id]=new RollbackArt(row.resource);
               if(row.native){targets[id].showNative(row.native,true);row.nativeTransferred=true;}
               else if(row.actor)targets[id].showActorSymbol(row.symbol,row.x,row.y,row.direct,row.pose);else targets[id].showSymbol(row.symbol,row.pose);}
            for each(var event:Object in pending[clock])dispatch(event,views);delete pending[clock];
            fadeOnokiTrails();
            if(clock%2==0)for each(var view:EffectView in active)view.advanceAnimation(frame.paused);
            for(var i:int=active.length-1;i>=0;i--){view=active[i];if(!view.isActive){view.destory();active.splice(i,1);}else if(view.display.bitmapData)visibleFrames++;}
            if(clock%2==0){
               var keys:Array=[];for(id in shadows)keys.push(id);keys.sort();
               for each(id in keys){
                  var shadow:ShadowEffectView=shadows[id];
                  if(!views[id])shadow.stopShadow=true;
                  var stamps:int=shadow.emittedBitmaps;
                  shadow.render();shadowFrames++;shadowStamps+=shadow.emittedBitmaps-stamps;
               }
            }
            for(id in buffs){var b:Object=buffs[id],owner:Object=views[b.target];
               if(!owner || !owner.buffs || !owner.buffs[b.param]){b.view.remove();delete buffs[id];}else b.view.setPos(owner.x,owner.y);}
            var gray:Boolean=frame.grayBackdrop;
            if(gray && !grayBackdropVisible)grayBackdropStarts++;
            if(!gray && grayBackdropVisible)grayBackdropEnds++;
            grayBackdropVisible=gray;if(gray)grayBackdropFrames++;
            var dark:Boolean=!mapVisible;for(id in solos)dark=true;if(blackHold>0){blackHold--;dark=true;}
            var style:int=gray?3:dark?(mapVisible?1:2):0;
            if(style!=blackoutStyle){
               blackoutStyle=style;black.graphics.clear();
               if(style){black.graphics.beginFill(gray?0x333333:0,style==1?0.75:1);black.graphics.drawRect(-1000,-1000,3000,2500);black.graphics.endFill();}
            }
            if(flashActive){flashAlpha*=0.8;if(flashAlpha<0.002){flashAlpha=0;flashActive=false;flash.graphics.clear();}flash.alpha=flashAlpha;}
            if(layer.getChildAt(layer.numChildren-1)!==flash)layer.setChildIndex(flash,layer.numChildren-1);
            if(verifyPixels && gray){
               if(!backdropSample)backdropSample=new BitmapData(1,1,true,0);
               backdropSample.draw(black);
               var grayPixel:uint=backdropSample.getPixel32(0,0);
               if(grayPixel!=0xff333333)throw new Error("Gray backdrop was not drawn with the authored color");
               grayBackdropHistory[clock]=grayPixel;
            }
            delete grayBackdropHistory[clock-25];
            if(verifyPixels && clock%4==0 && layer.numChildren>1)rasters[clock]=raster();
            if(verifyActors && clock%4==0){var images:Object={};for(id in views)images[id]=rasterTarget(targets[id]);actorRasters[clock]=images;}
            for(id in targets)if(!shadows[id] && (!views[id] || (!views[id].native && !views[id].pose))){
               RollbackArt(targets[id]).releaseNative();delete targets[id];
            }
            releaseViews(views);delete history[clock];delete rasters[clock-25];delete actorRasters[clock-25];
         }
      }
      private function dispatch(event:Object,views:Object) : void
      {
         events++;var p:Object=event.data,definition:EffectVO;
         if(event.kind=="timeline.sound"){timelineAudio.play(p);return;}
         if(event.kind=="script.sound"){timelineAudio.playScript(p);return;}
         if(event.kind=="map.sound"){RollbackMapAudio.play(p);return;}
         if(event.kind=="onoki.trail"){addOnokiTrail(p);return;}
         if(event.kind=="onoki.trail.clear"){clearOnokiTrail(p.target);return;}
         if(event.kind=="round.transition"){for(var trailOwner:String in onokiTrails)clearOnokiTrail(trailOwner);return;}
         if(event.kind=="shake" || event.kind=="shake.start"){shakes[event.owner]={x:p.x,y:p.y,until:event.kind=="shake.start"?-1:clock+Math.ceil(p.time*0.06)};return;}
         if(event.kind=="shake.end"){delete shakes[event.owner];return;}
         if(event.kind=="map.visible"){mapVisible=p.visible;return;}
         if(event.kind=="shadow.start"){
            var shadowOwner:String=p.target;
            var shadowPose:Object=views[shadowOwner];
            // An effect target can disappear later in the same simulation frame.
            if(!shadowPose){shadowRemovedTargets++;return;}
            if(!shadowPose.native && !shadowPose.pose)throw new Error("Missing confirmed shadow projection at "+clock+" for "+shadowOwner);
            shadowStarts++;
            if(shadows[shadowOwner]){shadows[shadowOwner].stopShadow=false;shadows[shadowOwner].setAddonParam(p.options);return;}
            var shadow:ShadowEffectView=new ShadowEffectView(targets[shadowOwner],p.r,p.g,p.b,p.options),key:String=shadowOwner;
            shadow.container=layer;shadow.onRemove=function(value:ShadowEffectView):void{delete shadows[key];value.destory();};shadows[key]=shadow;return;
         }
         if(event.kind=="shadow.end"){var ended:String=p.target;if(shadows[ended])shadows[ended].stopShadow=true;return;}
         if(event.kind=="filter.start"){filters[p.target]=new GlowFilter(p.color,p.alpha,p.blurX,p.blurY,p.strength,p.quality,p.inner,p.knockout);return;}
         if(event.kind=="filter.end"){delete filters[p.target];return;}
         if(event.kind=="solo.start"){solos[p.target]=true;return;}
         if(event.kind=="solo.end"){delete solos[p.target];if(portraits[p.target]){layer.removeChild(portraits[p.target]);delete portraits[p.target];}return;}
         if(event.kind=="face"){
            if(!faces[p.id])throw new Error("Missing original face bitmap");if(portraits[p.target])layer.removeChild(portraits[p.target]);
            var portrait:Bitmap=new Bitmap(faces[p.id]),target:Object=views[p.target];portrait.scaleX=portrait.scaleY=0.8;portrait.x=target.x-portrait.width/2;portrait.y=target.y-300;
            portraits[p.target]=portrait;layer.addChild(portrait);return;
         }
         if(event.kind=="background.black"){blackHold=20;return;}
         if(event.kind=="shine"){flash.graphics.clear();flash.graphics.beginFill(p.color);flash.graphics.drawRect(-1000,-1000,3000,2500);flash.graphics.endFill();flashAlpha=p.alpha;flashActive=true;return;}
         if(event.kind=="rumble" || event.kind=="shake" || event.kind=="round.end")return;
         if(event.kind=="effect"){definition=EffectModel.I.getEffect(p.id);if(!definition)throw new Error("Unknown combat effect "+p.id);}
         else if(event.kind=="combat.effect"){definition=new EffectVO(p.className);definition.sound=p.sound;definition.blendMode=p.blendMode;definition.randRotate=p.randRotate;}
         else if(event.kind=="buff"){definition=EffectModel.I.getEffect(p.id);var pose:Object=views[p.target];p.x=pose.x;p.y=pose.y;p.direct=pose.direct;}
         else throw new Error("Unhandled combat presentation command "+event.kind);
         var cached:EffectVO=bank.entries[definition.className];if(!cached)throw new Error("Uncached combat effect "+definition.className);
         var vo:EffectVO=new EffectVO(definition.className);vo.bitmapDataCache=cached.bitmapDataCache;vo.frameLabelCache=cached.frameLabelCache;
         vo.sound=definition.sound;vo.blendMode=definition.blendMode;vo.randRotate=false;
         var view:EffectView=new EffectView(vo);view.addRemoveBack(function(v:EffectView):void{});view.start(p.x,p.y,p.direct,p.sound!==false);
         if(definition.randRotate)view.setRollbackRotation(parseInt(RollbackState.hash({frame:event.frame,owner:event.owner,className:vo.className,index:created}),16)%360);
         layer.addChild(view.display);active.push(view);created++;
         if(event.kind=="buff"){view.loopPlay=true;var buffKey:String=p.target+"/"+p.param;if(buffs[buffKey])buffs[buffKey].view.remove();buffs[buffKey]={target:p.target,param:p.param,view:view};}
      }
      private function addOnokiTrail(data:Object) : void
      {
         var target:DisplayObject=targets[data.target];
         if(!target)return;
         var bounds:Rectangle=target.getBounds(target);
         var stamp:Bitmap=KyoUtils.drawDisplay(target,true,true,0,new ColorTransform(1,1,1,1,255,153,0));
         if(!stamp)return;
         stamp.alpha=0.8;
         stamp.x=data.x+data.direct*bounds.x*data.scaleX+(data.direct<0?bounds.width:0);
         stamp.y=data.y+bounds.y*data.scaleY;
         stamp.scaleX=data.direct;
         layer.addChild(stamp);
         if(!onokiTrails[data.target])onokiTrails[data.target]=[];
         onokiTrails[data.target].push({bitmap:stamp,frame:clock});
         onokiTrailStamps++;
      }
      private function fadeOnokiTrails() : void
      {
         for(var owner:String in onokiTrails)
         {
            var trail:Array=onokiTrails[owner];
            for(var i:int=trail.length-1;i>=0;i--){
               var row:Object=trail[i],age:int=clock-row.frame;
               if(age>=16){disposeOnokiStamp(row.bitmap);trail.splice(i,1);}
               else row.bitmap.alpha=0.8-age*0.05;
            }
            if(!trail.length)delete onokiTrails[owner];
         }
      }
      private function clearOnokiTrail(owner:String) : void
      {
         for each(var row:Object in onokiTrails[owner])disposeOnokiStamp(row.bitmap);
         delete onokiTrails[owner];
      }
      private function disposeOnokiStamp(stamp:Bitmap) : void
      {layer.removeChild(stamp);stamp.bitmapData.dispose();}
      private function raster() : Object
      {
         var rect:Rectangle=layer.getBounds(layer).intersection(new Rectangle(0,0,1000,600));if(rect.width<1 || rect.height<1)return null;
         rect.x=Math.floor(rect.x);rect.y=Math.floor(rect.y);rect.width=Math.ceil(rect.width);rect.height=Math.ceil(rect.height);
         var bitmap:BitmapData=new BitmapData(rect.width,rect.height,true,0);bitmap.draw(layer,new Matrix(1,0,0,1,-rect.x,-rect.y));
         var bytes:ByteArray=bitmap.getPixels(bitmap.rect);bytes.position=0;var hash:uint=2166136261;while(bytes.bytesAvailable){hash^=bytes.readUnsignedByte();hash=uint(hash+(hash<<1)+(hash<<4)+(hash<<7)+(hash<<8)+(hash<<24));}
         var visible:Boolean=bitmap.getColorBoundsRect(0xff000000,0,false).width>0;bitmap.dispose();rasterCount++;return {rect:[rect.x,rect.y,rect.width,rect.height],hash:("00000000"+hash.toString(16)).substr(-8),visible:visible};
      }
      private function rasterTarget(target:DisplayObject) : Object
      {
         var r:Rectangle=target.getBounds(target);r.x=Math.floor(r.x);r.y=Math.floor(r.y);r.width=Math.max(1,Math.ceil(r.width));r.height=Math.max(1,Math.ceil(r.height));
         if(r.width>4096 || r.height>4096)throw new Error("Actor verification image exceeds bounds");var image:BitmapData=new BitmapData(r.width,r.height,true,0);image.draw(target,new Matrix(1,0,0,1,-r.x,-r.y));
         var bytes:ByteArray=image.getPixels(image.rect);bytes.position=0;var hash:uint=2166136261;while(bytes.bytesAvailable){hash^=bytes.readUnsignedByte();hash=uint(hash+(hash<<1)+(hash<<4)+(hash<<7)+(hash<<8)+(hash<<24));}image.dispose();
         var blends:Object={};collectBlends(target,blends);
         return {rect:[r.x,r.y,r.width,r.height],hash:("00000000"+hash.toString(16)).substr(-8),blends:blends};
      }
      private function collectBlends(target:DisplayObject,modes:Object) : void
      {
         if(target.blendMode!="normal")modes[target.blendMode]=true;
         var group:DisplayObjectContainer=target as DisplayObjectContainer;
         if(group)for(var i:int=0;i<group.numChildren;i++)collectBlends(group.getChildAt(i),modes);
      }
      internal function actorHalo(slot:int) : Bitmap {return actorHalos[slot] as Bitmap;}
      public function renderActorGlow(slot:int,id:String,target:DisplayObject,viewport:Rectangle) : void
      {
         var glow:GlowFilter=filters[id] as GlowFilter,halo:Bitmap=actorHalo(slot);
         if(halo)halo.visible=false;
         if(!glow || !target.visible)return;
         var matrix:Matrix=target.transform.matrix,matrix3D:Matrix3D=target.transform.matrix3D;
         var host:DisplayObjectContainer=target.parent;
         var area:Rectangle=matrix?target.getBounds(host).intersection(viewport):target.getBounds(target);
         if(area.isEmpty() || area.width>4094 || area.height>4094)return;
         var x:int=Math.floor(area.x),y:int=Math.floor(area.y);
         var width:int=Math.ceil(area.right)-x,height:int=Math.ceil(area.bottom)-y;
         if(!halo){
            halo=new Bitmap();actorHalos[slot]=halo;
            host.addChildAt(halo,host.getChildIndex(target));
         }
         // The authored knockout filter is an overlay. Keep the actor separate so
         // blend modes inside the body still composite against the actual scene.
         var pixels:BitmapData=halo.bitmapData;
         if(!pixels || pixels.width!=width || pixels.height!=height){
            if(pixels)pixels.dispose();
            pixels=new BitmapData(width,height,true,0);halo.bitmapData=pixels;
         }else pixels.fillRect(pixels.rect,0);
         if(!matrix)matrix=new Matrix();
         matrix.translate(-x,-y);
         pixels.draw(target,matrix,target.transform.colorTransform);
         if(matrix3D){
            matrix3D=matrix3D.clone();matrix3D.prependTranslation(x,y,0);halo.transform.matrix3D=matrix3D;
         }else halo.transform.matrix=new Matrix(1,0,0,1,x,y);
         halo.filters=[glow];halo.visible=true;
         if(host.getChildIndex(halo)!=host.getChildIndex(target)-1){
            host.removeChild(halo);host.addChildAt(halo,host.getChildIndex(target));
         }
      }
      public function stats() : Object {return {created:created,visibleFrames:visibleFrames,shadowFrames:shadowFrames,shadowStarts:shadowStarts,shadowStamps:shadowStamps,shadowRemovedTargets:shadowRemovedTargets,onokiTrailStamps:onokiTrailStamps,grayBackdropFrames:grayBackdropFrames,grayBackdropStarts:grayBackdropStarts,grayBackdropEnds:grayBackdropEnds,rasterChecks:rasterCount,events:events,active:active.length,clock:clock,audio:timelineAudio.stats()};}
      public function dispose() : void {
         for(var trailOwner:String in onokiTrails)clearOnokiTrail(trailOwner);
         if(backdropSample)backdropSample.dispose();
         for each(var halo:Bitmap in actorHalos)if(halo){if(halo.bitmapData)halo.bitmapData.dispose();if(halo.parent)halo.parent.removeChild(halo);}
         timelineAudio.dispose();for each(var frame:Object in history)releaseViews(frame.views);for each(var target:RollbackArt in targets)target.releaseNative();for each(var view:EffectView in active)view.destory();for each(var shadow:ShadowEffectView in shadows)shadow.destory();for each(var bitmap:BitmapData in faces)bitmap.dispose();faces={};portraits={};active=[];pending={};history={};if(layer.parent)layer.parent.removeChild(layer);if(black.parent)black.parent.removeChild(black);
      }
   }
}
