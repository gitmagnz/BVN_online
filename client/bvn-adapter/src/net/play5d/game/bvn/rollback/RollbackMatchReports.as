package net.play5d.game.bvn.rollback
{
   import flash.events.Event;
   import flash.events.IOErrorEvent;
   import flash.filesystem.File;
   import flash.filesystem.FileMode;
   import flash.filesystem.FileStream;

   public final class RollbackMatchReports
   {
      private var result:File,progress:File,terminal:File,pending:Object,writing:Boolean=false;
      public var failures:int=0;

      public function RollbackMatchReports(directory:File)
      {
         directory.createDirectory();
         result=directory.resolvePath("rollback-local-result.json");
         progress=directory.resolvePath("rollback-local-progress.json");
         terminal=directory.resolvePath("rollback-local-final.json");
      }
      public function writeTerminal(report:Object) : Boolean
      {
         var stream:FileStream=new FileStream();
         try{stream.open(terminal,FileMode.WRITE);stream.writeUTFBytes(JSON.stringify(report,null,2));stream.close();return true;}
         catch(error:Error){failures++;try{stream.close();}catch(ignored:Error){}return false;}
      }
      public function write(report:Object,status:Object,finished:Function) : void
      {
         pending={result:JSON.stringify(report,null,2),progress:JSON.stringify(status),finished:finished};
         if(!writing)drain();
      }
      private function drain() : void
      {
         if(!pending){writing=false;return;}
         writing=true;
         var current:Object=pending;pending=null;
         commit(result,current.result,function():void{
            commit(progress,current.progress,function():void{
               if(current.finished!=null)current.finished();
               drain();
            });
         });
      }
      private function commit(destination:File,data:String,done:Function) : void
      {
         var stream:FileStream=new FileStream();
         var temp:File=new File(destination.nativePath+".tmp");
         var completed:Boolean=false;
         function finish(event:Event=null):void{
            if(completed)return;
            completed=true;
            if(!event || event is IOErrorEvent)failures++;
            done();
         }
         function written(event:Event):void{
            if(completed)return;
            try{temp.moveToAsync(destination,true);}catch(error:Error){finish();}
         }
         stream.addEventListener(IOErrorEvent.IO_ERROR,finish);
         stream.addEventListener(Event.CLOSE,written);
         temp.addEventListener(Event.COMPLETE,finish);
         temp.addEventListener(IOErrorEvent.IO_ERROR,finish);
         try{stream.openAsync(temp,FileMode.WRITE);stream.writeUTFBytes(data);stream.close();}
         catch(error:Error){finish();}
      }
   }
}
