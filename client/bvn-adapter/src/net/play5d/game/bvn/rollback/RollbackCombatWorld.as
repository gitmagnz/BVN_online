package net.play5d.game.bvn.rollback
{
   import flash.display.*;
   import flash.geom.*;
   import flash.utils.getQualifiedClassName;
   import flash.utils.Dictionary;
   import flash.utils.describeType;
   import flash.utils.getTimer;
   import flash.events.Event;
   import net.play5d.game.bvn.views.effects.BlackBackView;
   import net.play5d.game.bvn.GameConfig;
   import net.play5d.game.bvn.MainGame;
   import net.play5d.game.bvn.ctrl.GameLogic;
   import net.play5d.game.bvn.ctrl.game_ctrls.GameCtrl;
   import net.play5d.game.bvn.ctrl.game_ctrls.GameMainLogicCtrler;
   import net.play5d.game.bvn.ctrl.game_ctrls.GameEndCtrl;
   import net.play5d.game.bvn.ctrl.game_ctrls.BaseFighterEventCtrl;
   import net.play5d.game.bvn.ctrl.game_ctrls.FighterEventCtrl;
   import net.play5d.game.bvn.data.*;
   import net.play5d.game.bvn.fighter.*;
   import net.play5d.game.bvn.fighter.ctrler.FighterKeyCtrl;
   import net.play5d.game.bvn.fighter.ctrler.FighterMcCtrler;
   import net.play5d.game.bvn.fighter.events.FighterEvent;
   import net.play5d.game.bvn.fighter.events.FighterEventDispatcher;
   import net.play5d.game.bvn.fighter.models.HitVO;
   import net.play5d.game.bvn.interfaces.BaseGameSprite;
   import net.play5d.game.bvn.input.GameInputer;
   import net.play5d.game.bvn.interfaces.IGameSprite;
   import net.play5d.game.bvn.map.MapMain;
   import net.play5d.game.bvn.stage.GameStage;
   import net.play5d.game.bvn.ui.GameUI;
   import net.play5d.game.bvn.utils.MCUtils;

   // Original versus physics, body collision and hit processing, driven only by recorded logic inputs.
   public final class RollbackCombatWorld implements IRollbackSimulation
   {
      private var frame:int=0,animateClock:int=0,freezeFrames:int=0,slowFrames:int=0;
      private var slowRate:Number=1;
      public function get currentSlowRate() : Number {return slowRate;}
      public function get currentFreezeFrames() : int {return freezeFrames;}
      private var fighters:Array=[],controls:Array=[],art:Array=[];
      private var map:MapMain,stage:GameStage,logic:GameMainLogicCtrler,teams:TeamMap=new TeamMap();
      private var refs:RollbackCombatReferences=new RollbackCombatReferences();
      private var effects:RollbackEffectJournal=new RollbackEffectJournal("combat");
      private var previousInput:Object,previousMode:int,previousSpeed:Number;
      private var previousConfig:ConfigVO;
      private var display:Sprite=new Sprite(),parent:Sprite;
      private var mapPixels:Array=[],mapSky:Sprite=new Sprite(),mapBack:Sprite=new Sprite(),mapFront:Sprite=new Sprite();
      private var mapDrawings:Array=[],mapViews:Array=[];
      private var shadowTargets:Dictionary=new Dictionary(true);
      private var shadowPose:Object={};
      public var projectedCamera:Object;
      public var effectPoseCount:int=0;
      private var nextTemplate:int=1;
      private var blackTemplate:BlackBackView;
      private var options:Object;
      private var spawned:Object={},entityViews:Object={},nextEntity:int=1;
      private var retainedEntityProjections:int;
      private var reachabilityFresh:Boolean=false;
      private var events:BaseFighterEventCtrl=new BaseFighterEventCtrl();
      private var solo:Array=[];
      private var soloLogic:Object={},pauses:Array=[];
      private var end:GameEndCtrl;
      private var presentation:RollbackCombatPresentation;
      private var interfaceLayer:RollbackGameUI,interfaceArt:RollbackArt,previousUI:GameUI;
      private var backdropArt:RollbackArt=new RollbackArt("interface");
      private var overlayArt:RollbackArt=new RollbackArt("interface");
      private var ginSwordArt:Array=[];
      private static const STAGE_CLIP_RESOURCES:Object={Tsukuyomi:"itachi",BlackSlash:"kimimaro_goninshu"};
      private var backdropPlaying:Object={};
      private var auxiliary:Object={},auxOwners:Object={},nextAux:int=1,callbackOrder:int=0,mapVisible:Boolean=true;
      public var completedFrame:int=-1;
      public var phase:String="playing";
      public var winner:int=0;
      public var endReason:String="";
      public var initializing:Boolean=true;
      private var initialAudio:Array=[];
      public function timelineSound(data:Object) : void {if(initializing)initialAudio.push(RollbackState.copy(data));else RollbackContext.visual("timeline.sound",data);}
      private var rng:uint=1;
      private var effectPoseTargets:Object;
      private var initialFrozenEffects:Array;
      private var previousShineFps:int;
      private var roundStartFrame:int=0;
      private var entityResources:Object={};
      public function nextRandom() : Number {rng^=rng<<13;rng^=rng>>>17;rng^=rng<<5;return Number(rng)/4294967296;}
      public function resourceKey(entity:IGameSprite) : String {return entityResources[refs.entityId(entity)] || "byakuya";}
      public var committedVisuals:Array=[];
      public var visualRecords:Object={};
      public var onConfirmedDamage:Function;
      public function RollbackCombatWorld(cls:Class,mapClip:Sprite,view:Sprite,configuration:Object=null)
      {
         if(RollbackContext.combat || GameCtrl.I.gameState)throw new Error("A combat simulation is already active");
         RollbackContext.resetScriptBudget();options=configuration || {};rng=options.seed || 1;parent=view;parent.addChild(display);
         MainGame.initializeRollbackRuntime(view);
         tracePoint("world.begin");
         previousInput=GameInputer.captureRollbackInput();previousMode=GameMode.currentMode;previousSpeed=GameConfig.SPEED_PLUS;
         previousConfig=GameData.I.config;GameData.I.config=new ConfigVO();GameData.I.config.soundVolume=previousConfig.soundVolume;
         GameData.I.config.isBankai=true;GameData.I.config.keyInputMode=0;GameData.I.config.fighterHP=options.hpScale===undefined?2:options.hpScale;
         GameData.I.config.isStandardLimit=options.competitive!==false;
         GameData.I.config.isSlowDown=options.slowMotion!==false;
         GameData.I.config.isGodLevel=options.allowGod===true;
         GameMode.currentMode=options.matchMode=="3v3"?GameMode.TEAM_VS_PEOPLE:GameMode.SINGLE_VS_PEOPLE;GameInputer.beginRollbackInput(60,!options.legacyInputTrace);GameInputer.enabled=true;
         map=new MapMain(mapClip);map.data=new MapVO();map.data.id=options.mapId || "gense";map.initlize();
         stage=new GameStage();stage.initializeRollbackMap(map);refs.mapRoot=mapClip as MovieClip;refs.mapObject=map;refs.ginLayer=stage.playerLayer;refs.stageCamera=stage.camera;
         for each(var layer:Object in [map.bgLayer,map.mapLayer,map.frontLayer,map.frontFixLayer])if(layer.enabled && layer.view is MovieClip)mapViews.push(layer.view);
         previousUI=GameUI.I;interfaceLayer=new RollbackGameUI();stage.gameUI=interfaceLayer;refs.interfaceRoot=interfaceLayer.surface.root;stage.addChild(refs.interfaceRoot);
         interfaceArt=new RollbackArt("interface");parent.addChild(interfaceArt);
         // Original Bankai scripts read the class of the intro backdrop at stage index zero.
         blackTemplate=new BlackBackView();blackTemplate.visible=false;stage.addChildAt(blackTemplate,0);
         // Map timelines and interactions are simulation state; projected layers are refreshed after replay.
         parent.addChildAt(mapSky,parent.getChildIndex(display));captureMapLayer(map.bgLayer,mapSky);
         parent.addChildAt(backdropArt,parent.getChildIndex(display));
         parent.addChildAt(overlayArt,parent.getChildIndex(interfaceArt));
         display.addChild(mapBack);captureMapLayer(map.mapLayer,mapBack);
         captureMapLayer(map.frontFixLayer,mapFront);captureMapLayer(map.frontLayer,mapFront);display.addChild(mapFront);
         for(var i:int=0;i<2;i++){
            var team:TeamVO=new TeamVO(i+1,"P"+(i+1));teams.add(team);refs.teams[team.id]=team;
         }
         logic=new GameMainLogicCtrler();logic.initlize(stage,teams);GameCtrl.I.beginRollbackCombat(stage,teams,logic);
         GameLogic.initGameLogic(map,stage.camera);GameLogic.restoreRollbackState({floors:{},hits:{}},refs);
         EffectModel.I.initlize(false);RollbackContext.combat=this;events.initialize();
         if(options.assistIds && options.assistIds.indexOf("toushirou")>=0)
         {
            previousShineFps=GameConfig.FPS_SHINE_EFFECT;
            GameConfig.FPS_SHINE_EFFECT=15;
            initialFrozenEffects=RollbackFrozenPose.captureEffects();
         }
         tracePoint("world.logic");
         FighterEventDispatcher.addEventListener("HIT_TARGET",onHit);FighterEventDispatcher.addEventListener("HURT_RESUME",onResume);FighterEventDispatcher.addEventListener("IDLE",onResume);
         FighterEventDispatcher.addEventListener("DO_SPECIAL",FighterEventCtrl.activateRollbackAssister);
         try{
            for(i=0;i<2;i++){
               var initialId:String=options.fighterIds?options.fighterIds[i]:"byakuya",initialResource:String=initialId.indexOf("byakuya")==0?"byakuya":RollbackRoster.resource(initialId);
               var initialFactory:Class=options.fighterClasses?options.fighterClasses[i] as Class:cls,initialClip:MovieClip=new initialFactory() as MovieClip,initialFighter:FighterMain=new FighterMain(initialClip);
               initialFighter.id="byakuya-"+i;initialFighter.data=initialId.indexOf("byakuya")==0?RollbackFixtureConfig.byakuya(initialId):RollbackRoster.fighter(initialId);
               var initialCarry:Object=options.carry?options.carry[i]:null;if(initialCarry && initialCarry.form)initialFighter.data.startFrame=int(initialCarry.form)-1;
               initialFighter.team=refs.team(i+1);refs.entities[initialFighter.id]=initialFighter;fighters.push(initialFighter);entityResources[initialFighter.id]=initialResource;
               RollbackContext.registerResource(initialClip,initialResource);RollbackContext.registerGuardedFighter(initialClip);
               GameCtrl.I.addGameSprite(i+1,initialFighter);
            }
            GameCtrl.I.gameRunData.p1FighterGroup.currentFighter=fighters[0];GameCtrl.I.gameRunData.p2FighterGroup.currentFighter=fighters[1];
            for each(initialFighter in fighters)initialFighter.initlize(false,true);
            tracePoint("world.fighters");
            if(options.assistClass || options.assistClasses){
               for(i=0;i<2;i++){
                  var aid:String=options.assistIds?options.assistIds[i]:"kon",ar:String=aid=="kon"?"kon":RollbackRoster.resource(aid,true);
                  var af:Class=options.assistClasses?options.assistClasses[i] as Class:options.assistClass as Class;
                  var helper:Assister=new Assister(new af() as MovieClip,fighters[i]);helper.id="assist-"+(i+1);
                  entityResources[helper.id]=ar;RollbackContext.registerResource(helper.mc,ar);
                  helper.data=aid=="kon"?RollbackFixtureConfig.assist():RollbackRoster.fighter(aid,true);helper.team=refs.team(i+1);refs.entities[helper.id]=helper;spawned[helper.id]=helper;
                  helper.setRollbackRetired();
                  if(i==0)GameCtrl.I.gameRunData.p1FighterGroup.currentAssister=helper;else GameCtrl.I.gameRunData.p2FighterGroup.currentAssister=helper;
                  if(options.initialFzQi!==undefined)FighterMain(fighters[i]).fzqi=options.initialFzQi;
               }
            }
            for(i=0;i<2;i++){
               var selectedId:String=options.fighterIds?options.fighterIds[i]:"byakuya",resource:String=selectedId.indexOf("byakuya")==0?"byakuya":RollbackRoster.resource(selectedId);
               var fighter:FighterMain=fighters[i] as FighterMain,mc:MovieClip=fighter.mc;
               var carried:Object=options.carry?options.carry[i]:null;
               RollbackTimelineDriver.runFrame(mc);
               GameLogic.resetFighterHP(fighter);
               var input:FighterKeyCtrl=new FighterKeyCtrl();input.inputType=i==0?"P1":"P2";fighter.setActionCtrl(input);controls.push(input);
               var spawn:Point=i==0?map.p1pos:map.p2pos;
               fighter.x=spawn?spawn.x:map.left+300+i*300;fighter.y=spawn?spawn.y:map.playerBottom;
               if(options.closeStart){fighter.x=(map.left+map.right)/2-30+i*60;fighter.y=map.playerBottom;}
               if(options.cornerStart){fighter.x=map.right-55+i*(options.throwStart?8:29);fighter.y=map.playerBottom;}
               fighter.direct=i==0?1:-1;
               if(options.initialQi!==undefined)fighter.qi=options.initialQi;
               if(carried){if(carried.hp!==undefined)fighter.hp=carried.hp;if(carried.qi!==undefined)fighter.qi=carried.qi;if(carried.fzqi!==undefined)fighter.fzqi=carried.fzqi;}
               var projected:RollbackArt=new RollbackArt(resource);display.addChild(projected);art.push(projected);
            }
            GameCtrl.I.gameRunData.p1FighterGroup.currentFighter=fighters[0];GameCtrl.I.gameRunData.p2FighterGroup.currentFighter=fighters[1];
            tracePoint("world.fighter-scripts");for each(var initializedHelper:IGameSprite in spawned)if(initializedHelper is Assister)RollbackTimelineDriver.runFrame(initializedHelper.getDisplay() as MovieClip);tracePoint("world.helper-scripts");
            GameCtrl.I.gameRunData.round=options.round || 1;GameCtrl.I.gameRunData.p1Wins=options.p1Wins || 0;GameCtrl.I.gameRunData.p2Wins=options.p2Wins || 0;
            if(options.roundTime!==undefined){GameCtrl.I.gameRunData.gameTimeMax=options.roundTime;GameCtrl.I.gameRunData.gameTime=options.roundTime;}
            for(i=0;i<2;i++)FighterMain(fighters[i]).targetTeams=teams.getOtherTeams(i+1);
            stage.updateCameraFocus([fighters[0].getDisplay(),fighters[1].getDisplay()]);
            if(options.effectBank)presentation=new RollbackCombatPresentation(options.effectBank,display);
            if(refs.mapRoot){RollbackContext.registerResource(refs.mapRoot,"map_"+map.data.id);RollbackTimelineDriver.runFrame(refs.mapRoot);}
            for each(var mapView:MovieClip in mapViews)RollbackTimelineDriver.runFrame(mapView);
            for each(var mapNode:MovieClip in resourceClips())if(isMapClip(mapNode))for each(var mapEvent:Object in RollbackResourceEvents.capture(mapNode))if(mapEvent.type==Event.ADDED_TO_STAGE)RollbackResourceEvents.invoke(mapNode,mapEvent);
            initializing=false;renderPresentation();
            tracePoint("world.ready");
         }catch(error:Error){dispose();throw error;}
      }
      public function getFrame() : int {return frame;}
      private function tracePoint(value:String) : void {if(options && options.trace!=null)options.trace(value);}
      public function beginNextRound(configuration:Object) : void
      {
         if(phase!="round-complete")throw new Error("Previous round is still active");
         var previousWinner:int=winner,replaced:Array=[],previousActors:Array=fighters.concat();options=configuration;RollbackContext.resetScriptBudget();initializing=true;
         clearTargetBitmaps(true);
         retireRoundCombatEntities();
         if(initialFrozenEffects)RollbackFrozenPose.restoreEffects(initialFrozenEffects);
         for(var i:int=0;i<2;i++)if(options.matchMode=="3v3" && previousWinner!=i+1){
            var old:FighterMain=fighters[i];retire(old);spawned[old.id]=old;
            var id:String=options.fighterIds[i],resource:String=RollbackRoster.resource(id),factory:Class=options.fighterClasses[i] as Class;
            var fighter:FighterMain=new FighterMain(new factory() as MovieClip);fighter.id="fighter-"+(i+1)+"-"+nextEntity++;fighter.data=RollbackRoster.fighter(id);fighter.team=refs.team(i+1);
            fighters[i]=fighter;refs.entities[fighter.id]=fighter;entityResources[fighter.id]=resource;RollbackContext.registerResource(fighter.mc,resource);RollbackContext.registerGuardedFighter(fighter.mc);GameCtrl.I.addGameSprite(i+1,fighter);replaced.push(i);
         }
         GameCtrl.I.gameRunData.p1FighterGroup.currentFighter=fighters[0];GameCtrl.I.gameRunData.p2FighterGroup.currentFighter=fighters[1];
         for each(var slot:int in replaced)FighterMain(fighters[slot]).initlize(false,true);
         for each(slot in replaced){fighter=fighters[slot];var helper:Assister=refs.entity("assist-"+(slot+1)) as Assister;helper.setOwner(fighter);old=previousActors[slot] as FighterMain;
            if(old)old.doInheritFunc(fighter);RollbackTimelineDriver.runFrame(fighter.mc);var input:FighterKeyCtrl=new FighterKeyCtrl();input.inputType=slot==0?"P1":"P2";fighter.setActionCtrl(input);controls[slot]=input;
            RollbackArt(art[slot]).releaseNative();display.removeChild(art[slot]);var projection:RollbackArt=new RollbackArt(resourceKey(fighter));display.addChild(projection);art[slot]=projection;
         }
         for(i=0;i<2;i++){
            fighter=fighters[i];var carry:Object=options.carry?options.carry[i]:null;
            GameLogic.resetFighterHP(fighter);if(carry && carry.hp!==undefined)fighter.hp=carry.hp;if(carry && carry.qi!==undefined)fighter.qi=carry.qi;
            fighter.fzqi=100;fighter.x=i==0?map.p1pos.x:map.p2pos.x;fighter.y=i==0?map.p1pos.y:map.p2pos.y;fighter.direct=i==0?1:-1;
            if(options.closeStart){fighter.x=(map.left+map.right)/2-30+i*60;fighter.y=map.playerBottom;}
            fighter.idle();fighter.isAllowBeHit=true;fighter.isAllowLoseHP=true;fighter.updatePosition();helper=refs.entity("assist-"+(i+1)) as Assister;helper.setOwner(fighter);helper.getCtrler().enabled=true;helper.getCtrler().useFzqi=true;
         }
         GameCtrl.I.restartRollbackRound(options.round,[options.p1Wins,options.p2Wins],options.roundTime);GameLogic.restoreRollbackState({floors:{},hits:{}},refs);
         stage.camera.offsetX=stage.camera.offsetY=0;
         stage.updateCameraFocus([fighters[0].getDisplay(),fighters[1].getDisplay()]);
         phase="playing";winner=0;endReason="";completedFrame=-1;end=null;freezeFrames=0;setSlow(1,0);solo=[];soloLogic={};pauses=[];roundStartFrame=frame;initializing=false;renderPresentation();
      }
      private function retireRoundCombatEntities() : void
      {
         // Only the fighters and map-owned objects have a lifecycle across the round reset.
         for each(var entity:IGameSprite in stage.getGameSprites().concat())
         {
            if(fighters.indexOf(entity)>=0 || resourceKey(entity).indexOf("map_")==0) continue;
            if(entity is Assister)
            {
               Assister(entity).getCtrler().finish(false);
               if(entity.getActive()) retire(entity);
            }
            else if(entity is Bullet || entity is FighterAttacker || entity is FighterMain)
            {
               retire(entity);
            }
         }
      }
      private function clearTargetBitmaps(restoreTarget:Boolean) : void
      {
         for each(var fighter:FighterMain in fighters){
            var resource:String=entityResources[fighter.id];
            if(resource=="kenpachi")RollbackFrozenPose.clear(fighter,restoreTarget);
            if(resource=="rukia" || resource=="tobi")RollbackDynamicArtwork.clearCurtain(fighter.getMC().mc);
            if(resource=="gin")RollbackGinEffects.clear(fighter.getMC().mc,restoreTarget);
         }
         for(var id:String in spawned)
            if(entityResources[id]=="kenpachi" || entityResources[id]=="fz_toushirou")
               RollbackFrozenPose.clear(spawned[id],restoreTarget);
      }
      private function captureMapLayer(source:DisplayObject,target:Sprite) : void
      {
         if(!source || !Object(source).enabled)return;var rect:Rectangle=source.getBounds(source);
         if(rect.width<=0 || rect.height<=0)return;var pixels:BitmapData=new BitmapData(Math.ceil(rect.width),Math.ceil(rect.height),true,0);
         var matrix:Matrix=new Matrix(1,0,0,1,-rect.x,-rect.y);pixels.draw(source,matrix);mapPixels.push(pixels);
         var image:Sprite=new Sprite(),bitmap:Bitmap=new Bitmap(pixels);image.addChild(bitmap);
         image.x=rect.x+source.x;image.y=rect.y+source.y;target.addChild(image);
         mapDrawings.push({source:source,pixels:pixels,matrix:matrix,image:image});
      }
      private function isMapClip(node:DisplayObject) : Boolean {while(node && node!==refs.mapRoot)node=node.parent;return node!=null && node===refs.mapRoot;}
      private function animateMap() : void
      {
         RollbackContext.effectOwner="map_"+map.data.id;
         for each(var clip:MovieClip in mapViews){if(clip.totalFrames>1 && clip.currentFrameLabel!="stop"){if(clip.currentFrame==clip.totalFrames)RollbackTimelineDriver.go(clip,1);else RollbackTimelineDriver.next(clip);}MCUtils.renderAllChildren(clip,true);}
      }
      private function stageBackdrops() : Array
      {
         var list:Array=[];
         for(var i:int=0;i<stage.numChildren;i++){
            var clip:MovieClip=stage.getChildAt(i) as MovieClip;
            if(clip && STAGE_CLIP_RESOURCES[getQualifiedClassName(clip)])list.push(clip);
         }
         return list;
      }
      private function stepBackdrops() : void
      {
         var nextPlayback:Object={};
         for each(var clip:MovieClip in stageBackdrops()){
            var kind:String=getQualifiedClassName(clip);
            var id:String=refs.registeredTemplate(clip);
            if(!id){
               id="template-"+nextTemplate++;RollbackContext.registerResource(clip,STAGE_CLIP_RESOURCES[kind]);refs.registerTemplate(id,clip);
            }
            if(kind=="BlackSlash"){RollbackTimelineDriver.runFrame(clip);continue;}
            // Treat native play() as a request. Only the fixed simulation clock advances the clip.
            var playing:Boolean=clip.isPlaying || backdropPlaying[id];clip.stop();
            if(frame%2==0){
               if(playing){
                  RollbackTimelineDriver.next(clip);
                  playing=clip.currentFrame!=17;
               }
               MCUtils.renderAllChildren(clip,true);
            }
            if(clip.parent)nextPlayback[id]=playing;
         }
         backdropPlaying=nextPlayback;
      }
      public function distanceOpponent(fighter:FighterMain) : FighterMain
      {
         if(fighters.length!=2)return null;
         if(fighter===fighters[0])return fighters[1] as FighterMain;
         if(fighter===fighters[1])return fighters[0] as FighterMain;
         return null;
      }
      private function arenaCamera(offset:Point=null) : Object
      {
         return RollbackArenaCamera.measure(fighters[0].x,fighters[1].x,map.left,map.right,offset?offset.x:0,
            fighters[0].y,fighters[1].y,map.playerBottom,offset?offset.y:0);
      }
      private function arenaBounds(camera:Object) : Rectangle
      {
         return new Rectangle(-camera.x/camera.scale-48,-camera.y/camera.scale-24,800/camera.scale+96,600/camera.scale+48);
      }
      public function entityKey(entity:IGameSprite) : String {return refs.entityId(entity);}
      public function displayEntityKey(node:DisplayObject) : String
      {for each(var entity:IGameSprite in refs.entities){var part:DisplayObject=node;while(part && part!==entity.getDisplay())part=part.parent;if(part){var id:String=refs.entityId(entity);shadowTargets[node]=id;return id;}}if(shadowTargets[node])return shadowTargets[node];throw new Error("Shadow display is outside the simulation entity graph");}
      public function nextCallbackOrder() : int {return callbackOrder++;}
      private function resourceRoots(includeRetired:Boolean) : Array
      {
         var roots:Array=[];
         if(includeRetired){
            for each(var retained:IGameSprite in refs.entities)roots.push(retained.getDisplay());
         }else{
            for each(var entity:IGameSprite in stage.getGameSprites())roots.push(entity.getDisplay());
         }
         if(options.fighterIds && options.fighterIds.indexOf("gin")>=0)
            for each(var sword:MovieClip in ginSwords())if(sword)roots.push(sword);
         if(refs.interfaceRoot)roots.push(refs.interfaceRoot);
         if(refs.mapRoot)roots.push(refs.mapRoot);
         return roots;
      }
      private function resourceClips(includeRetired:Boolean=false) : Array
      {
         var rows:Array=[];
         var visit:Function=function(node:DisplayObject):void{
            if(Object(node).hasOwnProperty("$rollbackTemplate") && Object(node)["$rollbackTemplate"])return;
            if(node is MovieClip)rows.push(node);
            if(node is DisplayObjectContainer){var c:DisplayObjectContainer=node as DisplayObjectContainer;for(var i:int=0;i<c.numChildren;i++)visit(c.getChildAt(i));}
         };
         for each(var root:DisplayObject in resourceRoots(includeRetired))visit(root);
         return rows;
      }
      public function bindBefore(listener:Function,remove:Boolean) : void
      {bindResourceCallback("before",listener,remove);}
      public function bindResourceCallback(type:String,listener:Function,remove:Boolean,priority:int=0,capture:Boolean=false) : void
      {
         if(listener==null)return;
         var entry:Object=RollbackCallable.info(listener);if(entry && entry.owner is MovieClip && RollbackResourceEvents.bindLogic(entry.owner,type,listener,remove,priority,capture))return;
         for each(var clip:MovieClip in resourceClips(true))if(RollbackResourceEvents.bindLogic(clip,type,listener,remove,priority,capture))return;
         if(!remove)throw new Error("Unowned or anonymous simulation callback");
      }
      private function dispatchCallbacks(type:String) : void
      {
         if(!RollbackResourceEvents.hasType(type))return;
         var jobs:Array=RollbackResourceEvents.jobsIn(type,resourceRoots(type.indexOf("game.")==0));
         jobs.sort(function(a:Object,b:Object):int{return a.row.priority==b.row.priority?a.row.order-b.row.order:b.row.priority-a.row.priority;});
         for each(var job:Object in jobs){
            if(isMapClip(job.clip))RollbackContext.effectOwner="map_"+map.data.id;
            for each(var entity:IGameSprite in stage.getGameSprites()){
               var node:DisplayObject=job.clip;while(node && node!==entity.getDisplay())node=node.parent;
               if(node){RollbackContext.effectOwner=refs.entityId(entity);break;}
            }
            RollbackResourceEvents.invoke(job.clip,job.row);
         }
      }
      public function registerAuxiliary(view:BlackBackView) : void
      {
         var owner:String=RollbackContext.effectOwner,f:FighterMain=refs.entity(owner) as FighterMain;
         if(!f)throw new Error("Auxiliary view owner must be a fighter");var id:String="view-"+nextAux++;
         auxiliary[id]=view;auxOwners[id]={owner:owner,kind:getQualifiedClassName(f.getMC().mc)};refs.registerAuxiliary(id,view);
      }
      public function setMapVisible(value:Boolean) : void {mapVisible=value;RollbackContext.visual("map.visible",{visible:value});}
      private function cleanAuxiliary() : void
      {
         for(var id:String in auxiliary)if(auxiliary[id].parent===stage){
            var f:FighterMain=refs.entity(auxOwners[id].owner) as FighterMain;
            if(getQualifiedClassName(f.getMC().mc)!=auxOwners[id].kind){auxiliary[id].fadOut();map.setVisible(true);}}
      }
      private function onHit(event:FighterEvent) : void
      {var target:BaseGameSprite=event.params.target as BaseGameSprite;if(target)GameLogic.addHits(event.fighter.team.id,target.id,event.fighter.team.id);}
      private function onResume(event:FighterEvent) : void
      {GameLogic.clearHitsByTargetId(event.fighter.id);}
      public function cloneTemplate(source:MovieClip) : MovieClip
      {
         var cls:Class=Object(source).constructor as Class;if(cls===MovieClip)throw new Error("A detached timeline needs its own symbol class");
         var resource:String=RollbackContext.templateResource(source) || spawningResource();
         RollbackContext.registerResource(source,resource);
         if(source.parent && !RollbackTimelineDriver.isDetachedTemplate(source))
            invalidateDetachedHitArea(source.parent,source.name);
         var sourceClass:String=getQualifiedClassName(source);
         // A symbol can register itself and keep using its new controller in the same script.
         if(RollbackTimelineDriver.isExecuting(source))return source;
         // These scripts have already created or moved the clip to a temporary
         // parent for the handoff. The temporary parent needs no placeholder.
         if(resource=="yoruichi" && source.name=="raijinFx" && sourceClass=="TempFx")return source;
         if(resource=="pain" && (sourceClass=="csd" || sourceClass=="egd" || sourceClass=="dyd1" || sourceClass=="xld0" ||
            sourceClass=="dn" || sourceClass=="通灵鸟_空中必杀" || source.name=="阎王"))return source;
         var clone:MovieClip=new cls() as MovieClip;clone.name=source.name;
         if(source.transform.matrix3D)clone.transform.matrix3D=source.transform.matrix3D.clone();
         else if(source.transform.matrix)clone.transform.matrix=source.transform.matrix.clone();
         clone.transform.colorTransform=source.transform.colorTransform;
         clone.blendMode=source.blendMode;
         RollbackContext.registerResource(clone,resource);clone.gotoAndStop(source.currentFrame);RollbackTimelineDriver.inheritFrame(source,clone);if(!RollbackTimelineDriver.isDetachedTemplate(source))refs.registerTemplate("template-"+nextTemplate++,source);
         // These authored parameters are set before fire/addAttacker initializes the new timeline.
         for each(var field:String in ["pos","target_attacker","anotherBunshin","target_name"]){
            if(!(field in source))continue;
            var value:*=Object(source)[field];
            Object(clone)[field]=value is Point?Point(value).clone():value;
         }
         var holder:Object=source.parent,names:Object={};if(holder){for each(var slot:XML in describeType(holder).variable)names[String(slot.@name)]=true;for(var key:String in holder)names[key]=true;for(key in names)if(holder[key]===source)holder[key]=clone;}
         if(RollbackDynamicArtwork.isCopiedTarget(source) && source.numChildren==1 && source.getChildAt(0) is Bitmap)
            clone.addChild(source.getChildAt(0));
         source.visible=false;Object(source)["$rollbackTemplate"]=true;source.stopAllMovieClips();return clone;
      }
      private function invalidateDetachedHitArea(holder:DisplayObjectContainer, name:String) : void
      {
         for each(var entity:IGameSprite in stage.getGameSprites())
         {
            if(entity is FighterMain)
            {
               var timeline:FighterMC=FighterMain(entity).getMC();
               if(timeline && timeline.mc===holder)
               {
                  timeline.invalidateDetachedHitArea(name);
                  return;
               }
            }
            else if(entity.getDisplay()===holder)
            {
               if(entity is Assister) Assister(entity).invalidateDetachedHitArea(name);
               else if(entity is FighterAttacker) FighterAttacker(entity).invalidateDetachedHitArea(name);
               return;
            }
         }
      }
      public function templateChild(container:DisplayObjectContainer,name:String) : MovieClip
      {for(var i:int=container.numChildren-1;i>=0;i--){var child:MovieClip=container.getChildAt(i) as MovieClip;if(child && child.name==name && !(Object(child).hasOwnProperty("$rollbackTemplate") && Object(child)["$rollbackTemplate"]))return child;}return container.getChildByName(name) as MovieClip;}
      private function spawningResource() : String
      {
         var owner:String=RollbackContext.effectOwner;
         return owner && owner.indexOf("map_")==0 ? owner : (entityResources[owner] || "byakuya");
      }
      public function registerEntity(entity:IGameSprite) : void
      {
         if(entity is FighterMain && refs.entities[BaseGameSprite(entity).id]===entity)return;
         if(entity is Assister){
            var helper:Assister=entity as Assister;
            if(refs.entities[helper.id]!==helper)throw new Error("Unregistered assist pool");helper.setRollbackActive();return;
         }
         if(!(entity is FighterAttacker) && !(entity is Bullet) && !(entity is FighterMain))throw new Error("Combat entity adapter missing: "+getQualifiedClassName(entity));
         var id:String="entity-"+nextEntity++;if(entity is Bullet)Bullet(entity).rollbackId=id;else BaseGameSprite(entity).id=id;
         refs.entities[id]=entity;spawned[id]=entity;
         entityResources[id]=RollbackContext.knownResource(entity.getDisplay()) || spawningResource();RollbackContext.registerResource(entity.getDisplay(),entityResources[id]);
         if(entity is FighterMain)RollbackContext.registerGuardedFighter(entity.getDisplay() as MovieClip);
      }
      public function initializeEntity(entity:IGameSprite) : void
      {
         var previous:String=RollbackContext.effectOwner;RollbackContext.effectOwner=refs.entityId(entity);
         try{
            if(entity is Bullet)Bullet(entity).startRollbackPresentation();
            var clip:MovieClip=entity.getDisplay() as MovieClip;
            if(!(entity is FighterMain) && !RollbackTimelineDriver.isExecuting(clip))RollbackTimelineDriver.runFrame(clip);
            var attacker:FighterAttacker=entity as FighterAttacker;
            if(attacker && attacker.name=="shadow" && entityResources[attacker.id]=="itachi"){
               var owner:FighterMain=attacker.getOwner() as FighterMain;
               if(owner && entityResources[owner.id]=="itachi")owner.getCtrler().getMcCtrl().rememberItachiReturnShadow(attacker);
            }
         }finally{RollbackContext.effectOwner=previous;}
      }
      public function runItachiReturnFrame(clip:MovieClip) : Boolean
      {
         if(clip.currentLabel!="派生归位" || RollbackContext.resourceFor(clip)!="itachi")return false;
         for each(var actor:FighterMain in fighters)
         {
            if(actor.getMC().mc!==clip)continue;
            var motion:FighterMcCtrler=actor.getCtrler().getMcCtrl();
            var anchor:Object=motion.takeItachiReturnAnchor();
            motion.isApplyG(true);
            if(anchor)
            {
               actor.x=anchor.x;actor.y=anchor.y;
               if(anchor.active)FighterAttacker(anchor.active).getCtrler().gotoAndPlay("end");
            }
            actor.getCtrler().setDirectToTarget();
            motion.setTouchFloor("派生归位2",true);
            if(options.probeItachiReturn)options.probeItachiReturn({frame:frame,actor:actor.id,anchor:anchor?anchor.id:null,
               retired:anchor && !anchor.active,x:actor.x,y:actor.y,anchorX:anchor?anchor.x:null,anchorY:anchor?anchor.y:null});
            return true;
         }
         return false;
      }
      public function getAttacker(name:String,team:int) : FighterAttacker
      {
         for each(var entity:IGameSprite in stage.getGameSprites())if(entity is FighterAttacker && FighterAttacker(entity).name==name && entity.team.id==team)return entity as FighterAttacker;
         return null;
      }
      public function retire(entity:IGameSprite) : void
      {
         var shadow:FighterAttacker=entity as FighterAttacker;
         if(shadow && shadow.name=="shadow" && entityResources[shadow.id]=="itachi")
         {
            var owner:FighterMain=shadow.getOwner() as FighterMain;
            if(owner)owner.getCtrler().getMcCtrl().retireItachiReturnShadow(shadow);
         }
         stage.removeGameSprite(entity,false);if(entity.team)entity.team.removeChild(entity);
         if(!(entity is Assister))GameLogic.retireRollbackEntity(entity);
         if(entity is Bullet)Bullet(entity).setRollbackRetired();else BaseGameSprite(entity).setRollbackRetired();
      }
      public function geometry() : Object {return map.rollbackGeometry();}
      public function probeContact(source:IGameSprite,target:IGameSprite,hit:HitVO) : void
      {
         if(!options.probeContact || !(target is FighterMain))return;
         var owner:FighterMain=source as FighterMain, victim:FighterMain=target as FighterMain;
         var attacker:FighterAttacker=source as FighterAttacker;
         var node:MovieClip=source.getDisplay() as MovieClip;
         options.probeContact({frame:frame,hit:hit.id,power:hit.power,sourceKind:getQualifiedClassName(node),
            sourceFighter:owner?owner.data.id:null,sourceAttacker:attacker?attacker.name:null,form:owner?node.currentFrame:0,
            pose:owner?owner.getMC().getCurrentLabel():null,air:owner?owner.isInAir:false,
            sourceSeat:source.team.id,targetSeat:victim.team.id,target:victim.data.id,hp:victim.hp,targetX:victim.x,targetY:victim.y});
      }
      public function status() : Object
      {
         var before:int=0,enter:int=0,aux:int=0;
         for each(var clip:MovieClip in resourceClips())for each(var callback:Object in RollbackResourceEvents.capture(clip)){if(callback.type=="before")before++;else if(callback.type==Event.ENTER_FRAME)enter++;}
         for each(var view:BlackBackView in auxiliary)if(view.parent===stage)aux++;
         var rows:Array=[];for each(var f:FighterMain in fighters){var row:Object={id:f.id,fighterId:f.data.id,hp:f.hp,maxHp:f.hpMax,qi:f.qi,energy:f.energy,
            form:f.mc.currentFrame,fzqi:f.fzqi,x:f.x,y:f.y,state:f.actionState,action:f.getMC().currentFrameName,alive:f.isAlive,canBeHit:f.isAllowBeHit,canLoseHp:f.isAllowLoseHP,direct:f.direct};
            if(options.diagnostics)row.debug={input:f.getActionCtrl().enabled(),inputState:f.getActionCtrl() is FighterKeyCtrl?FighterKeyCtrl(f.getActionCtrl()).captureRollbackKeyData():null,controller:f.getCtrler().getMcCtrl().captureRollbackControllerScalars(),action:f.getCtrler().getMcCtrl().getAction().captureRollbackActionScalars(),timeline:f.getMC().captureRollbackTimelineScalars()};rows.push(row);}
         var mapEntities:Array=[];for(var entityId:String in spawned)if(String(entityResources[entityId]).indexOf("map_")==0 && !IGameSprite(spawned[entityId]).isDestoryed())mapEntities.push({id:entityId,kind:getQualifiedClassName(IGameSprite(spawned[entityId]).getDisplay()),x:IGameSprite(spawned[entityId]).x,y:IGameSprite(spawned[entityId]).y});
         return {frame:frame,phase:phase,winner:winner,completedFrame:completedFrame,freeze:freezeFrames,slow:slowRate,actors:rows,mapEntities:mapEntities,
            round:GameCtrl.I.gameRunData.round,wins:[GameCtrl.I.gameRunData.p1Wins,GameCtrl.I.gameRunData.p2Wins],time:GameCtrl.I.gameRunData.gameTime,endReason:endReason,
            callbacks:{before:before,enter:enter},auxiliary:aux,mapVisible:mapVisible};
      }
      public function step(p1:uint,p2:uint) : void
      {
         var timings:RollbackTimingTrace=options.timingTrace as RollbackTimingTrace;
         var phaseStart:int=timings?getTimer():0;
         effectPoseTargets=null;
         RollbackContext.resetScriptBudget();
         if((p1|p2)&~4095)throw new Error("Unknown combat action bit");
         GameInputer.applyRollbackInput(frame,p1,p2);GameInputer.render();
         effects.beginFrame(frame);RollbackContext.effects=effects;RollbackContext.simulationFrame=frame;
         RollbackContext.effectOwner="";
         RollbackContext.visualSink=visual;RollbackContext.combat=this;
         if(timings)phaseStart=timings.simulationPhase("inputAndJournal",phaseStart);
         try{
            if(options.probeRetireItachiReturn)
            {
               for each(var probeActor:FighterMain in fighters)
               {
                  var probeClip:MovieClip=probeActor.getMC().mc;
                  if(probeClip.currentLabel!="派生归位" || probeClip.currentFrame>=610)continue;
                  var probeShadow:FighterAttacker=getAttacker("shadow",probeActor.team.id);
                  if(probeShadow && probeShadow.getOwner()===probeActor)retire(probeShadow);
               }
            }
            for each(var initialSound:Object in initialAudio)RollbackContext.visual("timeline.sound",initialSound);initialAudio=[];
            if(frame==roundStartFrame){if(frame==0)dispatchCallbacks("game.GAME_START");dispatchCallbacks("game.ROUND_START");}
            dispatchCallbacks("before");dispatchCallbacks(Event.ENTER_FRAME);
            for each(var callbackEntity:IGameSprite in stage.getGameSprites())if(callbackEntity is BaseGameSprite){RollbackContext.effectOwner=refs.entityId(callbackEntity);BaseGameSprite(callbackEntity).renderRenderFuncsGlobal();}
            for(var pauseIndex:int=pauses.length-1;pauseIndex>=0;pauseIndex--){var pause:Object=pauses[pauseIndex];
               if(--pause.frames<=0){var effect:EffectVO=EffectModel.I.getEffect(pause.kind=="explode"?"explodeSp2":"replaceSp2");effectVO(effect,pause.x,pause.y,1,null,true);pauses.splice(pauseIndex,1);}}
            if(slowFrames>0 && --slowFrames==0)setSlow(1,0);
            if(freezeFrames>0)freezeFrames--;
            GameCtrl.I.setRollbackPaused(freezeFrames>0 || solo.length>0 || pauses.length>0);
            if(timings)phaseStart=timings.simulationPhase("openingCallbacks",phaseStart);
            if(freezeFrames==0 && pauses.length==0 && phase!="round-complete"){
               var animate:Boolean=++animateClock>=Math.ceil(2*slowRate);
               if(animate)animateClock=0;
               if(solo.length){var intros:Array=solo.concat();for each(var actorId:String in intros){
                  RollbackContext.effectOwner=actorId;var actor:IGameSprite=refs.entity(actorId);
                  if(soloLogic[actorId]){actor.render();GameLogic.fixGameSpritePosition(actor);}if(animate)actor.renderAnimate();
               }}
               else {if(animate){animateMap();tracePoint("animate.fighters");logic.renderAnimate();GameCtrl.I.stepRollbackClock();}tracePoint("simulate.fighters");logic.render();}
               if(phase=="playing"){
                  var one:FighterMain=fighters[0],two:FighterMain=fighters[1];
                  if(!one.isAlive || !two.isAlive)finishRound(one.isAlive?1:(two.isAlive?2:0));
               }
               if(end && end.render()){phase="round-complete";completedFrame=frame+1;end.destory();end=null;}
            }
            if(timings)phaseStart=timings.simulationPhase("fighterAndMapLogic",phaseStart);
            RollbackTimelineDriver.runFrame(refs.interfaceRoot);stepBackdrops();cleanAuxiliary();
            if(options.fighterIds && options.fighterIds.indexOf("gin")>=0)
               for each(var ginActor:FighterMain in fighters)if(entityResources[ginActor.id]=="gin")
                  RollbackGinEffects.step(ginActor.getMC().mc,frame%2==0,phase=="round-complete");
            if(map.frontLayer.enabled)map.frontLayer.renderOptical(stage.getGameSprites());if(map.frontFixLayer.enabled)map.frontFixLayer.renderOptical(stage.getGameSprites());
            dispatchCallbacks("render");dispatchCallbacks("after");
            for each(var projectile:IGameSprite in stage.getGameSprites())if(projectile is Bullet && !projectile.isDestoryed()){
               RollbackContext.effectOwner=refs.entityId(projectile);projectile.renderRenderFuncsGlobal();
            }
            for each(var helper:IGameSprite in spawned)if(helper is Assister)Assister(helper).cleanRollbackAttachments();
            // Retired references may still be held by a fighter. Reap only after a current reachability scan.
            if(reachabilityFresh){
               for(var retiredId:String in spawned)if(!(spawned[retiredId] is Assister) && !refs.required[retiredId] && IGameSprite(spawned[retiredId]).isDestoryed()){delete spawned[retiredId];delete refs.entities[retiredId];}
               reachabilityFresh=false;
            }
         }finally{RollbackContext.effects=null;RollbackContext.visualSink=null;}
         frame++;
         for each(var checkedFighter:FighterMain in fighters)if(!isFinite(checkedFighter.x) || !isFinite(checkedFighter.y))throw new Error("Non-finite fighter position");
         if(timings)phaseStart=timings.simulationPhase("closingCallbacks",phaseStart);
         if(presentation){
            var views:Object={},bounds:Rectangle,grayBackdrop:Boolean=false;
            var shadowStep:Boolean=((frame-1)&1)==0;
            for each(var f:FighterMain in fighters){var resource:String=resourceKey(f),clip:MovieClip=f.getMC().mc,symbol:int,tree:Object;
               var view:Object={actor:true,resource:resource,x:f.x,y:f.y,direct:f.direct,buffs:f.rollbackPresentationBuffs()};views[f.id]=view;
               if(resource=="ulquiorra" && usesUlquiorraBackdrop(clip))grayBackdrop=true;
               if(!options.selectivePresentation || options.pixelVerification ||
                  shadowStep && shadowPose[f.id] || effectPoseTargets && effectPoseTargets[f.id]){
                  if(RollbackArt.isNative(resource) || f.mc.mask || clip.mask || RollbackFrozenPose.visibleOn(f)){
                     if(!bounds)bounds=arenaBounds(arenaCamera());
                     view.native=RollbackArt.nativeSnapshot(f.mc,bounds);
                  }
                  else{symbol=RollbackArt.symbolFor(getQualifiedClassName(clip),resource);tree=RollbackArt.readTree(clip);RollbackArt.canonicalize(tree,symbol,resource);view.symbol=symbol;view.pose=tree;}
                  effectPoseCount++;
               }
            }
            for(var id:String in spawned){var entity:IGameSprite=spawned[id];if(entity.isDestoryed() || !entity.getActive())continue;
               resource=resourceKey(entity);clip=entity.getDisplay() as MovieClip;
               view={actor:false,resource:resource,x:entity.x,y:entity.y,direct:entity.direct};views[id]=view;
               if(!options.selectivePresentation || options.pixelVerification ||
                  shadowStep && shadowPose[id] || effectPoseTargets && effectPoseTargets[id]){
                  if(RollbackArt.isNative(resource)){
                     if(!bounds)bounds=arenaBounds(arenaCamera());
                     view.native=RollbackArt.nativeSnapshot(clip,bounds);
                  }
                  else{symbol=RollbackArt.symbolFor(getQualifiedClassName(clip),resource);tree=RollbackArt.readTree(clip);RollbackArt.canonicalize(tree,symbol,resource);view.symbol=symbol;view.pose=tree;}
                  effectPoseCount++;
               }
            }
            for(id in shadowPose)if(shadowPose[id]==2 || !views[id])delete shadowPose[id];
            presentation.remember(frame-1,views,GameCtrl.I.isGamePause,grayBackdrop);
         }
         if(options.immediatePresentation)renderPresentation();
         if(timings)timings.simulationPhase("presentationHistory",phaseStart);
      }
      private function usesUlquiorraBackdrop(clip:MovieClip) : Boolean
      {
         // The original display-list writes bracket these three authored frame ranges.
         var at:int=clip.currentFrame;
         if(getQualifiedClassName(clip)=="ulquiorra_fla::小乌全动作_2")
            return at>=905 && at<932 || at>=1329 && at<1360;
         return getQualifiedClassName(clip)=="ulquiorra_fla::大乌全动作_24" && at>=1328 && at<1365;
      }
      public function effectVO(vo:EffectVO,x:Number,y:Number,direct:int,target:IGameSprite,sound:Boolean) : void
      {
         if(vo.freeze>0)freezeFrames=Math.max(freezeFrames,int(vo.freeze*0.001*GameConfig.FPS_GAME));
         if(vo.slowDown && GameData.I.config.isSlowDown)setSlow(vo.slowDown.rate || 1.5,vo.slowDown.time==undefined?1000:vo.slowDown.time);
         if(vo.shine)RollbackContext.visual("shine",{color:vo.shine.color===undefined?0xffffff:vo.shine.color,alpha:vo.shine.alpha===undefined?0.2:vo.shine.alpha});
         if(vo.shake)RollbackContext.visual("shake",{x:vo.shake.x || 0,y:vo.shake.y || vo.shake.pow || 0,time:vo.shake.time || 400});
         RollbackContext.visual("combat.effect",{className:vo.className,x:x,y:y,direct:direct,sound:sound?vo.sound:null,blendMode:vo.blendMode,randRotate:vo.randRotate});
      }
      public function freeze(milliseconds:int) : void {freezeFrames=Math.max(freezeFrames,int(milliseconds*0.001*GameConfig.FPS_GAME));}
      private function finishRound(slot:int) : void
      {
         if(phase!="playing")return;phase="round-end";winner=slot;if(!endReason)endReason="ko";GameCtrl.I.actionEnable=false;
         var r:GameRunDataVO=GameCtrl.I.gameRunData;end=new GameEndCtrl();
         if(slot==0){r.isDrawGame=true;end.drawGame();}
         else{
            var win:FighterMain=fighters[slot-1],lose:FighterMain=fighters[2-slot];
            r.lastWinner=win;r.lastLoser=lose;r.lastWinnerTeam=win.team;r.lastLoserData=lose.data;r.lastLoserQi=lose.qi;
            if(slot==1)r.p1Wins++;else r.p2Wins++;win.recordCount++;lose.recordCount++;win.recordWinCount++;win.isAllowBeHit=false;end.initlize(win,lose);
         }
      }
      public function timeOver() : void
      {if(GameCtrl.I.gameRunData.gameTimeMax<0)return;endReason="timeout";GameCtrl.I.gameRunData.isTimerOver=true;finishRound(fighters[0].hp==fighters[1].hp?0:(fighters[0].hp>fighters[1].hp?1:2));}
      public function startSolo(entity:IGameSprite,renderLogic:Boolean=false) : void
      {var id:String=refs.entityId(entity);if(solo.indexOf(id)<0)solo.push(id);if(renderLogic)soloLogic[id]=true;GameCtrl.I.setRollbackPaused(true);RollbackContext.visual("solo.start",{target:id});}
      public function endSolo(entity:IGameSprite) : void
      {var id:String=refs.entityId(entity),index:int=solo.indexOf(id);if(index>=0){solo.splice(index,1);delete soloLogic[id];GameCtrl.I.setRollbackPaused(solo.length>0 || pauses.length>0);RollbackContext.visual("solo.end",{target:id});}}
      public function pauseEffect(kind:String,entity:IGameSprite,hold:int) : void
      {pauses.push({kind:kind,target:refs.entityId(entity),frames:hold,x:entity.x,y:entity.y});GameCtrl.I.setRollbackPaused(true);}
      public function showFace(entity:IGameSprite,face:DisplayObject) : void
      {
         if(!(face is Bitmap) || !Bitmap(face).bitmapData)return;
         var bitmap:BitmapData=Bitmap(face).bitmapData,id:String=getQualifiedClassName(bitmap);
         if(presentation)presentation.registerFace(id,bitmap);RollbackContext.visual("face",{target:refs.entityId(entity),id:id});
      }
      public function setSlow(rate:Number,milliseconds:int) : void
      {
         if(rate<1 || !isFinite(rate))throw new Error("Invalid combat slow rate");
         slowRate=rate;slowFrames=int(milliseconds*0.001*GameConfig.FPS_GAME);
         logic.setSpeedPlus(GameConfig.SPEED_PLUS_DEFAULT/rate);
         for each(var f:FighterMain in fighters)f.setSpeedRate(GameConfig.SPEED_PLUS);
      }
      private function visual(event:Object) : void
      {
         if(event.kind=="hud.damage"){
            if(onConfirmedDamage!=null)onConfirmedDamage(event.data.target,event.data.amount);
            return;
         }
         committedVisuals.push(RollbackState.copy(event));if(committedVisuals.length>128)committedVisuals.shift();
         if(!visualRecords[event.frame])visualRecords[event.frame]=[];visualRecords[event.frame].push(RollbackState.copy(event));
         if(presentation)presentation.enqueue(event);
      }
      public function noteDamage(fighter:FighterMain,amount:Number) : void
      {
         if(onConfirmedDamage!=null && fighters.indexOf(fighter)>=0)
            RollbackContext.visual("hud.damage",{target:fighter.id,amount:amount});
      }
      public function observeShadowCommand(kind:String,data:Object) : void
      {
         var target:String=data.target;
         if(!target)throw new Error("Combat shadow command has no target entity");
         if(kind=="shadow.start"){
            shadowPose[target]=1;
            // The start event binds a target even between two shadow animation steps.
            requireEffectPose(target);
         }
         else if(kind=="shadow.end" && shadowPose[target])shadowPose[target]=2;
      }
      public function requireEffectPose(id:String) : void
      {if(!effectPoseTargets)effectPoseTargets={};effectPoseTargets[id]=true;}
      private function present(bounds:Rectangle) : void
      {
         if(fighters.length!=2)return;
         for each(var drawing:Object in mapDrawings){
            drawing.image.visible=drawing.source.visible;drawing.image.filters=drawing.source.filters;
            if(!drawing.image.visible)continue;
            drawing.pixels.fillRect(drawing.pixels.rect,0);drawing.pixels.draw(drawing.source,drawing.matrix,drawing.source.transform.colorTransform);
         }
         for(var stale:String in entityViews)if(!spawned[stale])releaseEntityView(stale);
         display.scaleX=display.scaleY=projectedCamera.scale;
         display.x=projectedCamera.x;display.y=projectedCamera.y;
         for(var id:String in spawned){var entity:IGameSprite=spawned[id];
            if(!entity.isDestoryed() && entity.getActive()){
               var resource:String=resourceKey(entity);
               var view:RollbackArt=entityViews[id] as RollbackArt;
               if(!view){view=new RollbackArt(resource);entityViews[id]=view;}
               if(!view.parent)display.addChild(view);
               var node:MovieClip=entity.getDisplay() as MovieClip;
               tracePoint("paint.entity."+id);
               if(RollbackArt.isNative(resource))view.updateLiveNative(node,bounds);
               else{var pose:Object=RollbackArt.readTree(node),symbol:int=RollbackArt.symbolFor(getQualifiedClassName(node),resource);RollbackArt.canonicalize(pose,symbol,resource);view.showSymbol(symbol,pose);}
            }else if(entityViews[id])releaseEntityView(id);
         }
         if(mapFront.parent===display)display.setChildIndex(mapFront,display.numChildren-1);mapSky.visible=mapBack.visible=mapFront.visible=mapVisible;
      }
      private function releaseEntityView(id:String) : void
      {
         var projection:RollbackArt=entityViews[id];projection.releaseNative();
         if(projection.parent)projection.parent.removeChild(projection);
         delete entityViews[id];
      }
      public function renderPresentation() : void
      {
         projectedCamera=arenaCamera(presentation?presentation.shakeOffset():null);
         var bounds:Rectangle=arenaBounds(projectedCamera),screen:Rectangle=new Rectangle(0,0,800,600);
         for(var i:int=0;i<2;i++){
            tracePoint("paint.fighter."+i);art[i].update(fighters[i],bounds);art[i].filters=fighters[i].mc.filters;
            if(presentation)presentation.renderActorGlow(i,fighters[i].id,art[i],bounds);
         }
         present(bounds);
         renderGinSword(bounds);
         var below:Array=[],above:Array=[],worldIndex:int=stage.getChildIndex(stage.gameLayer);
         for each(var clip:MovieClip in stageBackdrops()){
            (stage.getChildIndex(clip)<worldIndex?below:above).push(clip);
         }
         renderStageClips(backdropArt,below);renderStageClips(overlayArt,above);
         if(interfaceArt){
            if(refs.interfaceRoot.numChildren)interfaceArt.updateLiveNative(refs.interfaceRoot,screen);
            else{interfaceArt.releaseNative();interfaceArt.visible=false;}
         }
      }
      private function ginSwords() : Array
      {
         var swords:Array=[];
         for each(var fighter:FighterMain in fighters){
            var actor:Object=fighter.getMC().mc;
            var sword:MovieClip=entityResources[fighter.id]=="gin" && actor.hasOwnProperty("longShinsou")?actor.longShinsou as MovieClip:null;
            swords.push(sword && sword.parent===stage.playerLayer?sword:null);
         }
         return swords;
      }
      private function renderGinSword(bounds:Rectangle) : void
      {
         if(!ginSwordArt.length && (!options.fighterIds || options.fighterIds.indexOf("gin")<0))return;
         var swords:Array=ginSwords(),usesSword:Boolean=false;
         for(var i:int=0;i<2;i++){
            var sword:MovieClip=swords[i],projection:RollbackArt=ginSwordArt[i];
            if(sword && sword.visible){
               if(!projection){projection=new RollbackArt("gin");display.addChild(projection);ginSwordArt[i]=projection;}
               projection.updateLiveNative(sword,bounds);
               usesSword=true;
            }else if(projection){
               projection.releaseNative();display.removeChild(projection);ginSwordArt[i]=null;
            }
         }
         if(!usesSword)return;
         for(var depth:int=0;depth<stage.playerLayer.numChildren;depth++){
            var source:DisplayObject=stage.playerLayer.getChildAt(depth);
            for(i=0;i<2;i++){
               if(source===FighterMain(fighters[i]).mc)display.setChildIndex(art[i],display.numChildren-1);
               if(source===swords[i] && ginSwordArt[i])display.setChildIndex(ginSwordArt[i],display.numChildren-1);
            }
            for(var id:String in entityViews)if(spawned[id] && IGameSprite(spawned[id]).getDisplay()===source)
               display.setChildIndex(entityViews[id],display.numChildren-1);
         }
         display.setChildIndex(mapFront,display.numChildren-1);
      }
      internal function projectedActor(slot:int) : DisplayObject {return art[slot] as DisplayObject;}
      internal function probeCurtainAlpha(slot:int,controlCrop:Boolean) : Object {return RollbackArt.probeCurtainAlpha(fighters[slot],controlCrop);}
      internal function projectedHalo(slot:int) : Bitmap {return presentation?presentation.actorHalo(slot):null;}
      private function renderStageClips(artwork:RollbackArt,clips:Array) : void
      {
         artwork.visible=clips.length>0;
         if(!clips.length){artwork.releaseNative();return;}
         var bitmap:BitmapData=new BitmapData(800,600,true,0);
         for each(var clip:MovieClip in clips)bitmap.draw(clip,clip.transform.matrix,clip.transform.colorTransform);
         artwork.showNative({pixels:bitmap,x:0,y:0,matrix:[1,0,0,1,0,0],visible:true},true);
      }
      public function confirm(confirmed:int) : void
      {
         if(phase=="round-complete")confirmed=Math.min(confirmed,completedFrame-1);
         confirmed=Math.min(confirmed,frame-1);
         var saved:RollbackEffectJournal=RollbackContext.effects;
         RollbackContext.effects=null;
         try{effects.confirm(confirmed);}finally{RollbackContext.effects=saved;}
         if(presentation)presentation.advance(confirmed,Boolean(options.pixelVerification || options.effectPixelVerification),Boolean(options.pixelVerification));
         for(var key:String in visualRecords)if(int(key)<confirmed-24)delete visualRecords[key];
      }
      public function effectStats() : Object {return {committed:effects.committedEvents,discarded:effects.discardedEvents,presentation:presentation?presentation.stats():null,retainedEntityProjections:retainedEntityProjections};}
      public function presentationRaster(at:int) : Object {return presentation?(presentation.rasters[at] || null):null;}
      public function hitSnapshotStats() : Object {return {reused:refs.reusedHitRows,created:refs.newHitRows,sharedIndices:refs.sharedHitIndices};}
      public function get sharedIdentityShapeSnapshots() : int {return refs.sharedIdentityShapes;}
      public function verifiedVisual(at:int) : Object
      {
         var visual:Object={commands:visualRecords[at] || [],effects:presentation?(presentation.rasters[at] || null):null,actors:presentation?(presentation.actorRasters[at] || null):null};
         var backdrop:Object=presentation?presentation.grayBackdropAt(at):null;
         if(backdrop!=null)visual.grayBackdrop=backdrop;
         return visual;
      }
      public function capture() : Object
      {var previous:RollbackCombatReferences=RollbackContext.snapshotReferences;RollbackContext.snapshotReferences=refs;try{return captureOwned();}finally{RollbackContext.snapshotReferences=previous;}}
      private function captureOwned() : Object
      {
         var trace:RollbackTimingTrace=options.timingTrace as RollbackTimingTrace;
         var phaseStart:int=trace?getTimer():0;
         var states:Array=[],bindings:Array=[],keys:Array=[];
         refs.beginCapture();for each(var f:FighterMain in fighters)f.getCtrler().captureRollbackGeometry(refs);
         var mapState:Object=refs.mapRoot?RollbackPose.capture(refs.mapRoot,0,"map_"+map.data.id,refs):null;
         var uiStates:Array=[],uiObjects:Array=[],uiBindings:Array=[];
         var backdropStates:Array=[];
         for each(var backdropClip:MovieClip in stageBackdrops()){
            var backdropId:String=refs.templateId(backdropClip);
            backdropStates.push({id:backdropId,index:stage.getChildIndex(backdropClip),playing:Boolean(backdropPlaying[backdropId])});
         }
         for(var childIndex:int=0;childIndex<refs.interfaceRoot.numChildren;childIndex++){
            var child:MovieClip=refs.interfaceRoot.getChildAt(childIndex) as MovieClip;if(!child)throw new Error("Interface attachment requires an explicit MovieClip adapter");
            var ui:Object=RollbackPose.capture(child,0,"interface",refs);uiStates.push({name:/^instance[0-9]+$/.test(child.name)?"":child.name,pose:ui.pose});uiObjects.push(child);uiBindings.push(ui.bindings);
         }
         var ids:Array=[];for(var id:String in spawned)ids.push(id);ids.sort();
         for each(id in ids)Object(spawned[id]).captureRollbackGeometry(refs);
         if(trace)phaseStart=trace.snapshotPhase("stageAndReferences",phaseStart);
         for(var i:int=0;i<2;i++){
            var actor:Object=RollbackActorSnapshot.capture(fighters[i],refs);states.push(actor.state);bindings.push(actor.bindings);
            keys.push({assist:controls[i].justAssistFrame,special:controls[i].justSpecialFrame});
         }
         if(trace)phaseStart=trace.snapshotPhase("fighters",phaseStart);
         var entities:Object={},objects:Object={},entityBindings:Object={},active:Array=[],z:Array=[];
         for each(var sprite:IGameSprite in stage.getGameSprites())active.push(refs.entityId(sprite));
         for(var index:int=0;index<stage.playerLayer.numChildren;index++)for each(sprite in stage.getGameSprites())if(sprite.getDisplay()===stage.playerLayer.getChildAt(index)){z.push(refs.entityId(sprite));break;}
         var logicState:Object=GameLogic.captureRollbackState(refs),roundState:Object=GameCtrl.I.captureRollbackRound(refs),endState:Object=end?end.captureRollbackState(refs):null;
         for each(id in ids)if(spawned[id] is Assister)refs.entityId(spawned[id]);
         if(trace)phaseStart=trace.snapshotPhase("logicAndOrder",phaseStart);
         var templateStates:Object={},templateObjects:Object={},templateBindings:Object={};
         var changed:Boolean=true;
         while(changed){changed=false;
            for each(id in ids)if(refs.required[id] && !entities.hasOwnProperty(id)){
               var saved:Object=Object(spawned[id]).captureRollbackEntity(refs);
               entities[id]=saved.data;
               objects[id]=spawned[id];entityBindings[id]=saved.bindings;changed=true;
            }
            for(var templateId:String in refs.templates)if(refs.requiredTemplates[templateId] && !templateStates.hasOwnProperty(templateId)){
               var templateClip:MovieClip=refs.templates[templateId],templateResource:String=RollbackContext.resourceFor(templateClip),templateSaved:Object=RollbackPose.capture(templateClip,RollbackArt.symbolFor(getQualifiedClassName(templateClip),templateResource),templateResource,refs);
               templateStates[templateId]={resource:templateResource,pose:templateSaved.pose};templateObjects[templateId]=templateClip;templateBindings[templateId]=templateSaved.bindings;changed=true;
            }
         }
         for each(id in ids)if(!refs.required[id] && !IGameSprite(spawned[id]).isDestoryed())throw new Error("Reachability omitted an active entity");
         if(trace)phaseStart=trace.snapshotPhase("entitiesAndTemplates",phaseStart);
         var views:Object={},viewObjects:Object={};
         for(id in auxiliary){var view:BlackBackView=auxiliary[id];
            if(view.parent===stage || refs.auxRequired[id]){views[id]={data:view.captureRollbackView(),index:view.parent===stage?stage.getChildIndex(view):-1,owner:RollbackState.copy(auxOwners[id])};viewObjects[id]=view;}
         }
         auxiliary={};auxOwners={};refs.resetAuxiliary();for(id in viewObjects){auxiliary[id]=viewObjects[id];auxOwners[id]=views[id].owner;refs.registerAuxiliary(id,auxiliary[id]);}
         reachabilityFresh=true;
         var snapshot:Object={state:{schema:2,frame:frame,actors:states,entities:entities,active:active,z:z,nextEntity:nextEntity,hits:refs.capturedHits,controls:keys,input:GameInputer.captureRollbackInput(),logic:logicState,
            phase:phase,winner:winner,endReason:endReason,completedFrame:completedFrame,end:endState,round:roundState,
            animate:animateClock,freeze:freezeFrames,slowFrames:slowFrames,slowRate:slowRate,solo:solo.concat(),soloLogic:RollbackState.copy(soloLogic),pauses:RollbackState.copy(pauses),
            auxiliary:views,backdrops:backdropStates,scriptCamera:stage.camera.captureRollbackProjection(),nextAux:nextAux,callbackOrder:callbackOrder,mapVisible:mapVisible,rng:rng,resources:RollbackState.copy(entityResources),functions:refs.capturedFunctions,
            initialAudio:RollbackState.copy(initialAudio),shadowPose:RollbackState.copy(shadowPose),roundStartFrame:roundStartFrame,templates:templateStates,nextTemplate:nextTemplate,
            frozenEffects:initialFrozenEffects?RollbackFrozenPose.captureEffects():null,mapState:mapState?mapState.pose:null,interfaceState:uiStates,limits:[GameCtrl.I.gameRunData.p1FighterGroup.limitLevel,GameCtrl.I.gameRunData.p2FighterGroup.limitLevel]},bindings:bindings,templateObjects:templateObjects,templateBindings:templateBindings,mapBindings:mapState?mapState.bindings:null,entityObjects:objects,entityBindings:entityBindings,auxiliaryObjects:viewObjects,functionObjects:refs.functionObjects,interfaceObjects:uiObjects,interfaceBindings:uiBindings};
         if(trace)trace.snapshotPhase("assemble",phaseStart);
         return snapshot;
      }
      public function restore(snapshot:Object) : void
      {var previous:RollbackCombatReferences=RollbackContext.snapshotReferences;RollbackContext.snapshotReferences=refs;try{restoreOwned(snapshot);}finally{RollbackContext.snapshotReferences=previous;}}
      private function restoreOwned(snapshot:Object) : void
      {
         var state:Object=snapshot.state;if(state.schema!=2)throw new Error("Invalid combat snapshot");
         reachabilityFresh=false;
         // Remove overlays owned by the live frame before replacing their resource table.
         clearTargetBitmaps(false);
         // Snapshot values stay read-only. Copy the collections that become live world state.
         roundStartFrame=state.roundStartFrame;initialAudio=RollbackState.copy(state.initialAudio);shadowPose=RollbackState.copy(state.shadowPose);
         effects.rewind(state.frame);GameInputer.restoreRollbackInput(state.input);phase=state.phase;winner=state.winner;endReason=state.endReason || "";
         frame=state.frame;animateClock=state.animate;freezeFrames=state.freeze;rng=state.rng;entityResources=RollbackState.copy(state.resources);
         setSlow(state.slowRate,0);slowFrames=state.slowFrames;solo=state.solo.concat();
         soloLogic=RollbackState.copy(state.soloLogic);pauses=RollbackState.copy(state.pauses);GameCtrl.I.setRollbackPaused(freezeFrames>0 || solo.length>0 || pauses.length>0);
         GameCtrl.I.actionEnable=phase=="playing";
         refs.restoredCurtains.length=0;
         refs.restoredGinEffects.length=0;
         if(initialFrozenEffects){
            RollbackFrozenPose.restoreEffects(state.frozenEffects);
         }
         var priorEntities:Object=spawned;
         spawned={};for(var restoredId:String in snapshot.entityObjects)spawned[restoredId]=snapshot.entityObjects[restoredId];
         for(var viewId:String in entityViews){
            if(!spawned[viewId] || spawned[viewId]!==priorEntities[viewId])releaseEntityView(viewId);
            else{
               // Repaint surviving entities from restored state, in the same depth order as a fresh projection.
               var priorView:RollbackArt=entityViews[viewId] as RollbackArt;
               if(priorView.parent){priorView.parent.removeChild(priorView);retainedEntityProjections++;}
            }
         }
         refs.interfaceRoot.removeChildren();for each(var interfaceObject:MovieClip in snapshot.interfaceObjects)refs.interfaceRoot.addChild(interfaceObject);
         for each(var oldBackdrop:MovieClip in stageBackdrops())stage.removeChild(oldBackdrop);
         refs.entities={};for each(var f:FighterMain in fighters)refs.entities[f.id]=f;
         refs.resetTemplates();nextTemplate=state.nextTemplate;for(var templateId:String in snapshot.templateObjects)refs.registerTemplate(templateId,snapshot.templateObjects[templateId]);
         for(var id:String in spawned){refs.entities[id]=spawned[id];RollbackContext.registerResource(IGameSprite(spawned[id]).getDisplay(),entityResources[id]);}nextEntity=state.nextEntity;
         for each(var oldView:BlackBackView in auxiliary)if(oldView.parent===stage)stage.removeChild(oldView);
         auxiliary={};auxOwners={};refs.resetAuxiliary();nextAux=state.nextAux;callbackOrder=state.callbackOrder;
         var attached:Array=[];for(id in snapshot.auxiliaryObjects){var restoredView:BlackBackView=snapshot.auxiliaryObjects[id],savedView:Object=state.auxiliary[id];
            auxiliary[id]=restoredView;auxOwners[id]=savedView.owner;refs.registerAuxiliary(id,restoredView);restoredView.restoreRollbackView(savedView.data);if(savedView.index>=0)attached.push({view:restoredView,index:savedView.index});}
         for each(var backdropState:Object in state.backdrops)attached.push({view:refs.templates[backdropState.id],index:backdropState.index});
         attached.sortOn("index",Array.NUMERIC);for each(var item:Object in attached)stage.addChildAt(item.view,Math.min(item.index,stage.numChildren));map.setVisible(state.mapVisible);
         for(var prepared:int=0;prepared<2;prepared++)RollbackActorSnapshot.prepare(fighters[prepared],state.actors[prepared]);
         for(id in state.entities)if(spawned[id] is FighterMain)RollbackActorSnapshot.prepare(spawned[id],state.entities[id]);
         refs.beginFunctionRestore(state.functions,snapshot.functionObjects);
         refs.resetRectangles();for(var n:int=0;n<2;n++)FighterMain(fighters[n]).getCtrler().restoreRollbackGeometry(RollbackValues.unpack(state.actors[n].geometry),refs);
         for(id in state.entities)Object(spawned[id]).restoreRollbackGeometry(RollbackValues.unpack(state.entities[id].geometry),refs);
         refs.beginRestore(state.hits);
         if(state.mapState)RollbackPose.restore(refs.mapRoot,{pose:state.mapState,bindings:snapshot.mapBindings},refs);
         for(var uiIndex:int=0;uiIndex<state.interfaceState.length;uiIndex++)RollbackPose.restore(snapshot.interfaceObjects[uiIndex],{pose:state.interfaceState[uiIndex].pose,bindings:snapshot.interfaceBindings[uiIndex]},refs);
         completedFrame=state.completedFrame;end=state.end?new GameEndCtrl():null;if(end)end.restoreRollbackState(state.end,refs);
         GameCtrl.I.restoreRollbackRound(state.round,refs);
         for(var i:int=0;i<2;i++){
            RollbackActorSnapshot.restore(fighters[i],{state:state.actors[i],bindings:snapshot.bindings[i]},refs);
            controls[i].justAssistFrame=state.controls[i].assist;controls[i].justSpecialFrame=state.controls[i].special;
         }
         for(id in state.entities)
         {
            var data:Object=spawned[id] is FighterMain?state.entities[id]:RollbackValues.unpackWithPose(state.entities[id]);
            Object(spawned[id]).restoreRollbackEntity(data,snapshot.entityBindings[id],refs);
         }
         for(templateId in state.templates)RollbackPose.restore(refs.templates[templateId],{pose:state.templates[templateId].pose,bindings:snapshot.templateBindings[templateId]},refs);
         backdropPlaying={};for each(backdropState in state.backdrops)backdropPlaying[backdropState.id]=backdropState.playing;
         var active:Array=[],z:Array=[];for each(id in state.active)active.push(refs.entity(id));for each(id in state.z)z.push(refs.entity(id));
         stage.restoreRollbackSprites(active,z);for(var teamId:int=1;teamId<=2;teamId++)refs.team(teamId).children=new Vector.<IGameSprite>();
         if(refs.restoredGinEffects.length)RollbackGinEffects.restore(refs);
         for each(var curtain:Object in refs.restoredCurtains)RollbackDynamicArtwork.linkCurtain(curtain);
         refs.restoredCurtains.length=0;
         stage.camera.restoreRollbackProjection(state.scriptCamera);
         for each(var entity:IGameSprite in active)refs.team(entity.team.id).addChild(entity);events.restoreRollbackAttackers(active);
         GameLogic.restoreRollbackState(state.logic,refs);GameCtrl.I.gameRunData.p1FighterGroup.limitLevel=state.limits[0];GameCtrl.I.gameRunData.p2FighterGroup.limitLevel=state.limits[1];
         if(options.immediatePresentation)renderPresentation();
      }
      public function dispose() : void
      {
         clearTargetBitmaps(false);
         if(initialFrozenEffects){
            RollbackFrozenPose.restoreEffects(initialFrozenEffects);
            GameConfig.FPS_SHINE_EFFECT=previousShineFps;
         }
         if(interfaceArt){interfaceArt.releaseNative();if(interfaceArt.parent)interfaceArt.parent.removeChild(interfaceArt);interfaceArt=null;}
         backdropArt.releaseNative();if(backdropArt.parent)backdropArt.parent.removeChild(backdropArt);
         overlayArt.releaseNative();if(overlayArt.parent)overlayArt.parent.removeChild(overlayArt);
         for each(var swordView:RollbackArt in ginSwordArt)if(swordView){swordView.releaseNative();if(swordView.parent)swordView.parent.removeChild(swordView);}
         ginSwordArt=[];
         if(interfaceLayer)interfaceLayer.surface.destory();GameUI.I=previousUI;
         for each(var projected:RollbackArt in art)projected.releaseNative();for each(projected in entityViews)projected.releaseNative();
         if(blackTemplate){if(blackTemplate.parent)blackTemplate.parent.removeChild(blackTemplate);blackTemplate.destory();blackTemplate=null;}
         for each(var view:BlackBackView in auxiliary){if(view.parent)view.parent.removeChild(view);view.destory();}auxiliary={};
         if(presentation)presentation.dispose();presentation=null;
         RollbackContext.effects=null;RollbackContext.visualSink=null;RollbackContext.combat=null;
         FighterEventDispatcher.removeAllListeners();
         for each(var entity:IGameSprite in spawned){if(entity.getDisplay() && entity.getDisplay().parent)entity.getDisplay().parent.removeChild(entity.getDisplay());entity.destory();}spawned={};
         for each(var f:FighterMain in fighters){if(f.mc.parent)f.mc.parent.removeChild(f.mc);f.destory();}fighters=[];
         GameLogic.clear();GameCtrl.I.endRollbackCombat();GameInputer.restoreRollbackInput(previousInput);GameMode.currentMode=previousMode;GameConfig.SPEED_PLUS=previousSpeed;
         GameData.I.config=previousConfig;
         if(display.parent)display.parent.removeChild(display);if(mapSky.parent)mapSky.parent.removeChild(mapSky);display.removeChildren();for each(var pixels:BitmapData in mapPixels)pixels.dispose();mapPixels=[];
      }
   }
}
