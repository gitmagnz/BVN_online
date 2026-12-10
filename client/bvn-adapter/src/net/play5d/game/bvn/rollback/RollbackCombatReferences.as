package net.play5d.game.bvn.rollback
{
   import flash.geom.Rectangle;
   import flash.utils.Dictionary;
   import net.play5d.game.bvn.interfaces.IGameSprite;
   import net.play5d.game.bvn.interfaces.BaseGameSprite;
   import net.play5d.game.bvn.data.TeamVO;
   import net.play5d.game.bvn.fighter.models.HitVO;
   import net.play5d.game.bvn.fighter.Bullet;
   import flash.geom.Point;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.utils.describeType;
   import net.play5d.game.bvn.fighter.*;
   import net.play5d.game.bvn.fighter.ctrler.*;
   import net.play5d.game.bvn.fighter.models.FighterHitModel;
   import net.play5d.game.bvn.views.effects.BlackBackView;
   import net.play5d.game.bvn.ctrl.game_ctrls.GameCtrl;
   import net.play5d.game.bvn.map.FloorVO;
   import net.play5d.game.bvn.map.MapMain;
   import net.play5d.game.bvn.stage.GameCamera;

   // Explicit, stable reference boundary for simulation snapshots. Never serializes a display object graph.
   public final class RollbackCombatReferences
   {
      public var entities:Object={};
      public var teams:Object={};
      public var interfaceRoot:MovieClip;
      internal var restoredCurtains:Array=[];
      internal var ginLayer:DisplayObjectContainer;
      internal var restoredGinEffects:Array=[];
      public var templates:Object={},requiredTemplates:Object={};
      private var templateIds:Dictionary=new Dictionary(true);
      public function registeredTemplate(node:MovieClip) : String {return templateIds[node] as String;}
      public function registerTemplate(id:String,node:MovieClip) : void {var previous:MovieClip=templates[id] as MovieClip;if(previous && previous!==node)RollbackContext.registerResource(node,RollbackContext.resourceFor(previous));templates[id]=node;templateIds[node]=id;}
      public function resetTemplates() : void {templates={};templateIds=new Dictionary(true);}
      public function templateId(node:MovieClip) : String
      {var id:String=templateIds[node];if(!id || templates[id]!==node)throw new Error("Unregistered script template");requiredTemplates[id]=true;return id;}
      private function templateBinding(value:Object) : Object
      {var node:DisplayObject=value as DisplayObject,path:Array=[];while(node){var id:String=templateIds[node];if(id && templates[id]===node){requiredTemplates[id]=true;return {kind:"templatePath",id:id,path:path};}if(!node.parent)break;path.unshift(node.parent.getChildIndex(node));node=node.parent;}return null;}
      public var mapRoot:MovieClip,mapObject:MapMain;
      public var stageCamera:GameCamera;
      private function mapPath(value:Object) : Array
      {var node:DisplayObject=value as DisplayObject,path:Array=[];while(node && node!==mapRoot){if(!node.parent)return null;path.unshift(node.parent.getChildIndex(node));node=node.parent;}return node && node===mapRoot?path:null;}
      private function interfacePath(value:Object) : Array
      {var node:DisplayObject=value as DisplayObject,path:Array=[];while(node && node!==interfaceRoot){if(!node.parent)return null;path.unshift(node.parent.getChildIndex(node));node=node.parent;}return node && node===interfaceRoot?path:null;}
      private var rectangleIds:Dictionary=new Dictionary(true),rectangles:Object={};
      private var hitIds:Dictionary=new Dictionary(true),restoredHits:Array=[];
      public var capturedHits:Array=[];
      private var previousHits:Array=[];
      public var reusedHitRows:int;
      public var newHitRows:int;
      public var sharedHitIndices:int;
      private static const SHARED_HIT_INDEX_LIMIT:int=256;
      private static const sharedHitReferences:Array=[];
      public var sharedIdentityShapes:int;
      public var capturedFunctions:Array=[],functionObjects:Array=[];
      private var functionIds:Dictionary=new Dictionary(true),functionStates:Array=[],restoredFunctions:Array=[];
      private var functionLocations:Dictionary=new Dictionary(true);
      private static var methodNames:Dictionary=new Dictionary(true);
      private function ownerRef(value:Object) : Object
      {
         var template:Object=templateBinding(value);if(template)return template;
         if(value is DisplayObject)for each(var entity:IGameSprite in entities){var node:DisplayObject=value as DisplayObject,path:Array=[];
            while(node && node!==entity.getDisplay()){if(!node.parent)break;path.unshift(node.parent.getChildIndex(node));node=node.parent;}
            if(node===entity.getDisplay())return {kind:"displayPath",id:entityId(entity),path:path};}
         var ref:Object=binding(value);if(ref)return ref;throw new Error("Unsupported callback owner");
      }
      private function functionOwner(ref:Object) : Object
      {if(ref.kind!="displayPath")return restoreBinding(ref);var node:DisplayObject=entity(ref.id).getDisplay();for each(var index:int in ref.path)node=DisplayObjectContainer(node).getChildAt(index);return node;}
      private function requireFunctionOwner(ref:Object) : void {if(ref && ref.kind=="templatePath")requiredTemplates[ref.id]=true;else if(ref && ref.id && entities[ref.id])entityId(entities[ref.id]);}
      private function candidate(value:Object,fn:Function) : String
      {if(!value)return null;var type:Class=Object(value).constructor as Class;if(!methodNames[type]){var names:Array=[];for each(var row:XML in describeType(value).method)if(String(row.@declaredBy).indexOf("flash.")!=0)names.push(String(row.@name));methodNames[type]=names;}for each(var name:String in methodNames[type])if(value[name]===fn)return name;return null;}
      public function functionRef(fn:Function) : int
      {
         if(functionIds[fn]!==undefined)return int(functionIds[fn]);var index:int=capturedFunctions.length;functionIds[fn]=index;capturedFunctions.push(null);functionObjects.push(fn);
         var wrapped:Object=RollbackCallable.info(fn),state:Object;
         if(wrapped){state={code:wrapped.code,owner:wrapped.ownerRef || ownerRef(wrapped.owner),activation:RollbackValues.pack(RollbackCallable.activation(wrapped.activation))};requireFunctionOwner(state.owner);capturedFunctions[index]=state;return index;}
         if(functionLocations[fn]){requireFunctionOwner(functionLocations[fn].owner);capturedFunctions[index]=functionLocations[fn];return index;}
         var values:Array=[];
         var visit:Function=function(node:DisplayObject):void{if(node is MovieClip)values.push(node);if(node is DisplayObjectContainer)for(var n:int=0;n<DisplayObjectContainer(node).numChildren;n++)visit(DisplayObjectContainer(node).getChildAt(n));};
         for each(var entity:IGameSprite in entities){values.push(entity);visit(entity.getDisplay());if(entity is FighterMain){var f:FighterMain=entity as FighterMain;
               values.push(f.getCtrler(),f.getCtrler().getMcCtrl(),f.getCtrler().getEffectCtrl(),f.getCtrler().hitModel,f.getMC(),f.getCtrler().getMcCtrl().getActionCtrler());if(f.getActionCtrl() is FighterAICtrl)values.push(FighterAICtrl(f.getActionCtrl()).rollbackLogic());}}
         if(interfaceRoot)visit(interfaceRoot);if(mapRoot)visit(mapRoot);
         for each(var value:Object in values){var name:String=candidate(value,fn);if(name){state={method:name,owner:ownerRef(value)};functionLocations[fn]=state;capturedFunctions[index]=state;return index;}}
         throw new Error("Callback requires resource closure metadata");
      }
      public function beginFunctionRestore(states:Array,objects:Array) : void {functionStates=states || [];functionObjects=objects || [];restoredFunctions=[];}
      public function restoreFunction(index:int) : Function
      {
         if(restoredFunctions[index])return restoredFunctions[index];var state:Object=functionStates[index];if(!state)throw new Error("Missing callback descriptor");
         var refs:RollbackCombatReferences=this,resolve:Function=function():Object{return refs.functionOwner(state.owner);};
         if(state.code){var fn:Function=functionObjects[index],entry:Object=RollbackCallable.info(fn);if(!entry)throw new Error("Missing closure object");entry.ownerRef=state.owner;restoredFunctions[index]=fn;RollbackCallable.restore(fn,resolve);RollbackCallable.restoreActivation(entry.activation,RollbackValues.unpack(state.activation));return fn;}
         var owner:Object=resolve();fn=owner[state.method] as Function;if(!fn)throw new Error("Missing callback method "+state.method);functionLocations[fn]=state;restoredFunctions[index]=fn;return fn;
      }
      public function functions(vector:Vector.<Function>) : Array {if(!vector)return null;var rows:Array=[];for each(var fn:Function in vector)rows.push(functionRef(fn));return rows;}
      public function restoreFunctions(rows:Array) : Vector.<Function> {if(rows==null)return null;var v:Vector.<Function>=new Vector.<Function>();for each(var index:int in rows)v.push(restoreFunction(index));return v;}
      public var required:Object={};
      public var auxiliary:Object={},auxRequired:Object={};
      private var auxIds:Dictionary=new Dictionary(true);
      public function resetAuxiliary() : void {auxiliary={};auxIds=new Dictionary(true);}
      public function registerAuxiliary(id:String,value:BlackBackView) : void {auxiliary[id]=value;auxIds[value]=id;}
      private static const HIT_FIELDS:Array=["id","power","powerAdd","powerRate","hitType","isBreakDef","isCounterDef","isHurtBreak",
         "hitx","hitxDef","hity","hurtTime","hurtType","slowDown","holdTime","checkDirect","focusTarget","isWeak","lastDamage"];
      public function entityId(entity:IGameSprite) : String
      {
         if(!entity)return null;
         var id:String=entity is Bullet?Bullet(entity).rollbackId:(entity as BaseGameSprite).id;
         if(!id || entities[id]!==entity)throw new Error("Unregistered combat entity");required[id]=true;return id;
      }
      public function entity(id:String) : IGameSprite
      {
         if(id==null)return null;
         if(!entities[id])throw new Error("Missing combat entity "+id);
         return entities[id] as IGameSprite;
      }
      public function team(id:int) : TeamVO
      { if(!teams[id])throw new Error("Missing combat team "+id);return teams[id] as TeamVO; }
      public function binding(value:Object) : Object
      {
         var template:Object=templateBinding(value);if(template)return template;
         if(mapObject && value===mapObject)return {kind:"map"};
         if(stageCamera && value===stageCamera)return {kind:"stageCamera"};
         if(value is FloorVO){
            var index:int=mapObject?mapObject.rollbackFloorIndex(value as FloorVO):-1;
            if(index<0)throw new Error("Platform reference is not owned by the active map");
            return {kind:"floor",index:index};
         }
         if(mapRoot && value is DisplayObject){var mapNode:Array=mapPath(value);if(mapNode!=null)return {kind:"mapPath",path:mapNode};}
         if(interfaceRoot && value is DisplayObject){var uiPath:Array=interfacePath(value);if(uiPath!=null)return {kind:"interface",path:uiPath};}
         if(value===GameCtrl.I.gameRunData)return {kind:"gameRunData"};
         if(value===GameCtrl.I.gameRunData.p1FighterGroup)return {kind:"fighterGroup",slot:1};
         if(value===GameCtrl.I.gameRunData.p2FighterGroup)return {kind:"fighterGroup",slot:2};
         if(value is IGameSprite)return {kind:"entity",id:entityId(value as IGameSprite)};
         if(value is BlackBackView){var id:String=auxIds[value];if(!id || auxiliary[id]!==value)throw new Error("Unregistered auxiliary view");auxRequired[id]=true;return {kind:"auxiliary",id:id};}
         if(value is TeamVO)return {kind:"team",id:TeamVO(value).id};
         if(value is HitVO)return {kind:"hit",value:hit(value as HitVO)};
         var owner:IGameSprite,kind:String;
         if(value is FighterCtrler){owner=FighterCtrler(value).getSelf();kind="fighter";}
         else if(value is FighterMcCtrler){owner=FighterMcCtrler(value).rollbackOwner();kind="motion";}
         else if(value is FighterEffectCtrl){owner=FighterEffectCtrl(value).rollbackOwner();kind="effects";}
         else if(value is FighterAttackerCtrler){owner=FighterAttackerCtrler(value).getSelf();kind="attacker";}
         else if(value is AssisiterCtrler){owner=AssisiterCtrler(value).getSelf();kind="assist";}
         else if(value is FighterMC){owner=FighterMC(value).rollbackOwner();kind="timeline";}
         else if(value is FighterHitModel){owner=FighterHitModel(value).rollbackOwner();kind="hitModel";}
         else for each(var entity:IGameSprite in entities){
            if(value===entity.getDisplay()){owner=entity;kind="display";break;}
            if(entity is FighterMain){var f:FighterMain=entity as FighterMain;
               if(value===f.getMC().mc){owner=entity;kind="innerDisplay";break;}
               if(value===f.getCtrler().getVoiceCtrl()){owner=entity;kind="voice";break;}
               if(value===f.getCtrler().getMcCtrl().getAction()){owner=entity;kind="action";break;}
               if(f.getActionCtrl() is FighterAICtrl && value===FighterAICtrl(f.getActionCtrl()).rollbackLogic()){owner=entity;kind="aiLogic";break;}
               if(value===f.getCtrler().getMcCtrl().getActionCtrler()){owner=entity;kind="input";break;}
            }
         }
         return owner?{kind:kind,id:entityId(owner)}:null;
      }
      public function restoreBinding(state:Object) : Object
      {
         if(state.kind=="templatePath"){var template:DisplayObject=templates[state.id];if(!template)throw new Error("Missing captured script template "+state.id);for each(var templateIndex:int in state.path)template=DisplayObjectContainer(template).getChildAt(templateIndex);return template;}
         if(state.kind=="map")return mapObject;
         if(state.kind=="stageCamera")return stageCamera;
         if(state.kind=="floor")return mapObject.rollbackFloor(state.index);
         if(state.kind=="mapPath"){var mapNode:DisplayObject=mapRoot;for each(var mapIndex:int in state.path)mapNode=DisplayObjectContainer(mapNode).getChildAt(mapIndex);return mapNode;}
         if(state.kind=="interface"){var part:DisplayObject=interfaceRoot;for each(var child:int in state.path)part=DisplayObjectContainer(part).getChildAt(child);return part;}
         if(state.kind=="gameRunData")return GameCtrl.I.gameRunData;
         if(state.kind=="fighterGroup")return state.slot==1?GameCtrl.I.gameRunData.p1FighterGroup:GameCtrl.I.gameRunData.p2FighterGroup;
         if(state.kind=="team")return team(state.id);if(state.kind=="hit")return restoreHit(state.value);
         if(state.kind=="auxiliary"){if(!auxiliary[state.id])throw new Error("Missing auxiliary view");return auxiliary[state.id];}
         var owner:IGameSprite=entity(state.id),f:FighterMain=owner as FighterMain;
         if(state.kind=="entity")return owner;
         if(state.kind=="display")return owner.getDisplay();
         if(state.kind=="attacker")return FighterAttacker(owner).getCtrler();
         if(state.kind=="assist")return Assister(owner).getCtrler();
         if(state.kind=="effects"){
            if(f)return f.getCtrler().getEffectCtrl();if(owner is Assister)return Assister(owner).getCtrler().effect;
            if(owner is FighterAttacker)return FighterAttacker(owner).getCtrler().effect;
         }
         if(state.kind=="hitModel")return f?f.getCtrler().hitModel:Assister(owner).getCtrler().hitModel;
         if(f){
            if(state.kind=="fighter")return f.getCtrler();if(state.kind=="motion")return f.getCtrler().getMcCtrl();
            if(state.kind=="voice")return f.getCtrler().getVoiceCtrl();
            if(state.kind=="timeline")return f.getMC();if(state.kind=="innerDisplay")return f.getMC().mc;
            if(state.kind=="action")return f.getCtrler().getMcCtrl().getAction();if(state.kind=="input")return f.getCtrler().getMcCtrl().getActionCtrler();
            if(state.kind=="aiLogic")return FighterAICtrl(f.getActionCtrl()).rollbackLogic();
         }
         throw new Error("Invalid combat binding "+state.kind);
      }
      private var capturedGeometry:Object={};
      public function beginCapture() : void {hitIds=new Dictionary(true);previousHits=capturedHits;capturedHits=[];functionIds=new Dictionary(true);capturedFunctions=[];functionObjects=[];required={};auxRequired={};requiredTemplates={};capturedGeometry={};resetRectangles();}
      public function resetRectangles() : void
      {
         rectangleIds=new Dictionary(true);rectangles={};
         if(stageCamera){
            registerRectangle("camera/tween",stageCamera.getScreenRect(true));
            registerRectangle("camera/target",stageCamera.getScreenRect(false));
         }
      }
      public function registerRectangle(id:String,rect:Rectangle) : void {rectangleIds[rect]=id;rectangles[id]=rect;}
      public function rectangleRef(rect:Rectangle) : String {return rectangleIds[rect] || null;}
      public function restoreRectangle(id:String) : Rectangle {if(!rectangles[id])throw new Error("Missing shared rectangle "+id);return rectangles[id];}
      public static function point(value:Point) : Array {return value?[value.x,value.y]:null;}
      public static function toPoint(value:Array) : Point {return value?new Point(value[0],value[1]):null;}
      public static function rectangle(value:Rectangle) : Array {return value?[value.x,value.y,value.width,value.height]:null;}
      public static function toRectangle(value:Array) : Rectangle {return value?new Rectangle(value[0],value[1],value[2],value[3]):null;}
      public function geometry(id:String,cache:Object) : Object
      {
         if(capturedGeometry.hasOwnProperty(id))return capturedGeometry[id];
         var state:Object={};
         for(var key:String in cache){registerRectangle(id+"/"+key,cache[key]);state[key]=rectangle(cache[key]);}
         capturedGeometry[id]=state;
         return state;
      }
      public function restoreGeometry(id:String,state:Object) : Object
      {var cache:Object={};for(var key:String in state){cache[key]=toRectangle(state[key]);registerRectangle(id+"/"+key,cache[key]);}return cache;}
      public function beginRestore(rows:Array) : void
      {
         restoredHits=[];for(var i:int=0;i<rows.length;i++)restoredHits.push(new HitVO());
         for(i=0;i<rows.length;i++){
            var state:Object=rows[i],value:HitVO=restoredHits[i];
            for each(var key:String in HIT_FIELDS)value[key]=RollbackValues.unpack(state[key]);
            value.owner=entity(state.owner);
            value.onHit=state.callback===null?null:restoreFunction(state.callback);
            if(state.area){
               if(state.area.reference){value.currentArea=rectangles[state.area.reference];if(!value.currentArea)throw new Error("Missing geometry reference "+state.area.reference);}
               else value.currentArea=toRectangle(RollbackValues.unpack(state.area.value));
            }
         }
      }
      public function hit(value:HitVO) : Object
      {
         if(!value)return null;
         var reference:Object=hitIds[value];
         if(reference)return reference;
         var index:int=capturedHits.length;
         // The index is resolved against the owning snapshot's hit table.
         // A reference carries no HitVO or other mutable state.
         reference=index<SHARED_HIT_INDEX_LIMIT?sharedHitReferences[index]:null;
         if(reference)sharedHitIndices++;
         else{
            reference={hit:index};
            if(index<SHARED_HIT_INDEX_LIMIT)sharedHitReferences[index]=reference;
         }
         hitIds[value]=reference;capturedHits.push(null);
         var owner:String=entityId(value.owner),previous:Object=previousHits[index];
         // Static rows can share an immutable value object across captures. Geometry
         // and callback references are resolved afresh against the current snapshot.
         if(!value.currentArea && value.onHit==null && previous && previous.area==null &&
            previous.callback==null && previous.owner===owner && sameHitFields(previous,value)){
            capturedHits[index]=previous;reusedHitRows++;return reference;
         }
         var state:Object={owner:owner,area:null};
         if(value.currentArea){
            var area:Rectangle=value.currentArea,areaId:String=rectangleIds[area];
            if(areaId){state.area={reference:areaId};required[areaId.split("/")[0]]=true;}
            else state.area={value:RollbackValues.packNumbers(rectangle(area))};
         }
         for each(var key:String in HIT_FIELDS)state[key]=RollbackValues.pack(value[key]);
         state.callback=value.onHit==null?null:functionRef(value.onHit);
         capturedHits[index]=state;newHitRows++;
         return reference;
      }
      private static function sameHitFields(saved:Object,value:HitVO) : Boolean
      {
         // Match HIT_FIELDS using typed reads on the live hit. Number encodings
         // for exceptional values remain on the packing path.
         return value.id===saved.id && value.hitType===saved.hitType && value.hurtType===saved.hurtType &&
            value.isBreakDef===saved.isBreakDef && value.isCounterDef===saved.isCounterDef &&
            value.isHurtBreak===saved.isHurtBreak && value.checkDirect===saved.checkDirect &&
            value.focusTarget===saved.focusTarget && value.isWeak===saved.isWeak &&
            sameHitNumber(value.power,saved.power) && sameHitNumber(value.powerAdd,saved.powerAdd) &&
            sameHitNumber(value.powerRate,saved.powerRate) && sameHitNumber(value.hitx,saved.hitx) &&
            sameHitNumber(value.hitxDef,saved.hitxDef) && sameHitNumber(value.hity,saved.hity) &&
            sameHitNumber(value.hurtTime,saved.hurtTime) && sameHitNumber(value.slowDown,saved.slowDown) &&
            sameHitNumber(value.holdTime,saved.holdTime) && sameHitNumber(value.lastDamage,saved.lastDamage);
      }
      private static function sameHitNumber(live:Number,saved:*) : Boolean
      {return live===saved && (live!=0 || 1/live==1/Number(saved));}
      public function restoreHit(state:Object) : HitVO
      {
         if(state==null)return null;
         if(state.hit<0 || state.hit>=restoredHits.length)throw new Error("Missing hit object identity");
         return restoredHits[state.hit];
      }
   }
}
