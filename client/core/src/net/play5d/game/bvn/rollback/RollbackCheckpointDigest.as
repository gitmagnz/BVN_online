package net.play5d.game.bvn.rollback
{
   import flash.utils.ByteArray;
   import flash.utils.getTimer;

   // Canonical binary state and SHA-256, both advanced in short slices on the game thread.
   public final class RollbackCheckpointDigest
   {
      private static const K:Vector.<uint>=Vector.<uint>([
         0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
         0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
         0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
         0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
         0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
         0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
         0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
         0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2]);
      private const hash:Vector.<uint>=Vector.<uint>([
         0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]);
      private const words:Vector.<uint>=new Vector.<uint>(64,true);
      private const bytes:ByteArray=new ByteArray();
      private const stack:Array=[];
      private var state:Object;
      private var hashing:Boolean;
      public var result:String;
      public var stateBytes:uint;

      public function RollbackCheckpointDigest(value:Object)
      {
         state=value;
         stack.push({values:[value],keys:null,index:0,length:1});
      }

      public function advance(budgetMs:int) : Boolean
      {
         if(result)return true;
         var deadline:int=getTimer()+budgetMs;
         do
         {
            if(!hashing)
            {
               if(stack.length){writeNext();continue;}
               stateBytes=bytes.length;
               bytes.writeByte(128);
               while(bytes.length%64!=56)bytes.writeByte(0);
               bytes.writeUnsignedInt(stateBytes>>>29);bytes.writeUnsignedInt(stateBytes<<3);
               bytes.position=0;hashing=true;
            }
            if(bytes.bytesAvailable)hashBlock();
            if(!bytes.bytesAvailable)
            {
               result="";
               for each(var part:uint in hash)result+=("00000000"+part.toString(16)).substr(-8);
               bytes.clear();
               return true;
            }
         }while(getTimer()<deadline);
         return false;
      }

      public function diagnosticState() : String {return RollbackState.canonical(state);}

      private function writeNext() : void
      {
         var row:Object=stack[stack.length-1];
         if(row.index==row.length){stack.pop();return;}
         var index:int=row.index++,value:*;
         if(row.keys)
         {
            var key:String=row.keys[index];writeString(key);value=row.values[key];
         }
         else value=row.values[index];

         if(value===null)bytes.writeByte(0);
         else if(value is Boolean)bytes.writeByte(value?2:1);
         else if(value is Number)
         {
            if(!isFinite(Number(value)))throw new Error("Non-finite checkpoint value");
            bytes.writeByte(3);writeString(JSON.stringify(value==0?0:value));
         }
         else if(value is String){bytes.writeByte(4);writeString(value);}
         else if(value is Array)
         {
            bytes.writeByte(5);bytes.writeUnsignedInt(value.length);
            stack.push({values:value,keys:null,index:0,length:value.length});
         }
         else if(typeof value=="object")
         {
            var keys:Array=[];
            for(key in value)keys.push(key);
            keys.sort();bytes.writeByte(6);bytes.writeUnsignedInt(keys.length);
            stack.push({values:value,keys:keys,index:0,length:keys.length});
         }
         else throw new Error("Unsupported checkpoint value");
      }

      private function writeString(value:String) : void
      {
         var start:uint=bytes.position;
         bytes.writeUnsignedInt(0);bytes.writeUTFBytes(value);
         var end:uint=bytes.position;
         bytes.position=start;bytes.writeUnsignedInt(end-start-4);bytes.position=end;
      }

      private function hashBlock() : void
      {
         var i:int,x:uint,y:uint;
         for(i=0;i<16;i++)words[i]=bytes.readUnsignedInt();
         for(i=16;i<64;i++)
         {
            x=words[i-15];y=words[i-2];
            var small0:uint=((x>>>7)|(x<<25))^((x>>>18)|(x<<14))^(x>>>3);
            var small1:uint=((y>>>17)|(y<<15))^((y>>>19)|(y<<13))^(y>>>10);
            words[i]=words[i-16]+small0+words[i-7]+small1;
         }
         var a:uint=hash[0],b:uint=hash[1],c:uint=hash[2],d:uint=hash[3];
         var e:uint=hash[4],f:uint=hash[5],g:uint=hash[6],h:uint=hash[7];
         for(i=0;i<64;i++)
         {
            var sum1:uint=((e>>>6)|(e<<26))^((e>>>11)|(e<<21))^((e>>>25)|(e<<7));
            var sum0:uint=((a>>>2)|(a<<30))^((a>>>13)|(a<<19))^((a>>>22)|(a<<10));
            var first:uint=h+sum1+((e&f)^(~e&g))+K[i]+words[i];
            var second:uint=sum0+((a&b)^(a&c)^(b&c));
            h=g;g=f;f=e;e=d+first;d=c;c=b;b=a;a=first+second;
         }
         hash[0]+=a;hash[1]+=b;hash[2]+=c;hash[3]+=d;
         hash[4]+=e;hash[5]+=f;hash[6]+=g;hash[7]+=h;
      }
   }
}
