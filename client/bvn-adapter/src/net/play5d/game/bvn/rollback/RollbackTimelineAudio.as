package net.play5d.game.bvn.rollback
{
   import flash.display.MovieClip;
   import flash.system.ApplicationDomain;
   import flash.utils.Dictionary;
   import flash.filesystem.File;
   import flash.filesystem.FileStream;
   import flash.media.Sound;
   import flash.media.SoundChannel;
   import flash.media.SoundTransform;
   import flash.utils.getQualifiedClassName;
   // Resource sound controls become deterministic commands; no channel exists in simulation.
   public final class RollbackTimelineAudio
   {
      private static var classes:Dictionary=new Dictionary(true);
      private static var resources:Object={};
      public static function register(meta:Object,domain:ApplicationDomain) : void
      {
         resources[meta.resource]={meta:meta,domain:domain};
         for(var name:String in meta.classes)if(domain.hasDefinition(name))classes[domain.getDefinition(name)]={resource:meta.resource,symbol:meta.classes[name]};
      }
      public static function definition(resource:String) : Object {return resources[resource];}
      public static function replacesMovieClipAudio(clip:MovieClip) : Boolean
      {
         var resource:String=RollbackContext.knownResource(clip);
         // The prepared Urahara assist still reads its clip volume for a confirmed script cue.
         return resource!=null && resource!="fz_urahara" && resources.hasOwnProperty(resource);
      }
      public static function registerFile(path:String,domain:ApplicationDomain) : void
      {
         for each(var resource:Object in RollbackRoster.catalog.resources)if(resource.path==path && resource.audio){
            var stream:FileStream=new FileStream();stream.open(new File(File.applicationDirectory.nativePath).parent.resolvePath(resource.audio),"read");
            var meta:Object=JSON.parse(stream.readUTFBytes(stream.bytesAvailable));stream.close();register(meta,domain);return;
         }
      }
      public static function frame(clip:MovieClip) : void
      {
         if(!RollbackContext.combat || RollbackContext.restoring)return;
         var binding:Object=classes[Object(clip).constructor];if(!binding)return;
         var events:Object=resources[binding.resource].meta.clips[binding.symbol][clip.currentFrame];
         for each(var cue:Object in events)RollbackContext.combat.timelineSound({resource:binding.resource,cue:cue});
      }
      public static function scriptPlay(sound:Sound,resource:String,startTime:Number,loops:int,mix:SoundTransform) : SoundChannel
      {
         if(!RollbackContext.manualFrameScripts)return sound.play(startTime,loops,mix);
         if(!RollbackContext.restoring)
            RollbackContext.visual("script.sound",{resource:resource,name:getQualifiedClassName(sound),
               startTime:startTime,loops:loops,mix:RollbackValues.pack(mix)});
         return null;
      }
   }
}
