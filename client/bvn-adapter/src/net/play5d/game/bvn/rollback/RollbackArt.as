package net.play5d.game.bvn.rollback
{
   import flash.display.Sprite;
   import flash.display.Shape;
   import flash.display.Bitmap;
   import flash.display.BitmapData;
   import flash.display.BlendMode;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.display.Graphics;
   import flash.utils.getQualifiedClassName;
   import flash.filesystem.File;
   import flash.filesystem.FileStream;
   import flash.geom.Matrix;
   import flash.geom.Matrix3D;
   import flash.geom.ColorTransform;
   import flash.geom.Point;
   import flash.geom.Rectangle;
   import flash.utils.ByteArray;
   import flash.filters.*;
   import net.play5d.game.bvn.fighter.FighterMain;

   // Deterministic presentation for direct Shape artwork of the fixed base-form fixture.
   // It never writes to the native resource's Shape.graphics or simulation fields.
   public final class RollbackArt extends Sprite
   {
      private static var libraries:Object={};
      private var resource:String;
      private var nativePixels:Array=[];
      public function RollbackArt(name:String="byakuya") { resource=name;if(!isNative(resource))load(resource); }
      public static function isNative(name:String) : Boolean
      {return name!="byakuya" && name!="kon";}
      public static function nativeSnapshot(node:DisplayObject,viewport:Rectangle=null) : Object
      {
         var saved:Object=rasterHeader(node);
         if(containsCurtain(node) || hasExternalBlend(node)){
            var group:Sprite=node as Sprite;
            if(group)saved.graphics=group.graphics.readGraphicsData(false);
            saved.color=node.transform.colorTransform;
            saved.layers=[];
            var local:Rectangle=localViewport(viewport,node.transform.matrix);
            var children:DisplayObjectContainer=node as DisplayObjectContainer;
            for(var i:int=0;i<children.numChildren;i++){
               var child:DisplayObject=children.getChildAt(i);
               if(child && child.visible && !usedAsCurtain(child,children))saved.layers.push(nativeSnapshot(child,local));
            }
         }else{
            capturePixels(node,viewport,saved);
         }
         return saved;
      }
      // A normal container lets its descendants blend against the scene. Visible sibling
      // order must survive projection, while explicitly isolated groups stay rasterized.
      private static function hasExternalBlend(node:DisplayObject) : Boolean
      {
         var group:DisplayObjectContainer=node as DisplayObjectContainer;
         if(!group || node.blendMode!=BlendMode.NORMAL || node.cacheAsBitmap ||
            node.mask || node.scrollRect || node.transform.matrix3D)return false;
         var usesBlend:Boolean=false;
         for(var i:int=0;i<group.numChildren;i++){
            var child:DisplayObject=group.getChildAt(i);
            // Native timelines can reserve a depth without returning a DisplayObject.
            if(!child)continue;
            if(child.mask)return false;
            if(!usesBlend && child.visible && (child.blendMode!=BlendMode.NORMAL && child.blendMode!=BlendMode.LAYER ||
               hasExternalBlend(child)))usesBlend=true;
         }
         return usesBlend;
      }
      private static function containsCurtain(node:DisplayObject) : Boolean
      {
         var group:DisplayObjectContainer=node as DisplayObjectContainer;
         if(!group)return false;
         for(var i:int=0;i<group.numChildren;i++){
            var child:DisplayObject=group.getChildAt(i);
            var mask:DisplayObject=child?child.mask:null;
            if(isScriptCurtain(mask) && mask.parent===group)return true;
         }
         return false;
      }
      private static function usedAsCurtain(node:DisplayObject,group:DisplayObjectContainer) : Boolean
      {
         if(!isScriptCurtain(node))return false;
         for(var i:int=0;i<group.numChildren;i++){
            var child:DisplayObject=group.getChildAt(i);
            if(child && child.mask===node)return true;
         }
         return false;
      }
      private static function isScriptCurtain(node:DisplayObject) : Boolean
      {return node is Bitmap || node && node.name=="市丸银开洞特效";}
      private static function localViewport(viewport:Rectangle,m:Matrix) : Rectangle
      {
         if(!viewport || !m || m.a*m.d==m.b*m.c)return null;
         m=m.clone();m.invert();
         var a:Point=m.transformPoint(viewport.topLeft),b:Point=m.transformPoint(viewport.bottomRight);
         var c:Point=m.transformPoint(new Point(viewport.right,viewport.top)),d:Point=m.transformPoint(new Point(viewport.left,viewport.bottom));
         var x:Number=Math.min(a.x,b.x,c.x,d.x),y:Number=Math.min(a.y,b.y,c.y,d.y);
         return new Rectangle(x,y,Math.max(a.x,b.x,c.x,d.x)-x,Math.max(a.y,b.y,c.y,d.y)-y);
      }
      private static function rasterHeader(node:DisplayObject) : Object
      {
         var m:Matrix=node.transform.matrix,matrix3D:Matrix3D=node.transform.matrix3D;
         return {matrix:m?[m.a,m.b,m.c,m.d,m.tx,m.ty]:null,
            matrix3D:matrix3D?matrix3D.clone():null,filters:node.filters,blendMode:node.blendMode,visible:node.visible};
      }
      private static function capturePixels(node:DisplayObject,viewport:Rectangle,saved:Object,reusable:BitmapData=null) : void
      {
         var r:Rectangle=node.getBounds(node),m:Matrix=node.transform.matrix;
         var drawMatrix:Matrix=new Matrix();
         if(m && viewport && node.parent && (r.width>2048 || r.height>2048 || r.width*r.height>1048576)){
            r=node.getBounds(node.parent).intersection(viewport);
            drawMatrix=m.clone();saved.matrix=[1,0,0,1,0,0];
         }
         var right:Number=Math.ceil(r.right),bottom:Number=Math.ceil(r.bottom);
         r.x=Math.floor(r.x);r.y=Math.floor(r.y);r.width=Math.max(1,right-r.x);r.height=Math.max(1,bottom-r.y);
         if(r.width>4096 || r.height>4096)throw new Error("Native resource exceeds drawing bounds");
         var pixels:BitmapData;
         if(reusable && reusable.width==r.width && reusable.height==r.height)
         {
            pixels=reusable;
            pixels.fillRect(pixels.rect,0);
         }
         else pixels=new BitmapData(r.width,r.height,true,0);
         drawMatrix.translate(-r.x,-r.y);
         var curtain:DisplayObject=node.mask;
         if(isScriptCurtain(curtain) && curtain.parent===node.parent && m && m.a*m.d!=m.b*m.c)
            drawWithCurtain(pixels,node,curtain,m,drawMatrix);
         else pixels.draw(node,drawMatrix,node.transform.colorTransform,null,null,true);
         saved.pixels=pixels;saved.x=r.x;saved.y=r.y;
      }
      private static function drawWithCurtain(pixels:BitmapData,node:DisplayObject,curtain:DisplayObject,nodeMatrix:Matrix,drawMatrix:Matrix) : void
      {
         var inverse:Matrix=nodeMatrix.clone();inverse.invert();
         var curtainMatrix:Matrix=curtain.transform.matrix;
         curtainMatrix.concat(inverse);curtainMatrix.concat(drawMatrix);
         var opacity:BitmapData=new BitmapData(pixels.width,pixels.height,true,0);
         var artwork:BitmapData=new BitmapData(pixels.width,pixels.height,true,0);
         node.mask=null;
         try{
            artwork.draw(node,drawMatrix,node.transform.colorTransform,null,null,true);
            opacity.draw(curtain is Bitmap?Bitmap(curtain).bitmapData:curtain,curtainMatrix,curtain.transform.colorTransform,null,null,true);
            var origin:Point=new Point();
            pixels.copyPixels(artwork,artwork.rect,origin,opacity,origin,true);
         }
         finally{node.mask=curtain;opacity.dispose();artwork.dispose();}
      }
      internal static function probeCurtainAlpha(fighter:FighterMain,controlCrop:Boolean) : Object
      {
         var node:DisplayObject=fighter.mc;
         var masked:DisplayObject=node.mask?node:fighter.getMC().mc;
         var mask:DisplayObject=masked.mask;
         if(!isScriptCurtain(mask))return null;
         var authored:uint=projectedAlphaCoverage(node),unmasked:uint;
         // Unlink and detach the bitmap so the reference draw contains just the fighter.
         var parent:DisplayObjectContainer=mask.parent,index:int=parent.getChildIndex(mask);
         masked.mask=null;parent.removeChild(mask);
         try{
            unmasked=projectedAlphaCoverage(node);
         }
         finally{
            parent.addChildAt(mask,index);masked.mask=mask;
         }
         var clipped:uint=authored;
         if(controlCrop && mask is Bitmap){
            // The static half-curtain can contain the entire current pose. Establish a partial overlap as a rendering control.
            var saved:Matrix=mask.transform.matrix,area:Rectangle=masked.getBounds(parent);
            var pixels:BitmapData=Bitmap(mask).bitmapData;
            mask.transform.matrix=new Matrix(area.width*0.6/pixels.width,0,0,
               area.height/pixels.height,area.x+area.width*0.2,area.y);
            try{clipped=projectedAlphaCoverage(node);}
            finally{mask.transform.matrix=saved;}
         }
         return {clipped:clipped,unmasked:unmasked,authored:authored,controlCrop:controlCrop};
      }
      private static function projectedAlphaCoverage(node:DisplayObject) : uint
      {
         var view:RollbackArt=new RollbackArt("interface"),sample:Object={};
         view.showNative(nativeSnapshot(node),true);
         try{
            capturePixels(view,null,sample);
            var pixels:BitmapData=sample.pixels as BitmapData;
            var bytes:ByteArray=pixels.getPixels(pixels.rect),coverage:uint=0;
            bytes.position=0;
            while(bytes.bytesAvailable)coverage+=bytes.readUnsignedInt()>>>24;
            return coverage;
         }
         finally{if(sample.pixels)sample.pixels.dispose();view.releaseNative();}
      }
      public function showNative(saved:Object,ownPixels:Boolean=false) : void
      {
         releaseNative();removeChildren();
         restoreNative(this,saved,ownPixels);
      }
      public function updateLiveNative(node:DisplayObject,viewport:Rectangle=null) : void
      {
         var bitmap:Bitmap=numChildren==1?getChildAt(0) as Bitmap:null;
         if(!bitmap || nativePixels.length!=1 || containsCurtain(node) || hasExternalBlend(node))
         {
            showNative(nativeSnapshot(node,viewport),true);
            return;
         }
         var saved:Object=rasterHeader(node);
         capturePixels(node,viewport,saved,nativePixels[0]);
         if(saved.pixels!==nativePixels[0])
         {
            showNative(saved,true);
            return;
         }
         bitmap.x=saved.x;bitmap.y=saved.y;
         applyNativeHeader(this,saved);
      }
      private function restoreNative(view:Sprite,saved:Object,ownPixels:Boolean) : void
      {
         view.graphics.clear();
         if(saved.layers){
            if(saved.graphics)view.graphics.drawGraphicsData(saved.graphics);
            for each(var layer:Object in saved.layers){
               var child:Sprite=new Sprite();
               restoreNative(child,layer,ownPixels);view.addChild(child);
            }
         }else{
            var pixels:BitmapData=ownPixels?saved.pixels:BitmapData(saved.pixels).clone();
            var bitmap:Bitmap=new Bitmap(pixels);bitmap.x=saved.x;bitmap.y=saved.y;bitmap.smoothing=true;
            nativePixels.push(pixels);view.addChild(bitmap);
         }
         applyNativeHeader(view,saved);
      }
      private function applyNativeHeader(view:Sprite,saved:Object) : void
      {
         if(saved.matrix3D)view.transform.matrix3D=Matrix3D(saved.matrix3D).clone();
         else{var m:Array=saved.matrix;view.transform.matrix=new Matrix(m[0],m[1],m[2],m[3],m[4],m[5]);}
         view.transform.colorTransform=saved.color || new ColorTransform();
         view.filters=saved.filters || [];view.blendMode=saved.blendMode || BlendMode.NORMAL;view.visible=saved.visible;
      }
      public function releaseNative() : void
      {
         for each(var pixels:BitmapData in nativePixels)pixels.dispose();
         nativePixels.length=0;
      }
      public static function disposeSnapshot(saved:Object) : void
      {
         if(saved.pixels)saved.pixels.dispose();
         for each(var layer:Object in saved.layers)disposeSnapshot(layer);
      }
      private static function nativeCanonical(pose:Object) : void
      {if(pose.kind=="flash.display::Shape" || pose.kind=="flash.display::Bitmap" && !pose.copiedBitmap)pose.art=true;for each(var child:Object in pose.children)nativeCanonical(child);}
      private static function load(name:String="byakuya") : Object
      {
         if(libraries[name]) return libraries[name];
         var folder:File=new File(File.applicationDirectory.nativePath).parent.resolvePath("build/rollback-assets");
         var stream:FileStream=new FileStream();stream.open(folder.resolvePath(name+"-art.json"),"read");
         var data:Object=JSON.parse(stream.readUTFBytes(stream.bytesAvailable));stream.close();
         if(data.schema!=3) throw new Error("Unsupported artwork table");
         var library:Object={tables:data.sprites,shapes:data.shapes,images:{},geometry:{},root:data.symbol};
         if(!library.shapes)throw new Error("Artwork fill/path metadata missing");
         var bytes:ByteArray=new ByteArray();stream.open(folder.resolvePath(name+"-art.bin"),"read");stream.readBytes(bytes);stream.close();
         bytes.uncompress();bytes.position=0;var count:uint=bytes.readUnsignedInt();
         for(var i:int=0;i<count;i++)
         {
            var id:uint=bytes.readUnsignedInt(),w:uint=bytes.readUnsignedInt(),h:uint=bytes.readUnsignedInt();
            var x:Number=bytes.readDouble(),y:Number=bytes.readDouble();
            var bitmap:BitmapData=new BitmapData(w,h,true,0);bitmap.setPixels(bitmap.rect,bytes);
            library.images[id]={bitmap:bitmap,x:x,y:y};
         }
         if(bytes.bytesAvailable) throw new Error("Trailing artwork bytes");
         libraries[name]=library;return library;
      }
      public function update(fighter:FighterMain,viewport:Rectangle=null) : void
      {
         if(isNative(resource) || fighter.mc.mask || fighter.getMC().mc.mask || RollbackFrozenPose.visibleOn(fighter)){updateLiveNative(fighter.mc,viewport);return;}
         releaseNative();
         var timeline:Object=fighter.getMC().mc;
         var symbol:int=symbolFor(getQualifiedClassName(timeline),resource),pose:Object=readTree(timeline as DisplayObject);
         canonicalize(pose,symbol,resource);showActorSymbol(symbol,fighter.x,fighter.y,fighter.direct,pose);
         transform.colorTransform=fighter.mc.transform.colorTransform;visible=fighter.mc.visible;
      }
      public function showPose(frame:int,px:Number,py:Number,direct:int,pose:Object) : void
      {showActorSymbol(708,px,py,direct,pose);}
      public function showActorSymbol(symbol:int,px:Number,py:Number,direct:int,pose:Object) : void
      {
         removeChildren();
         x=px;y=py;scaleX=direct;scaleY=1;
         var container:Sprite=new Sprite();addChild(container);apply(container,pose);render(symbol,pose,container,0);
      }
      public static function symbolFor(kind:String,resource:String="byakuya") : int
      {
         if(isNative(resource))return 0;
         var library:Object=load(resource);
         if(!library.symbols){var stream:FileStream=new FileStream();stream.open(new File(File.applicationDirectory.nativePath).parent.resolvePath("build/rollback-assets/"+resource+"-symbols.json"),"read");
            library.symbols=JSON.parse(stream.readUTFBytes(stream.bytesAvailable)).symbols;stream.close();}
         var name:String=kind.split("::").join(".");if(library.symbols[name]===undefined)throw new Error("Missing combat artwork symbol: "+kind);return library.symbols[name];
      }
      public function showSymbol(symbol:int,pose:Object) : void
      {removeChildren();x=y=0;scaleX=scaleY=1;var group:Sprite=new Sprite();addChild(group);apply(group,pose);render(symbol,pose,group,0);}
      private function render(id:int,pose:Object,parent:Sprite,depth:int) : void
      {
         var library:Object=load(resource),tables:Object=library.tables;
         if(depth>32 || !tables[id] || pose.frame<1 || pose.frame>tables[id].frames.length)throw new Error("Unsupported projected sprite/frame");
         var frame:Object=tables[id].frames[pose.frame-1];
         var base:Array=baseChildren(pose);
         if(frame.children!=base.length)throw new Error("Artwork/runtime topology differs at symbol "+id+" frame "+pose.frame);
         var masks:Array=[];
         for each(var record:Object in frame.parts)
         {
            var child:Object=base[record.index];if(!child.visible)continue;
            if(record.unsupported)throw new Error("Artwork needs unimplemented clipping/filter projection");
            while(masks.length && record.depth>masks[masks.length-1].until)masks.pop();
            var host:Sprite=masks.length?masks[masks.length-1].host:parent;
            var group:Sprite=new Sprite();host.addChild(group);apply(group,child);
            if(record.filters)group.filters=buildFilters(record.filters);
            if(record.sprite)render(record.id,child,group,depth+1);
            else
            {
               var shape:Shape=new Shape();
               shape.graphics.copyFrom(shapeGeometry(library,record.id).graphics);
               group.addChild(shape);
            }
            if(record.clipDepth>record.depth){var masked:Sprite=new Sprite();host.addChild(masked);masked.mask=group;masks.push({until:record.clipDepth,host:masked});}
         }
      }
      private static function shapeGeometry(library:Object,id:int) : Shape
      {
         var shape:Shape=library.geometry[id] as Shape;
         if(shape)return shape;
         shape=new Shape();
         var fill:Object=library.shapes[id],images:Object=library.images,g:Graphics=shape.graphics;
         if(fill.commands)drawCommands(g,fill.commands,images);
         else{
            var source:Object=images[id];
            if(!source)throw new Error("Shape image missing: "+id);
            var fm:Array=fill.matrix,path:Array=fill.path;
            if(fill.type==0)g.beginFill(uint(fill.color)&0xffffff,(uint(fill.color)>>>24)/255);
            else g.beginBitmapFill(source.bitmap,new Matrix(fm[0],fm[1],fm[2],fm[3],fm[4],fm[5]),fill.repeat,fill.smooth);
            g.moveTo(path[0][0],path[0][1]);
            for(var j:int=1;j<path.length;j++)g.lineTo(path[j][0],path[j][1]);
            g.endFill();
         }
         library.geometry[id]=shape;
         return shape;
      }
      private static function buildFilters(rows:Array) : Array
      {
         var result:Array=[];
         for each(var p:Object in rows){
            if(p.kind=="BLURFILTER")result.push(new BlurFilter(p.blurX,p.blurY,p.passes));
            else if(p.kind=="GLOWFILTER")result.push(new GlowFilter(uint(p.glowColor)&0xffffff,(uint(p.glowColor)>>>24)/255,p.blurX,p.blurY,p.strength,p.passes,p.innerGlow,p.knockout));
            else if(p.kind=="COLORMATRIXFILTER")result.push(new ColorMatrixFilter(p.matrix));
            else if(p.kind=="DROPSHADOWFILTER")result.push(new DropShadowFilter(p.distance,p.angle*180/Math.PI,uint(p.dropShadowColor)&0xffffff,(uint(p.dropShadowColor)>>>24)/255,p.blurX,p.blurY,p.strength,p.passes,p.innerShadow,p.knockout,!p.compositeSource));
            else throw new Error("Artwork filter adapter missing: "+p.kind);
         }return result;
      }
      private static function drawCommands(g:Graphics,commands:Array,images:Object) : void
      {
         for each(var c:Array in commands){
            var matrix:Matrix,m:Array,colors:Array,alphas:Array;
            if(c[0]=="bitmap" || c[0]=="lineBitmap"){m=c[2];matrix=new Matrix(m[0],m[1],m[2],m[3],m[4],m[5]);
               if(c[0]=="bitmap")g.beginBitmapFill(images[c[1]].bitmap,matrix,c[3],c[4]);else g.lineBitmapStyle(images[c[1]].bitmap,matrix,c[3],c[4]);}
            else if(c[0]=="fill")g.beginFill(uint(c[1])&0xffffff,(uint(c[1])>>>24)/255);
            else if(c[0]=="end")g.endFill();
            else if(c[0]=="move")g.moveTo(c[1],c[2]);
            else if(c[0]=="to")g.lineTo(c[1],c[2]);
            else if(c[0]=="curve")g.curveTo(c[1],c[2],c[3],c[4]);
            else if(c[0]=="lineClear")g.lineStyle();
            else if(c[0]=="line")g.lineStyle(c[1],uint(c[2])&0xffffff,(uint(c[2])>>>24)/255,c[3],c[4],["round","none","square"][c[5]],["round","bevel","miter"][c[6]],c[7]);
            else if(c[0]=="gradient" || c[0]=="lineGradient"){
               colors=[];alphas=[];for each(var color:uint in c[2]){colors.push(color&0xffffff);alphas.push((color>>>24)/255);}
               m=c[4];matrix=new Matrix(m[0],m[1],m[2],m[3],m[4],m[5]);
               var args:Array=[c[1]==16?"linear":"radial",colors,alphas,c[3],matrix,["pad","reflect","repeat"][c[5]],c[6]==1?"linearRGB":"rgb",c[7]];
               if(c[0]=="gradient")g.beginGradientFill.apply(g,args);else g.lineGradientStyle.apply(g,args);
            }else throw new Error("Unknown vector projection command");
         }
      }
      private static function apply(display:DisplayObject,pose:Object) : void
      {
         var m:Array=pose.matrix,c:Array=pose.color;
         if(m[0]!=1 || m[1]!=0 || m[2]!=0 || m[3]!=1 || m[4]!=0 || m[5]!=0)
            display.transform.matrix=new Matrix(m[0],m[1],m[2],m[3],m[4],m[5]);
         if(c[0]!=1 || c[1]!=1 || c[2]!=1 || c[3]!=1 || c[4]!=0 || c[5]!=0 || c[6]!=0 || c[7]!=0)
            display.transform.colorTransform=new ColorTransform(c[0],c[1],c[2],c[3],c[4],c[5],c[6],c[7]);
         if(!pose.visible)display.visible=false;
      }
      public static function readPose(node:DisplayObject) : Object
      { var pose:Object=readTree(node);canonicalize(pose);return pose; }
      public static function canonicalize(pose:Object,id:int=708,resource:String="byakuya") : void
      {
         if(isNative(resource)){nativeCanonical(pose);return;}
         var tables:Object=load(resource).tables;
         if(!tables[id] || pose.frame<1 || pose.frame>tables[id].frames.length)throw new Error("Artwork pose outside the audited symbol graph");
         var frame:Object=tables[id].frames[pose.frame-1];
         var base:Array=baseChildren(pose);
         if(frame.children!=base.length)throw new Error("Artwork pose topology mismatch: "+resource+" symbol "+id+" frame "+pose.frame+" expected "+frame.children+" actual "+base.length);
         for each(var extra:Object in pose.children)if(extra.foreignTemplate)nativeCanonical(extra);
         for each(var part:Object in frame.parts)
         {
            var child:Object=base[part.index];
            if(part.sprite)canonicalize(child,part.id,resource);
            else
            {
               // Anonymous Shape placement is immutable presentation data, not simulation state.
               // AS3 writes mark Flash tween properties as script-overridden after restoration.
               if(child.fields)for(var key:String in child.fields)throw new Error("Artwork Shape has mutable script data: "+key);
               child.art=true;child.matrix=part.matrix;child.color=part.color;child.visible=part.visible;
            }
         }
      }
      public static function readTree(node:DisplayObject,rootResource:String=null) : Object
      {
         if(rootResource==null)rootResource=RollbackContext.resourceFor(node);
         var m:Matrix=node.transform.matrix,c:ColorTransform=node.transform.colorTransform;
         var out:Object={frame:node is MovieClip?MovieClip(node).currentFrame:0,visible:node.visible,
            matrix:[m.a,m.b,m.c,m.d,m.tx,m.ty],color:[c.redMultiplier,c.greenMultiplier,c.blueMultiplier,c.alphaMultiplier,c.redOffset,c.greenOffset,c.blueOffset,c.alphaOffset],children:[]};
         if(Object(node).hasOwnProperty("$rollbackTemplate") && Object(node)["$rollbackTemplate"]){out.template=true;if(RollbackContext.resourceFor(node)!=rootResource)out.foreignTemplate=true;}
         if(node is DisplayObjectContainer)for(var i:int=0;i<DisplayObjectContainer(node).numChildren;i++)out.children.push(readTree(DisplayObjectContainer(node).getChildAt(i),rootResource));
         return out;
      }
      private static function baseChildren(pose:Object) : Array
      {
         var children:Array=pose.children;
         for(var i:int=0;i<children.length;i++){
            if(!children[i].foreignTemplate)continue;
            var rows:Array=children.slice(0,i);
            for(var j:int=i+1;j<children.length;j++)if(!children[j].foreignTemplate)rows.push(children[j]);
            return rows;
         }
         return children;
      }
   }
}
