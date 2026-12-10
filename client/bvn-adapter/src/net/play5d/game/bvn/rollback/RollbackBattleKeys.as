package net.play5d.game.bvn.rollback
{
   import flash.net.SharedObject;

   public final class RollbackBattleKeys
   {
      private static const DEFAULTS:Array=[87,83,65,68,74,75,76,85,73,79,80];
      private static const ACTIONS:Array=["上","下 / 防御","左","右","攻击","跳跃","瞬步","技能","必杀","援助","特殊"];
      private var codes:Array=DEFAULTS.concat(), pending:Array, preference:SharedObject;
      public var message:String="";

      public function RollbackBattleKeys(slot:int,scope:String=null)
      {
         try{
            var name:String="battle-keys-p"+slot;
            if(scope && /^[0-9a-f-]{36}$/.test(scope))name+="-test-"+scope;
            preference=SharedObject.getLocal(name);
            var saved:Array=preference.data.codes as Array;
            if(valid(saved))codes=saved.concat();
         }catch(ignored:Error){}
      }

      public function get editing() : Boolean {return pending!=null;}
      public function get nextAction() : String {return editing?ACTIONS[pending.length]:"";}
      public function get bindings() : Array {return codes.concat();}
      public function begin() : void {pending=[];message="";}
      public function cancel() : void {pending=null;message="";}
      public function reset() : void {pending=null;codes=DEFAULTS.concat();save();}

      public function capture(code:uint) : void
      {
         if(!editing)return;
         if(!usable(code)){message="此键用于界面控制，请另选一键。";return;}
         if(pending.indexOf(code)>=0){message="该键已经分配给前面的动作。";return;}
         message="";pending.push(code);
         if(pending.length==DEFAULTS.length){codes=pending;pending=null;save();}
      }

      private function save() : void
      {
         message="按键已更新";
         if(preference){
            try{
               preference.data.codes=codes.concat();
               if(preference.flush()!="flushed")message="按键已更新，保存等待授权。";
            }catch(error:Error){message="按键已更新，本次运行有效。";}
         }
      }

      private static function usable(code:uint) : Boolean
      {
         return code>0 && code<=65535 && [9,13,27,113,114].indexOf(code)<0;
      }

      private static function valid(values:Array) : Boolean
      {
         if(!values || values.length!=DEFAULTS.length)return false;
         for(var i:int=0;i<values.length;i++){
            if(typeof values[i]!="number" || values[i]!==uint(values[i]) ||
               !usable(values[i]) || values.indexOf(values[i])!=i)return false;
         }
         return true;
      }

      public function mask(held:Object,pressed:Object) : uint
      {
         var result:uint=0;
         for(var i:int=0;i<codes.length;i++)if(held[codes[i]] || pressed[codes[i]])result|=1<<i;
         if((result&48)==48)result|=2048;
         return result;
      }

      public function menuCode(code:uint) : uint
      {
         var index:int=codes.indexOf(code);
         if(index>=0)return DEFAULTS[index];
         return DEFAULTS.indexOf(code)<0?code:0;
      }

      public function row(index:int) : String
      {
         return ACTIONS[index]+"    "+name(editing && index<pending.length?pending[index]:codes[index]);
      }

      private static function name(code:uint) : String
      {
         if(code>=65 && code<=90 || code>=48 && code<=57)return String.fromCharCode(code);
         var labels:Object={8:"Backspace",16:"Shift",17:"Ctrl",18:"Alt",32:"Space",33:"Page Up",34:"Page Down",
            37:"←",38:"↑",39:"→",40:"↓",45:"Insert",46:"Delete",186:";",187:"=",188:",",189:"-",190:".",191:"/",192:"`",
            219:"[",220:"反斜杠",221:"]",222:"'"};
         if(code>=96 && code<=105)return "小键盘 "+(code-96);
         if(code>=112 && code<=123)return "F"+(code-111);
         return labels[code] || ("键码 "+code);
      }
   }
}
