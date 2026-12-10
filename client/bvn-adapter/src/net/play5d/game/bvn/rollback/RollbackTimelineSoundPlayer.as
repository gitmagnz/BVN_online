package net.play5d.game.bvn.rollback
{
   import flash.events.Event;
   import flash.media.Sound;
   import flash.media.SoundChannel;
   import flash.media.SoundTransform;
   import flash.utils.ByteArray;
   import net.play5d.game.bvn.data.GameData;
   public final class RollbackTimelineSoundPlayer
   {
      private var cache:Object={},channels:Object={},cacheBytes:Number=0,order:Array=[];
      private var commands:int=0,played:int=0,unavailable:int=0,empty:int=0,pcmSamples:Number=0;
      private var scriptCommands:int=0,scriptPlayed:int=0;
      public function play(data:Object) : void
      {
         commands++;var cue:Object=data.cue,key:String=data.resource+"/"+cue.sound;
         if(cue.stop){stop(key);return;}
         if(cue.noMultiple && channels[key] && channels[key].length)return;
         var volume:Number=GameData.I.config.soundVolume;if(volume<=0)return;
         var sound:Sound=prepared(data);
         if(!sound){empty++;return;}
         start(sound,key,0,Math.max(0,int(cue.loops)-1),new SoundTransform(volume));
      }
      public function playScript(data:Object) : void
      {
         scriptCommands++;
         var mix:SoundTransform=RollbackValues.unpack(data.mix) as SoundTransform;
         if(mix && mix.volume<=0)return;
         var entry:Object=RollbackTimelineAudio.definition(data.resource);
         if(!entry || !entry.domain.hasDefinition(data.name))throw new Error("Missing scripted sound "+data.resource+"/"+data.name);
         var factory:Class=entry.domain.getDefinition(data.name) as Class;
         if(start(new factory() as Sound,data.resource+"/script/"+data.name,data.startTime,data.loops,mix))scriptPlayed++;
      }
      private function start(sound:Sound,key:String,offset:Number,loops:int,mix:SoundTransform) : Boolean
      {
         var channel:SoundChannel=sound.play(offset,loops,mix);
         if(!channel){unavailable++;return false;}
         played++;if(!channels[key])channels[key]=[];channels[key].push(channel);
         channel.addEventListener(Event.SOUND_COMPLETE,function(e:Event):void{channel.removeEventListener(Event.SOUND_COMPLETE,arguments.callee);var group:Array=channels[key];if(group){var index:int=group.indexOf(channel);if(index>=0)group.splice(index,1);}});
         return true;
      }
      private function prepared(data:Object) : Sound
      {
         var cue:Object=data.cue,key:String=data.resource+"/"+RollbackState.canonical(cue);
         if(cache[key])return cache[key];
         var entry:Object=RollbackTimelineAudio.definition(data.resource),info:Object=entry.meta.sounds[cue.sound],factory:Class=entry.domain.getDefinition(info.className) as Class,source:Sound=new factory() as Sound;
         var samples:int=Math.ceil(source.length*44.1);
         var start:int=Math.round(Number(cue.inPoint)*44100/info.rate);
         var end:int=cue.outPoint==null?samples:Math.min(samples,Math.round(Number(cue.outPoint)*44100/info.rate));
         if(end<=start)return null;
         if(start<0 || end-start>44100*120)throw new Error("Invalid resource sound bounds");
         var raw:ByteArray=new ByteArray(),count:int=source.extract(raw,end-start,start);
         if(count<=0)return null;
         raw.position=0;
         var envelope:Array=cue.envelope as Array;
         if(envelope.length){
            var cooked:ByteArray=new ByteArray(),point:int=0;
            for(var i:int=0;i<count;i++){
               var position:int=start+i;while(point+1<envelope.length && position>=envelope[point+1][0])point++;
               var a:Array=envelope[point],b:Array=point+1<envelope.length?envelope[point+1]:a;
               var fraction:Number=b[0]>a[0]?Math.max(0,Math.min(1,(position-a[0])/(b[0]-a[0]))):0;
               var left:Number=(a[1]+(b[1]-a[1])*fraction)/32768,right:Number=(a[2]+(b[2]-a[2])*fraction)/32768;
               if(!info.stereo)left=right=(left+right)/2;
               cooked.writeFloat(raw.readFloat()*left);cooked.writeFloat(raw.readFloat()*right);
            }
            raw=cooked;raw.position=0;
         }
         var sound:Sound=new Sound();sound.loadPCMFromByteArray(raw,count,"float",true,44100);pcmSamples+=count;
         while(order.length && cacheBytes+raw.length>33554432){var old:Object=order.shift();delete cache[old.key];cacheBytes-=old.bytes;}
         cache[key]=sound;order.push({key:key,bytes:raw.length});cacheBytes+=raw.length;return sound;
      }
      private function stop(key:String) : void {for each(var channel:SoundChannel in channels[key])channel.stop();delete channels[key];}
      public function stats() : Object {return {commands:commands,scriptCommands:scriptCommands,scriptPlayed:scriptPlayed,played:played,unavailable:unavailable,empty:empty,pcmSamples:pcmSamples};}
      public function dispose() : void {for(var key:String in channels)stop(key);cache={};order=[];cacheBytes=0;}
   }
}
