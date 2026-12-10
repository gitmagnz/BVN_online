package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import flash.display.Bitmap;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.geom.Matrix;
   import flash.geom.Matrix3D;
   import flash.geom.Vector3D;
   import flash.geom.Transform;
   import flash.geom.ColorTransform;
   import flash.geom.Point;import flash.geom.Rectangle;
   import flash.utils.describeType;
   import flash.utils.getQualifiedClassName;
   import flash.utils.Dictionary;
   import flash.text.TextField;
   import flash.media.SoundTransform;
   import net.play5d.game.bvn.interfaces.IGameSprite;
   import net.play5d.game.bvn.fighter.ctrler.FighterKeyCtrl;
   import net.play5d.game.bvn.fighter.vos.MoveTargetParamVO;
   import net.play5d.game.bvn.map.MapLayer;

   // Explicit pose memento for guard-instrumented resources. Bindings are in-process references.
   public final class RollbackPose
   {
      private static const KIMIMARO:String="kimimaro_goninshu_fla::咒印君麻吕_4";
      private static var declared:Dictionary=new Dictionary(true);
      private static const IDENTITY_MATRIX:Array=[1,0,0,1,0,0];
      private static const IDENTITY_COLOR:Array=[1,1,1,1,0,0,0,0];
      private static const EMPTY_FIELDS:Object={};
      private static const EMPTY_CHILDREN:Array=[];
      private static const NULL_SLOT:Object={kind:null,children:EMPTY_CHILDREN};
      private static const NULL_FIELD:Object={data:null};
      private static const VISIBLE_NATIVE_SHAPE:Object={kind:"flash.display::Shape",frame:0,visible:true,
         matrix:IDENTITY_MATRIX,color:IDENTITY_COLOR,fields:EMPTY_FIELDS,children:EMPTY_CHILDREN,art:true};
      private static const HIDDEN_NATIVE_SHAPE:Object={kind:"flash.display::Shape",frame:0,visible:false,
         matrix:IDENTITY_MATRIX,color:IDENTITY_COLOR,fields:EMPTY_FIELDS,children:EMPTY_CHILDREN,art:true};
      public static function capture(root:MovieClip,symbol:int=708,resource:String="byakuya",refs:RollbackCombatReferences=null) : Object
      {
         var bindings:Array = [];
         var nativeArtwork:Boolean=RollbackArt.isNative(resource);
         var pose:Object=read(root,root,bindings,refs,true,nativeArtwork);
         if(!nativeArtwork)RollbackArt.canonicalize(pose,symbol,resource);
         return {pose:pose,bindings:bindings};
      }
      public static function captureHeader(root:MovieClip,refs:RollbackCombatReferences) : Object
      {var bindings:Array=[];return {pose:read(root,root,bindings,refs,false),bindings:bindings};}
      public static function restoreHeader(root:MovieClip,saved:Object,refs:RollbackCombatReferences) : void
      {bind(root,root,saved.pose,saved.bindings,refs,false);}
      private static function read(node:DisplayObject, root:MovieClip, bindings:Array,refs:RollbackCombatReferences,
                                   recurse:Boolean=true,nativeArtwork:Boolean=false) : Object
      {
         // Native timelines can reserve a display-list slot without exposing a DisplayObject.
         // Baked artwork may canonicalize its slots in place.
         if(!node)return nativeArtwork?NULL_SLOT:{kind:null,children:[]};
         var transform:Transform=node.transform;
         var three:Matrix3D=transform?transform.matrix3D:null;
         var m:Matrix=transform?transform.matrix:null;
         var c:ColorTransform=transform?transform.colorTransform:null;
         var identityMatrix:Boolean=!m || m.a==1 && m.b==0 && m.c==0 && m.d==1 && m.tx==0 && m.ty==0;
         var identityColor:Boolean=!c || c.redMultiplier==1 && c.greenMultiplier==1 && c.blueMultiplier==1 &&
            c.alphaMultiplier==1 && c.redOffset==0 && c.greenOffset==0 && c.blueOffset==0 && c.alphaOffset==0;
         var kind:String=getQualifiedClassName(node),shape:Boolean=kind=="flash.display::Shape";
         var blend:String=node.blendMode,visible:Boolean=node.visible;
         var maskPart:Boolean=refs && kimimaroMaskPart(node,root);
         var timelineOwned:Boolean=node!==root && (node.name=="bdmn" || node.name=="AImain" || node.name=="assistmian" || node.name.indexOf("atm")>=0);
         // A base Shape has no script fields. The native restore path leaves artwork
         // in place, so identical value records can be shared without sharing a clip.
         if(nativeArtwork && shape && identityMatrix && identityColor && !three && blend=="normal" && !maskPart && !timelineOwned){
            if(refs)refs.sharedIdentityShapes++;
            return visible?VISIBLE_NATIVE_SHAPE:HIDDEN_NATIVE_SHAPE;
         }
         var out:Object = {kind:kind,frame:node is MovieClip ? MovieClip(node).currentFrame : 0,
            matrix:identityMatrix?IDENTITY_MATRIX:RollbackValues.packNumbers([m.a,m.b,m.c,m.d,m.tx,m.ty]),
            color:identityColor?IDENTITY_COLOR:RollbackValues.packNumbers([c.redMultiplier,c.greenMultiplier,c.blueMultiplier,c.alphaMultiplier,
               c.redOffset,c.greenOffset,c.blueOffset,c.alphaOffset]),visible:visible,
            fields:shape?EMPTY_FIELDS:{},children:shape?EMPTY_CHILDREN:[]};
         if(three){
            var raw:Array=[];
            for each(var number:Number in three.rawData)raw.push(number);
            out.matrix3D=RollbackValues.packNumbers(raw);
         }
         if(blend!="normal")out.blendMode=blend;
         if(refs && (node===root || maskPart) && node.cacheAsBitmap)out.cached=true;
         if(maskPart && node.mask){
            var maskPath:Array=displayPath(node.mask,root);
            if(maskPath==null)throw new Error("Kimimaro's background mask left its animation");
            out.scriptMask=maskPath;
         }
         if(refs && (node===root || node is MapLayer)){
            var scriptFilters:Array=node.filters;
            if(scriptFilters.length)out.filters=RollbackValues.pack(RollbackScriptFilters.capture(scriptFilters));
         }
         if(node is TextField)out.text=TextField(node).htmlText;
         if(node is MovieClip){out.objectBinding=bindings.length;bindings.push(node);}
         else if(node is Bitmap && RollbackDynamicArtwork.isCopiedTarget(root)){
            out.copiedBitmap=true;out.objectBinding=bindings.length;bindings.push(node);
         }
         else if(out.kind=="Snowflake" && node.parent && getQualifiedClassName(node.parent)=="ParticleGenerator"){
            out.snowflake=true;out.objectBinding=bindings.length;bindings.push(node);
         }
         if(Object(node).hasOwnProperty("$rollbackTemplate") && Object(node)["$rollbackTemplate"]){out.template=true;if(RollbackContext.resourceFor(node)!=RollbackContext.resourceFor(root))out.foreignTemplate=true;if(refs)out.templateId=refs.templateId(node as MovieClip);}
         // These audited geometry probes have native timeline placements. AS3 matrix writes freeze later SWF tweens.
         if(timelineOwned)out.timelineOwned=true;
         if(nativeArtwork && (shape || kind=="flash.display::Bitmap" && !out.copiedBitmap))out.art=true;
         if(shape)return out;
         if(refs && node is MovieClip)out.subscriptions=RollbackResourceEvents.capture(node as MovieClip);
         var type:Class=Object(node).constructor as Class;
         var fixed:Array=declared[type];
         if(!fixed)
         {
            fixed=[];
            for each(var entry:XML in describeType(node).variable)fixed.push(String(entry.@name));
            fixed.sort();
            declared[type]=fixed;
         }
         var sorted:Array=fixed;
         for(var dynamicKey:String in node)
         {
            if(sorted.indexOf(dynamicKey)>=0)continue;
            if(sorted===fixed)sorted=fixed.concat();
            sorted.push(dynamicKey);
         }
         if(sorted!==fixed)sorted.sort();
         for each(var key:String in sorted)
         {
            if(RollbackAuthoredMotion.recipeField(out.kind,key))continue;
            var value:* = Object(node)[key];
            // Minato only uses jian3_mc immediately after assigning getChildByName("jian3").
            if(key=="jian3_mc" && String(out.kind).indexOf("minato_fla::") == 0 && value is MovieClip && !value.parent){out.fields[key]={data:null};continue;}
            // The secret-super script retains the destroyed HUD snow generator after its final use.
            if(key=="snowfall" && out.kind=="rukia_fla::始露全动作_10" && value is MovieClip && !value.parent)value=null;
             // The resource reads each of these fields only on its own removal frame.
             if(out.kind==KIMIMARO && (key=="shadow1" || key=="shadow2" || key=="inAir") && value is MovieClip && !value.parent)value=null;
            if(refs && out.kind==RollbackGinEffects.KIND && value is MovieClip){
               if(RollbackGinEffects.owns(key)){
                  out.fields[key]=value.parent?{ginEffect:RollbackGinEffects.capture(value as MovieClip,bindings,refs)}:{data:null};
                  continue;
               }
               if(key=="speedLine" && !value.parent)value=null;
            }
            if(refs && value is IGameSprite){out.fields[key]={entity:refs.entityId(value as IGameSprite)};continue;}
            if(value is Function){if(!refs)throw new Error("Pose contains a callback: "+key);out.fields[key]={data:RollbackValues.pack(value)};continue;}
            if(value is FighterKeyCtrl || value is MoveTargetParamVO){out.fields[key]={data:RollbackValues.pack(value)};continue;}
            if(value is Point || value is Rectangle || value is Matrix || value is Matrix3D || value is Vector3D || value is ColorTransform || value is SoundTransform || value is Date){out.fields[key]={data:RollbackValues.pack(value)};continue;}
            if(refs && key=="targetBitmap" && value is Bitmap && RollbackFrozenPose.usesTargetBitmap(out.kind))
            {
               out.fields[key]={frozenBitmap:RollbackFrozenPose.capture(value as Bitmap,bindings,refs)};
               continue;
            }
            if(refs && key=="curtain" && value is Bitmap && RollbackDynamicArtwork.usesCurtain(out.kind)){
               out.fields[key]={curtain:RollbackDynamicArtwork.captureCurtain(node,value as Bitmap,bindings)};
               continue;
            }
            var valueKind:String=value!=null && typeof value=="object" && !(value is Array)?getQualifiedClassName(value):null;
            if(valueKind && valueKind.indexOf("__AS3__.vec::Vector.")==0){var items:Array=[];for each(var item:* in value)items.push(item);out.fields[key]={vector:valueKind,data:RollbackValues.pack(items)};continue;}
            if(valueKind && valueKind!="Object")
            {
               var path:Array = value is DisplayObject ? displayPath(value as DisplayObject,root) : null;
               if(path != null) out.fields[key] = {display:path};
               else
               {
                  var reference:Object=refs?refs.binding(value):null;
                  if(reference){out.fields[key]={reference:reference};continue;}
                  if(refs && !(value is Class))throw new Error("Unsupported external pose reference: "+valueKind+" at "+key);
                  out.fields[key] = {binding:bindings.length,kind:valueKind};
                  bindings.push(value);
               }
            }
            else out.fields[key] = value===null?NULL_FIELD:{data:RollbackValues.pack(value)};
         }
         if(recurse && node is DisplayObjectContainer)
         {
            var container:DisplayObjectContainer = node as DisplayObjectContainer;
             for(var i:int=0;i<container.numChildren;i++) out.children.push(read(container.getChildAt(i),root,bindings,refs,true,nativeArtwork));
         }
         return out;
      }
      private static function displayPath(node:DisplayObject, root:MovieClip) : Array
      {
         var path:Array = [];
         while(node != root)
         {
            if(node.parent == null) return null;
            path.unshift(node.parent.getChildIndex(node)); node = node.parent;
         }
         return path;
      }
      private static function kimimaroMaskPart(node:DisplayObject,root:MovieClip) : Boolean
      {
         return node.parent===root && (node.name=="back" || node.name=="tocDoTuyen") &&
            getQualifiedClassName(root)==KIMIMARO;
      }
      public static function restore(root:MovieClip, saved:Object,refs:RollbackCombatReferences=null) : void
      {
         if(RollbackContext.restoring) throw new Error("Nested pose restoration");
         RollbackContext.restoring = true;
         try { seek(root,saved.pose,saved.bindings); bind(root,root,saved.pose,saved.bindings,refs); }
         finally { RollbackContext.restoring = false; }
         RollbackTimelineDriver.restored(root);
      }
      private static function seek(node:DisplayObject, state:Object,bindings:Array) : void
      {
         if(state.kind==null)return;
         if(getQualifiedClassName(node) != state.kind)
            throw new Error("Timeline class changed during restoration: expected "+state.kind+", got "+getQualifiedClassName(node));
         if(state.templateId && RollbackContext.snapshotReferences)RollbackContext.snapshotReferences.registerTemplate(state.templateId,node as MovieClip);
         if(node is MovieClip) MovieClip(node).gotoAndStop(state.frame);
         if(node is DisplayObjectContainer)
         {
            var container:DisplayObjectContainer = node as DisplayObjectContainer;
            while(container.numChildren>state.children.length){var extra:DisplayObject=container.getChildAt(container.numChildren-1);if(Object(extra).hasOwnProperty("$rollbackTemplate") && Object(extra)["$rollbackTemplate"]){container.removeChild(extra);continue;}break;}
            // A timeline change can replace a child while leaving the count unchanged.
            for(var wantedIndex:int=0;wantedIndex<state.children.length;wantedIndex++){
               var childState:Object=state.children[wantedIndex];
               if(childState.kind==null)continue;
               if(childState.copiedBitmap || childState.snowflake){
                  var visibleObject:DisplayObject=bindings[childState.objectBinding] as DisplayObject;
                  if(visibleObject.parent!==container || container.getChildIndex(visibleObject)!=wantedIndex)container.addChildAt(visibleObject,wantedIndex);
                  continue;
               }
               if(wantedIndex<container.numChildren && getQualifiedClassName(container.getChildAt(wantedIndex))==childState.kind)continue;
               var found:int=-1;
               for(var search:int=wantedIndex+1;search<container.numChildren;search++)
                  if(getQualifiedClassName(container.getChildAt(search))==childState.kind){found=search;break;}
               if(found>=0){
                  // Keep the matching child at its native timeline depth. Reindexing
                  // it through AS3 can leave it on stage after the next SWF placement.
                  while(found-->wantedIndex)container.removeChildAt(wantedIndex);
                  continue;
               }
               var selected:DisplayObject=childState.hasOwnProperty("objectBinding")?bindings[childState.objectBinding] as DisplayObject:null;
               if(!selected || getQualifiedClassName(selected)!=childState.kind)
                  throw new Error("Missing captured timeline child "+childState.kind+" at "+state.kind+"["+wantedIndex+"]");
               container.addChildAt(selected,wantedIndex);
            }
            while(container.numChildren>state.children.length)container.removeChildAt(container.numChildren-1);
            for(var i:int=0;i<container.numChildren;i++) seek(container.getChildAt(i),state.children[i],bindings);
         }
      }
      private static function bind(node:DisplayObject, root:MovieClip, state:Object, bindings:Array,refs:RollbackCombatReferences,recurse:Boolean=true) : void
      {
         if(state.kind==null)return;
         if(state.art && !state.timelineOwned && state.kind=="flash.display::Shape")return;
         var fixed:Array=declared[Object(node).constructor as Class] || [];
         for(var dynamicKey:String in node)if(!state.fields.hasOwnProperty(dynamicKey) && fixed.indexOf(dynamicKey)<0)delete Object(node)[dynamicKey];
         var m:Array=state.matrix,c:Array=state.color;
         if(!state.art && !state.timelineOwned && node.transform)
         {
            var current:Matrix=node.transform.matrix,color:ColorTransform=node.transform.colorTransform || new ColorTransform();
            if(state.matrix3D){
               var raw:Vector.<Number>=Vector.<Number>(RollbackValues.unpack(state.matrix3D)),old:Matrix3D=node.transform.matrix3D;
               if(!old || old.rawData.toString()!=raw.toString())node.transform.matrix3D=new Matrix3D(raw);
            }else if(!current || current.a!=m[0] || current.b!=m[1] || current.c!=m[2] || current.d!=m[3] || current.tx!=m[4] || current.ty!=m[5]){
               m=RollbackValues.unpack(m) as Array;
               node.transform.matrix=new Matrix(m[0],m[1],m[2],m[3],m[4],m[5]);
            }
            if(color.redMultiplier!=c[0] || color.greenMultiplier!=c[1] || color.blueMultiplier!=c[2] || color.alphaMultiplier!=c[3] || color.redOffset!=c[4] || color.greenOffset!=c[5] || color.blueOffset!=c[6] || color.alphaOffset!=c[7]){
               c=RollbackValues.unpack(c) as Array;
               node.transform.colorTransform=new ColorTransform(c[0],c[1],c[2],c[3],c[4],c[5],c[6],c[7]);
            }
            if(node.visible!=state.visible)node.visible = state.visible;
            var blend:String=state.blendMode || "normal";if(node.blendMode!=blend)node.blendMode=blend;
         }
         if(state.timelineOwned && node.visible!=state.visible)node.visible=state.visible;
         if(refs && (node===root || node is MapLayer))RollbackScriptFilters.restore(node,state);
         if(refs && (node===root || kimimaroMaskPart(node,root)) && node.cacheAsBitmap!=Boolean(state.cached))node.cacheAsBitmap=Boolean(state.cached);
         if(refs && (state.scriptMask || node.mask && kimimaroMaskPart(node,root))){
            var mask:DisplayObject=null;
            if(state.scriptMask){
               mask=root;
               for each(var maskIndex:int in state.scriptMask)mask=DisplayObjectContainer(mask).getChildAt(maskIndex);
            }
            if(node.mask!==mask)node.mask=mask;
         }
         if(node is TextField && state.hasOwnProperty("text") && TextField(node).htmlText!==state.text)TextField(node).htmlText=state.text;
         if(state.subscriptions)RollbackResourceEvents.restore(node as MovieClip,state.subscriptions);
         for(var key:String in state.fields)
         {
            var item:Object=state.fields[key], value:*;
            if(item.hasOwnProperty("reference")){if(!refs)throw new Error("Missing pose bindings");value=refs.restoreBinding(item.reference);}
            else if(item.hasOwnProperty("entity")){if(!refs)throw new Error("Missing pose entity references");value=refs.entity(item.entity);}
            else if(item.hasOwnProperty("display"))
            {
               value = root;
               for each(var index:int in item.display) value = DisplayObjectContainer(value).getChildAt(index);
            }
            else if(item.hasOwnProperty("frozenBitmap")) value=RollbackFrozenPose.restore(item.frozenBitmap,bindings,refs);
            else if(item.hasOwnProperty("curtain")) value=RollbackDynamicArtwork.restoreCurtain(item.curtain,node,bindings,refs);
            else if(item.hasOwnProperty("ginEffect")) value=RollbackGinEffects.queue(item.ginEffect,bindings,refs);
            else if(item.hasOwnProperty("binding")) value=bindings[item.binding];
            else if(item.vector){value=Object(node)[key];value.length=0;for each(var element:* in RollbackValues.unpack(item.data))value.push(element);}
            else value=RollbackValues.unpack(item.data);
            Object(node)[key] = value;
         }
         if(recurse && node is DisplayObjectContainer)
         {
            var container:DisplayObjectContainer=node as DisplayObjectContainer;
            for(var i:int=0;i<container.numChildren;i++) bind(container.getChildAt(i),root,state.children[i],bindings,refs);
         }
      }
   }
}
