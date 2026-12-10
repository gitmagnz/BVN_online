package net.play5d.game.bvn.rollback
{
   import flash.utils.ByteArray;
   import flash.utils.getQualifiedClassName;

   public final class RollbackState
   {
      public static function copy(value:Object) : Object
      {
         // AVM2's JSON decimal roundtrip can change the final binary64 bit.
         // Retained rollback snapshots must preserve the original numeric value.
         if(value === null || value is Number || value is String || value is Boolean) return value;
         if(!(value is Array) && getQualifiedClassName(value)!="Object") throw new Error("Snapshot copy requires data-only values");
         var out:Object=value is Array ? [] : {};
         if(value is Array)
         {
            for each(var item:Object in value) out.push(copy(item));
         }
         else
         {
            for(var key:String in value) out[key]=copy(value[key]);
         }
         return out;
      }

      // Stable property order, finite numbers only. Diagnostic hash; equality tests compare full text too.
      public static function canonical(value:*) : String
      {
         if(value === null) return "null";
         if(value is Number)
         {
            if(!isFinite(Number(value))) throw new Error("Non-finite snapshot value");
            return JSON.stringify(value == 0 ? 0 : value);
         }
         if(value is String || value is Boolean) return JSON.stringify(value);
         var parts:Array = [];
         if(value is Array)
         {
            for each(var item:* in value) parts.push(canonical(item));
            return "[" + parts.join(",") + "]";
         }
         if(typeof value != "object") throw new Error("Unsupported snapshot value");
         var keys:Array = [];
         for(var key:String in value) keys.push(key);
         keys.sort();
         for each(key in keys) parts.push(JSON.stringify(key) + ":" + canonical(value[key]));
         return "{" + parts.join(",") + "}";
      }

      public static function hash(value:Object) : String
      {
         var bytes:ByteArray = new ByteArray();
         bytes.writeUTFBytes(canonical(value)); bytes.position = 0;
         var h:uint = 2166136261;
         while(bytes.bytesAvailable)
         {
            h ^= bytes.readUnsignedByte();
            h = uint(h + (h << 1) + (h << 4) + (h << 7) + (h << 8) + (h << 24));
         }
         return ("00000000" + h.toString(16)).substr(-8);
      }
   }
}
