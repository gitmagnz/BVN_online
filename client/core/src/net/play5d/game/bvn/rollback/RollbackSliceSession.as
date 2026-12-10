package net.play5d.game.bvn.rollback
{
   import flash.utils.getTimer;

   // Predicts remote actions and retains the simulation snapshots used to correct them.
   public final class RollbackSliceSession
   {
      public var world:IRollbackSimulation;
      public var confirmedFrame:int = -1;
      public var rollbackCount:int = 0;
      public var maxRollback:int = 0;
      public var lastRollbackStart:int = -1;
      public var resimulatedFrames:int = 0;
      public var replayedBeforeMismatch:int = 0;
      public var peakEffectDelayFrames:int = 0;
      public var skippedReplayCaptures:int = 0;
      public var skippedAdvanceCaptures:int = 0;
      public var releasedConfirmedSnapshots:int = 0;
      private var window:int,windowLimit:int,inputHorizon:int;
      private var retainConfirmedBoundary:Function;
      private var snapshots:Object = {};
      private var history:Object = {};
      private var remote:Object = {};
      private var baseRemote:uint = 0;
      private var floor:int = 0;
      private var origin:int,interval:int,effectsThrough:int;

      public function RollbackSliceSession(simulation:IRollbackSimulation, rollbackWindow:int = 12, maximumWindow:int = 0,
                                           confirmedBoundary:Function = null, futureInputFrames:int = 0, snapshotInterval:int = 1)
      {
         maximumWindow=maximumWindow || rollbackWindow;
         if(rollbackWindow < 1 || maximumWindow<rollbackWindow || futureInputFrames<0) throw new Error("Invalid rollback window");
         if(snapshotInterval<1 || snapshotInterval>3 || snapshotInterval>1 && confirmedBoundary==null)
            throw new Error("Invalid rollback snapshot interval");
         world=simulation;window=rollbackWindow;windowLimit=maximumWindow;retainConfirmedBoundary=confirmedBoundary;
         inputHorizon=maximumWindow+futureInputFrames;
         origin=floor=world.getFrame();effectsThrough=confirmedFrame=floor-1;
         interval=snapshotInterval;
      }

      public function get effectConfirmedFrame() : int {return effectsThrough;}
      public function get snapshotInterval() : int {return interval;}
      public function get predictedFrames() : int {return Math.max(0,world.getFrame()-confirmedFrame-1);}
      public function get predictionWindow() : int {return window;}
      public function set predictionWindow(value:int) : void
      {
         if(value<1 || value>windowLimit)throw new Error("Invalid active rollback window");
         window=value;
      }
      public function canAdvance() : Boolean {return predictedFrames<window;}
      // Read a confirmed historical value state without restoring the live world or effects.
      public function confirmedStateAt(frame:int) : Object
      {return RollbackState.copy(confirmedValueAt(frame));}

      public function checkpointDigestAt(frame:int) : RollbackCheckpointDigest
      {return new RollbackCheckpointDigest(confirmedValueAt(frame));}

      private function confirmedValueAt(frame:int) : Object
      {
         if(frame<1 || frame>world.getFrame() || frame>confirmedFrame+1)
            throw new Error("Historical state is not confirmed");
         var snapshot:Object=frame==world.getFrame()?world.capture():snapshots[frame];
         if(!snapshot)throw new Error("Confirmed state left the retained window");
         return snapshot.hasOwnProperty("state")?snapshot.state:snapshot;
      }
      public function retainedCounts() : Object
      {
         var out:Object={snapshots:0,history:0,remote:0,floor:floor};
         for(var key:String in snapshots)out.snapshots++;
         for(key in history)out.history++;
         for(key in remote)out.remote++;
         return out;
      }
      public function restoreConfirmedAt(frame:int) : void
      {if(frame>confirmedFrame+1 || frame>world.getFrame())throw new Error("Round boundary is not confirmed");if(frame==world.getFrame())return;if(!snapshots[frame])throw new Error("Round boundary left the retained window");world.restore(snapshots[frame]);}

      private function predict(frame:int) : uint
      {
         for(var f:int = frame; f >= floor; f--) if(remote.hasOwnProperty(f)) return remote[f];
         return baseRemote;
      }

      private function needsSnapshot(frame:int) : Boolean
      {
         if(retainConfirmedBoundary==null || retainConfirmedBoundary(frame))return true;
         return frame>confirmedFrame &&
            (interval==1 || frame==confirmedFrame+1 || (frame-origin)%interval==0);
      }

      private function restoreFrameAt(frame:int) : int
      {
         var oldest:int=Math.max(floor,frame-interval+1);
         for(var candidate:int=frame;candidate>=oldest;candidate--)
            if(snapshots.hasOwnProperty(candidate))return candidate;
         throw new Error("Rollback snapshot left the retained window");
      }

      private function safeEffectsThrough(head:int) : int
      {
         // An earlier anchor may still replay one already-known input. Keep its
         // presentation pending until that anchor is no longer reachable.
         var settled:int=Math.min(confirmedFrame,head-1);
         if(interval==1 || settled==head-1)return settled;
         var safe:int=restoreFrameAt(settled+1)-1;
         peakEffectDelayFrames=Math.max(peakEffectDelayFrames,settled-safe);
         return safe;
      }

      public function advance(local:uint) : void
      {
         if(!canAdvance()) throw new Error("Prediction window exhausted");
         var f:int = world.getFrame();
         if(needsSnapshot(f))
            snapshots[f] = world.capture();
         else
            skippedAdvanceCaptures++;
         history[f] = {local:local,remote:predict(f)};
         world.step(local,history[f].remote);
         effectsThrough=safeEffectsThrough(world.getFrame());
         var keep:int = Math.max(0,world.getFrame() - window);
         if(interval>1)keep=Math.min(keep,effectsThrough+1);
         while(floor < keep)
         {
            if(remote.hasOwnProperty(floor)) baseRemote = remote[floor];
            delete remote[floor]; delete snapshots[floor]; delete history[floor]; floor++;
         }
         world.confirm(effectsThrough);
      }

      public function receive(frame:int, mask:uint) : void
      {receiveBatch([[frame,mask]]);}

      public function receiveBatch(rows:Array,timing:Object=null,beforeReplay:Function=null) : void
      {
         var started:int=timing?getTimer():0;
         var previousEffectsThrough:int=effectsThrough;
         var head:int=world.getFrame(),earliest:int=head,staged:Object={},count:int=0;
         for each(var row:Array in rows)
         {
            if(!row || row.length!=2 || Number(row[0])!=int(row[0]) || Number(row[1])!=uint(row[1]))
               throw new Error("Invalid remote input");
            var frame:int=row[0],mask:uint=row[1];
            if(frame<floor || frame>head+inputHorizon || (mask&~4095))throw new Error("Remote input outside retained window");
            if(remote.hasOwnProperty(frame) || staged.hasOwnProperty(frame))
            {
               var previous:uint=staged.hasOwnProperty(frame)?staged[frame]:remote[frame];
               if(previous!=mask)throw new Error("Conflicting confirmed input");
               continue;
            }
            staged[frame]=mask;count++;
            if(frame<earliest && history[frame].remote!=mask)earliest=frame;
         }
         for(var key:String in staged)remote[key]=staged[key];
         while(remote.hasOwnProperty(confirmedFrame + 1)) confirmedFrame++;
         var stagedAt:int=timing?getTimer():0,restoredAt:int=stagedAt;
         var start:int=earliest,replayCaptureMs:int=0,capturedFrames:int=0;
         if(earliest<head)
         {
            start=restoreFrameAt(earliest);
            if(start<=previousEffectsThrough)throw new Error("Rollback crosses confirmed presentation");
            if(beforeReplay!=null)beforeReplay(head,head-start);
            world.restore(snapshots[start]);
            if(timing)restoredAt=getTimer();
            lastRollbackStart=start;
            replayedBeforeMismatch+=earliest-start;
            rollbackCount++; maxRollback = Math.max(maxRollback,head-start);
            for(var f:int=start;f<head;f++)
            {
               if(needsSnapshot(f))
               {
                  var captureStart:int=timing?getTimer():0;
                  snapshots[f] = world.capture();
                  if(timing)replayCaptureMs+=getTimer()-captureStart;
                  capturedFrames++;
               }
               else
               {
                  delete snapshots[f];
                  skippedReplayCaptures++;
               }
               history[f].remote = predict(f);
               world.step(history[f].local,history[f].remote);
               resimulatedFrames++;
            }
         }
         var replayedAt:int=timing?getTimer():0;
         effectsThrough=safeEffectsThrough(head);
         if(retainConfirmedBoundary!=null){
            for(var settled:int=Math.max(previousEffectsThrough+1,floor);settled<=effectsThrough;settled++){
               if(!snapshots.hasOwnProperty(settled) || retainConfirmedBoundary(settled))continue;
               // Matching predictions can be committed without replay. Their interior poses have no future consumer.
               delete snapshots[settled];releasedConfirmedSnapshots++;
            }
         }
         var releasedAt:int=timing?getTimer():0;
         if(count)world.confirm(effectsThrough);
         if(timing){
            timing.head=head;timing.confirmed=confirmedFrame;timing.frames=head-start;
            timing.anchorFrames=earliest-start;timing.capturedFrames=capturedFrames;timing.replayCaptureMs=replayCaptureMs;
            timing.queueMs=stagedAt-started;timing.restoreMs=restoredAt-stagedAt;
            timing.replayMs=replayedAt-restoredAt;timing.releaseMs=releasedAt-replayedAt;timing.confirmMs=getTimer()-releasedAt;
         }
      }
   }
}
