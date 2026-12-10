package net.play5d.game.bvn.rollback
{
   import flash.system.ApplicationDomain;
   import flash.media.Sound;
   import flash.media.SoundTransform;
   import net.play5d.game.bvn.data.GameData;
   import net.play5d.game.bvn.GameConfig;
   // Map sound channels are presentation only; their wall-clock positions never enter snapshots.
   public final class RollbackMapAudio
   {
      private static var domain:ApplicationDomain;
      public static function register(value:ApplicationDomain) : void {domain=value;}
      public static function emit(owner:Object,voice:int) : void
      {
         var sound:String=voice==0?"snd_stone":((RollbackContext.simulationFrame&1)==0?"snd_walk1":"snd_walk2");
         var volume:Number=GameConfig.IS_WIN_ACTIVATE?GameData.I.config.soundVolume*owner.getShakePow()/5:0;
         RollbackContext.visual("map.sound",{sound:sound,volume:volume});
      }
      public static function play(data:Object) : void
      {if(data.volume<=0)return;if(!domain || !domain.hasDefinition(data.sound))throw new Error("Missing map sound "+data.sound);var factory:Class=domain.getDefinition(data.sound) as Class;var sound:Sound=new factory() as Sound;sound.play(0,0,new SoundTransform(data.volume));}
   }
}
