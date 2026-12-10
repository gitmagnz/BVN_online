package net.play5d.game.bvn.rollback
{
   import flash.system.System;
   import flash.utils.getTimer;

   // Used by local performance tests. The trace stays outside the simulation state.
   public final class RollbackTimingTrace
   {
      private static const LONG_OPERATION_MS:int=24;
      private static const LONG_PAINT_GAP_MS:int=68;
      private static const MAX_RECORDS:int=192;
      private static const MAX_HEAP_RECORDS:int=64;
      private static const LARGE_HEAP_DROP:Number=20*1024*1024;
      private const started:Object={};
      private const memoryAtStart:Object={};
      private const rows:Array=[];
      private const peaks:Object={};
      private const heapDrops:Array=[];
      private const snapshotPhases:Object={};
      private const simulationPhases:Object={forward:{},replay:{}};
      private var total:int,paintGaps100:int,paintGaps150:int;
      public var replaying:Boolean;

      private static function heapUsed() : Number
      {return System.totalMemoryNumber-System.freeMemory;}

      public function begin(operation:String) : void
      {
         started[operation]=getTimer();
         memoryAtStart[operation]=heapUsed();
      }

      public function end(operation:String,frame:int) : void
      {
         var now:int=getTimer();
         if(!started.hasOwnProperty(operation))return;
         var from:int=started[operation];
         if(now-from>=LONG_OPERATION_MS)record(operation,frame,from,now,memoryAtStart[operation],heapUsed());
         delete started[operation];
         delete memoryAtStart[operation];
      }

      public function paintGap(frame:int,from:int,to:int) : void
      {
         var duration:int=to-from;
         if(duration>=100)paintGaps100++;
         if(duration>=150)paintGaps150++;
         if(duration>=LONG_PAINT_GAP_MS)record("paintGap",frame,from,to,NaN,heapUsed());
      }

      public function snapshotPhase(name:String,from:int) : int
      {return recordPhase(snapshotPhases,name,from);}

      public function simulationPhase(name:String,from:int) : int
      {return recordPhase(replaying?simulationPhases.replay:simulationPhases.forward,name,from);}

      private function recordPhase(phases:Object,name:String,from:int) : int
      {
         var now:int=getTimer(),elapsed:int=now-from;
         var phase:Object=phases[name];
         if(!phase){phase={calls:0,ms:0,peakMs:0};phases[name]=phase;}
         phase.calls++;
         phase.ms+=elapsed;
         phase.peakMs=Math.max(phase.peakMs,elapsed);
         return now;
      }

      private function record(operation:String,frame:int,from:int,to:int,heapBefore:Number,heapAfter:Number) : void
      {
         total++;
         var peak:Object=peaks[operation];
         var elapsed:int=to-from,isPeak:Boolean=!peak || elapsed>peak.elapsedMs;
         var largeDrop:Boolean=heapBefore-heapAfter>=LARGE_HEAP_DROP && heapDrops.length<MAX_HEAP_RECORDS;
         if(!isPeak && !largeDrop && rows.length>=MAX_RECORDS)return;
         var row:Object={operation:operation,frame:frame,fromMs:from,toMs:to,elapsedMs:elapsed,
            replaying:replaying,heapBefore:heapBefore,heapAfter:heapAfter};
         if(isPeak)peaks[operation]=row;
         if(largeDrop)heapDrops.push(row);
         if(rows.length<MAX_RECORDS)rows.push(row);
      }

      public function report() : Object
      {return {operations:rows,total:total,peaks:peaks,heapDrops:heapDrops,paintGaps100:paintGaps100,paintGaps150:paintGaps150,snapshotPhases:snapshotPhases,simulationPhases:simulationPhases};}
   }
}
