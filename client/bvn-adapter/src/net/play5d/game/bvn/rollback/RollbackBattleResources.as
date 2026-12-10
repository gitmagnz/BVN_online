package net.play5d.game.bvn.rollback
{
   import flash.display.*;
   import flash.events.*;
   import flash.filesystem.*;
   import flash.system.*;
   import flash.utils.*;
   import net.play5d.game.bvn.ctrl.AssetManager;
   import net.play5d.game.bvn.data.EffectModel;
   public final class RollbackBattleResources
   {
      public var fighterClass:Class,assistClass:Class,mapClip:Sprite,bank:RollbackEffectBank;
      public var progress:Function;
      public var trace:Function;
      private function tracePoint(value:String) : void {if(trace!=null)trace(value);}
      public var factories:Object={};
      private var root:Sprite,failed:Function,loaded:Object={},mapLoader:Loader,mapId:String="gense";
      private var hudLoader:Loader;
      public function RollbackBattleResources(display:Sprite){root=display;}
      public function load(done:Function,error:Function) : void
      {prepare({teams:[["byakuya"],["byakuya"]],assists:["kon","kon"],map:"gense"},done,error);}
      public function prepare(settings:Object,done:Function,error:Function) : void
      {
         failed=error;mapId=settings.map;var needed:Array=[],retained:Object={effects:true};
         for each(var selectedTeam:Array in settings.teams)for each(var selectedId:String in selectedTeam)retained[RollbackRoster.resource(selectedId)]=true;
         for each(selectedId in settings.assists)retained[RollbackRoster.resource(selectedId,true)]=true;
         for(var retired:String in loaded)if(!retained[retired]){tracePoint("unload."+retired);Loader(loaded[retired]).unloadAndStop(true);delete loaded[retired];delete factories[retired];tracePoint("unloaded."+retired);}
         for each(var team:Array in settings.teams)for each(var id:String in team){var key:String=RollbackRoster.resource(id);if(!loaded[key] && needed.indexOf(key)<0)needed.push(key);}
         for each(id in settings.assists){key=RollbackRoster.resource(id,true);if(!loaded[key] && needed.indexOf(key)<0)needed.push(key);}
         var index:int=0;
         var next:Function=function():void{
            if(index<needed.length){var name:String=needed[index++];if(progress!=null)progress(index-1,needed.length+1);
               loadFile(RollbackRoster.catalog.resources[name].path,function(loader:Loader):void{
                  var domain:ApplicationDomain=loader.contentLoaderInfo.applicationDomain;
                  RollbackContext.registerResourceDomain(domain,name);
                  loaded[name]=loader;factories[name]=domain.getDefinition("main_mc") as Class;next();});return;}
            freshMap(function():void{
               fighterClass=factories[RollbackRoster.resource(settings.teams[0][0])];assistClass=factories[RollbackRoster.resource(settings.assists[0],true)];
               if(bank){done();return;}
               loadFile("game/assets/effect.swf",function(loader:Loader):void{loaded.effects=loader;EffectModel.I.initlize(false);AssetManager.I.setRollbackEffectDomain(loader.contentLoaderInfo.applicationDomain);
                  bank=new RollbackEffectBank(EffectModel.I.rollbackPresentationDefinitions());bank.onProgress=progress;bank.build(root,loader.contentLoaderInfo.applicationDomain,done,failed);});
            });
         };next();
      }
      public function fighterFactories(ids:Array) : Array
      {var rows:Array=[];for each(var id:String in ids)rows.push(factories[RollbackRoster.resource(id)]);return rows;}
      public function assisterFactories(ids:Array) : Array
      {var rows:Array=[];for each(var id:String in ids)rows.push(factories[RollbackRoster.resource(id,true)]);return rows;}
      public function freshMap(done:Function) : void
      {loadFile(RollbackRoster.map(mapId).path,function(loader:Loader):void{var previous:Loader=mapLoader;mapLoader=loader;RollbackMapAudio.register(loader.contentLoaderInfo.applicationDomain);mapClip=loader.content as Sprite;resetMap(mapClip);if(previous)previous.unloadAndStop(true);done();});}
      public function prepareHud(done:Function) : void
      {
         if(hudLoader){done(hudLoader.contentLoaderInfo.applicationDomain);return;}
         loadFile("game/assets/subswfs/fight.swf",function(loader:Loader):void{
            hudLoader=loader;done(loader.contentLoaderInfo.applicationDomain);
         });
      }
      private function resetMap(node:DisplayObject) : void
      {if(node is MovieClip)MovieClip(node).gotoAndStop(1);if(node is DisplayObjectContainer){var container:DisplayObjectContainer=node as DisplayObjectContainer;for(var i:int=0;i<container.numChildren;i++)resetMap(container.getChildAt(i));}}
      private function registerAudio(path:String,domain:ApplicationDomain) : void
      {
         for each(var resource:Object in RollbackRoster.catalog.resources)if(resource.path==path && resource.audio){
            var stream:FileStream=new FileStream();stream.open(new File(File.applicationDirectory.nativePath).parent.resolvePath(resource.audio),"read");
            var meta:Object=JSON.parse(stream.readUTFBytes(stream.bytesAvailable));stream.close();RollbackTimelineAudio.register(meta,domain);return;
         }
      }
      private function loadFile(path:String,done:Function) : void
      {
         try{
            tracePoint("load."+path);
            var loader:Loader=new Loader(),settled:Boolean=false;
            loader.contentLoaderInfo.addEventListener(Event.COMPLETE,function(e:Event):void{tracePoint("loaded."+path);settled=true;registerAudio(path,loader.contentLoaderInfo.applicationDomain);if(loader.content is MovieClip)MovieClip(loader.content).stopAllMovieClips();done(loader);});
            loader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR,function(e:IOErrorEvent):void{settled=true;failed(new Error(e.text));});
            loader.contentLoaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR,function(e:UncaughtErrorEvent):void{e.preventDefault();failed(e.error is Error?e.error as Error:new Error(String(e.error)));});
            var bytes:ByteArray=new ByteArray(),stream:FileStream=new FileStream();stream.open(new File(File.applicationDirectory.nativePath).parent.resolvePath(path),"read");stream.readBytes(bytes);stream.close();
            RollbackContext.manualFrameScripts=true;var context:LoaderContext=new LoaderContext(false,new ApplicationDomain(ApplicationDomain.currentDomain));context.allowCodeImport=true;tracePoint("loadBytes."+path);loader.loadBytes(bytes,context);tracePoint("loadBytes-return."+path);
            setTimeout(function():void{if(!settled)failed(new Error("Battle resource load timeout: "+path));},20000);
         }catch(e:Error){failed(e);}
      }
   }
}
