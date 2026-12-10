package net.play5d.game.bvn.rollback
{
   import flash.utils.getTimer;

   // The transport frame is monotonic across confirmed round transitions.
   public final class RollbackFrameOffsetSimulation implements IRollbackSimulation
   {
      private var world:IRollbackSimulation,base:int,slot:int,origin:int;
      private var captureTiming:Object;
      private var trace:RollbackTimingTrace;
      public function RollbackFrameOffsetSimulation(simulation:IRollbackSimulation,offset:int,localSlot:int,frameOrigin:int=0,timing:Object=null,timingTrace:RollbackTimingTrace=null)
      {world=simulation;base=offset;slot=localSlot;origin=frameOrigin;captureTiming=timing;trace=timingTrace;if(base<0 || origin<0 || (slot!=1 && slot!=2))throw new Error("Invalid round frame mapping");}
      public function getFrame() : int {return base+world.getFrame()-origin;}
      public function capture() : Object
      {
         if(!captureTiming)return world.capture();
         if(trace)trace.begin("snapshot");
         var start:int=getTimer(),snapshot:Object=world.capture(),elapsed:int=getTimer()-start;
         if(trace)trace.end("snapshot",getFrame());
         captureTiming.calls++;captureTiming.ms+=elapsed;
         if(elapsed>captureTiming.peakMs)captureTiming.peakMs=elapsed;
         return snapshot;
      }
      public function restore(snapshot:Object) : void
      {
         if(trace)trace.begin("restore");
         world.restore(snapshot);
         if(trace)trace.end("restore",getFrame());
      }
      public function confirm(frame:int) : void
      {
         if(trace)trace.begin("confirm");
         world.confirm(frame-base+origin);
         if(trace)trace.end("confirm",frame);
      }
      public function step(local:uint,remote:uint) : void
      {
         if(trace)trace.begin("simulate");
         if(slot==1)world.step(local,remote);else world.step(remote,local);
         if(trace)trace.end("simulate",getFrame()-1);
      }
   }
}
