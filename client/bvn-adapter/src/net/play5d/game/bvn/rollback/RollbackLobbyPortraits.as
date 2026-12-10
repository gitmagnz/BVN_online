package net.play5d.game.bvn.rollback
{
   import flash.display.Bitmap;
   import flash.display.BitmapData;
   import flash.display.Loader;
   import flash.events.Event;
   import flash.events.IOErrorEvent;
   import flash.filesystem.File;
   import flash.filesystem.FileMode;
   import flash.filesystem.FileStream;
   import flash.system.ApplicationDomain;
   import flash.system.LoaderContext;
   import flash.utils.ByteArray;

   public final class RollbackLobbyPortraits
   {
      private var domain:ApplicationDomain,loader:Loader=new Loader(),names:Object={},cache:Object={};
      public var state:String="loading";
      public function RollbackLobbyPortraits(changed:Function)
      {
         try{
            var directory:File=new File(File.applicationDirectory.nativePath).parent;
            for each(var file:String in ["fighter","assist"]){
               var stream:FileStream=new FileStream();
               stream.open(directory.resolvePath("config/"+file+".xml"),FileMode.READ);
               var config:XML=new XML(stream.readUTFBytes(stream.bytesAvailable));stream.close();
               for each(var row:XML in config.children()){
                  var url:String=String(row.face.@url);
                  if(url.indexOf("face/")==0)names[file+"/"+String(row.@id)]=url.substring(5,url.lastIndexOf("."));
               }
            }
            stream=new FileStream();var bytes:ByteArray=new ByteArray();
            stream.open(File.applicationDirectory.resolvePath("assets/bitmap.swf"),FileMode.READ);
            stream.readBytes(bytes);stream.close();
            var context:LoaderContext=new LoaderContext(false,new ApplicationDomain(ApplicationDomain.currentDomain));
            context.allowCodeImport=true;
            loader.contentLoaderInfo.addEventListener(Event.COMPLETE,function(e:Event):void{domain=loader.contentLoaderInfo.applicationDomain;state="ready";changed();});
            loader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR,function(e:IOErrorEvent):void{state="failed";changed();});
            loader.loadBytes(bytes,context);
         }catch(error:Error){state="failed";}
      }
      public function face(id:String,assist:Boolean) : Bitmap
      {
         if(!domain)return null;
         var name:String=names[(assist?"assist/":"fighter/")+id];
         if(!name || !domain.hasDefinition(name))return null;
         if(!cache[name]){
            try{var factory:Class=domain.getDefinition(name) as Class;cache[name]=new factory() as BitmapData;}
            catch(error:Error){return null;}
         }
         return cache[name]?new Bitmap(cache[name], "auto", true):null;
      }
   }
}
