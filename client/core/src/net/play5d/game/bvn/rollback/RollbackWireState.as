package net.play5d.game.bvn.rollback
{
   import flash.utils.ByteArray;
   public final class RollbackWireState
   {
      public static function encode(state:Object) : String
      {
         var bytes:ByteArray=new ByteArray();bytes.writeUTFBytes(RollbackState.canonical(state));bytes.compress();
         if(bytes.length>30000)throw new Error("Combat checkpoint exceeds the transport budget");
         bytes.position=0;var out:String="z:";while(bytes.bytesAvailable){var v:String=bytes.readUnsignedByte().toString(16);out+=v.length==1?"0"+v:v;}return out;
      }
      public static function decode(value:String) : String
      {
         if(!/^z:([0-9a-f]{2})+$/.test(value) || value.length>60002)throw new Error("Invalid compressed combat checkpoint");
         var bytes:ByteArray=new ByteArray();for(var i:int=2;i<value.length;i+=2)bytes.writeByte(parseInt(value.substr(i,2),16));
         bytes.uncompress();if(bytes.length>2*1024*1024)throw new Error("Expanded combat checkpoint exceeds budget");bytes.position=0;return bytes.readUTFBytes(bytes.length);
      }
   }
}
